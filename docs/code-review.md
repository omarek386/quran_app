# Code Review Report — `omarek386/quran_app`

- **Repository:** `omarek386/quran_app`
- **Reviewed Commit:** `6fd96b2` (`main`)
- **Review Date:** 2026-12-14
- **Scope:** All 27 Dart source files under `lib/`, `test/widget_test.dart`, `pubspec.yaml`, `analysis_options.yaml`, and `assets/`.
- **Toolchain Used for Verification:** Flutter `3.50.0` / Dart `3.14.0` (`flutter analyze`, `flutter test`, `dart format --output=none --set-exit-if-changed lib test`, `flutter pub outdated`).

---

## Executive Summary

`quran_app` implements a clean initial feature-based folder layout (`core/`, `features/home`, `features/onboarding`, `features/surah`) covering three screens: an onboarding screen, a surah list screen backed by `api.alquran.cloud` with Hive caching, and a surah detail screen with per-ayah Arabic text and audio playback via `audioplayers`.

However, the codebase is currently at an early prototype stage and has several **functional bugs, architectural leaks, performance bottlenecks, accessibility gaps, and zero passing tests** that should be resolved before any release:

1. **Wrong Ayah Count Displayed:** Every `SurahCard` displays the surah's ordinal number (`surah.number`) as its ayah count instead of `surah.ayahs.length`.
2. **Audio Player Leak & Overlapping Playback:** `SurahRepo()` instantiates a fresh `AudioPlayer` on every call; tapping multiple ayahs plays them simultaneously, audio never stops on screen exit, and the `onPlayerComplete` listener in `SurahDetailScreen` is attached to an unused player instance.
3. **Unused BLoC States & `FutureBuilder` Re-Fetching:** `HomeCubit` defines `HomeLoading` / `HomeLoaded` states that are never emitted, while `HomeScreen.build()` invokes `getSwarData()` inside a `FutureBuilder` on every rebuild.
4. **Network Error Crash:** `DioErrorCases` force-unwraps `e.response!.data` on offline/timeout errors (covered in detail in [docs/security-audit.md](security-audit.md)).
5. **Non-Virtualized Long Lists:** Both `HomeScreen` (114 surahs) and `SurahDetailScreen` (up to 286 ayahs in Al-Baqarah) nest `ListView.builder(shrinkWrap: true)` inside `SingleChildScrollView`, disabling lazy rendering.
6. **Broken Test Suite:** Only the default Flutter counter smoke test exists, and it fails immediately with `HiveError`.

---

## 1. Architecture Review

### Current Structure

```text
lib/
├── main.dart
├── core/
│   ├── router/            # AppRouter, Routes
│   ├── services/
│   │   ├── API/           # ApiConsumer, DioConsumer, ApiEndpoints, DataKeys, Errors/
│   │   └── DataBase/hive/ # HiveService (singleton)
│   └── themes/            # AppColor
└── features/
    ├── onboarding/        # OnBoardingScreen
    ├── home/              # sec_api.dart, suwar_model.dart, HomeRepo, HomeCubit, HomeScreen, widgets/
    └── surah/             # SurahRepo, SurahDetailScreen, SurahWidget
```

### Architectural Observations
- **Good foundation:** Separating `core/` (networking, local persistence, routing, theming) from `features/` (`home`, `onboarding`, `surah`) and introducing `ApiConsumer` as an abstraction over `DioConsumer` is a solid starting point.
- **No dependency injection / broken lifecycle scoping (`lib/core/router/app_router.dart:14–48`):**
  - `AppRouter.onGenetationRoute` (typo in method name) constructs a brand-new `HomeCubit(apiConsumer: DioConsumer(dio: Dio()))` at the top of the method for **every** navigation event — even for `Routes.surahDetail` and the fallback `default` route, where the created `HomeCubit` is never attached to a `BlocProvider` and never closed.
  - Because `Routes.onBoarding` and `Routes.home` each receive separate `HomeCubit` instances, pre-fetching in `OnBoardingScreen.initState()` cannot share in-memory state with `HomeScreen` and instead races with `HomeScreen` on the shared `hive_box`.
- **Layer boundary leaks:**
  - `HomeCubit` (`lib/features/home/presentation/cubit/home_cubit.dart:17–25`) directly reads from `HiveService()` while `HomeRepo` (`lib/features/home/repo/home_repo.dart:18–22`) writes to `HiveService()`. Caching logic is split across presentation and repository layers, and hardcoding the `HiveService()` singleton inside both makes unit testing impossible without initializing Hive on disk.
  - `SurahWidget` (`lib/features/surah/presentation/widget/surah_widget.dart:40`) directly instantiates `SurahRepo()` inside an `onPressed` callback rather than delegating to a controller/cubit or injected service.
  - `features/surah` imports data models from `features/home/data/sec_api.dart`; shared domain entities (`Surah`, `Ayah`, `QuranData`) belong in a shared domain/data layer (e.g., `lib/core/models/` or `lib/features/quran/data/`).
- **Over-broad `ApiConsumer` contract (`lib/core/services/API/consumers/api_consumer.dart`):** Defines `get`, `post`, `put`, `delete`, `patch` with `FormData` casting, even though only `get` is used. Also, `HomeRepo.getData()` passes `ApiEndpoints.baseUrl` to `_homeApi.get(ApiEndpoints.baseUrl)` even though `DioConsumer` already sets `dio.options.baseUrl = ApiEndpoints.baseUrl`.

---

## 2. State Management Review (`flutter_bloc`)

### Issues Identified

1. **Hybrid anti-pattern (`Cubit` + `FutureBuilder`):**
   - `HomeState` (`lib/features/home/presentation/cubit/home_state.dart`) defines `HomeInitial`, `HomeLoading`, `HomeLoaded`, and `HomeError`.
   - `HomeCubit.getSwarData()` (`lib/features/home/presentation/cubit/home_cubit.dart:16–35`) **never emits `HomeLoading` or `HomeLoaded`** — it only emits `HomeError` in one `catch` branch and returns `Future<QuranData?>`.
   - `HomeScreen` (`lib/features/home/presentation/screens/home_screen.dart:39–40`) ignores `BlocBuilder` entirely and calls `FutureBuilder(future: BlocProvider.of<HomeCubit>(context).getSwarData(), ...)` directly inside `build()`. Every rebuild creates a new `Future`, causing repeated Hive disk reads and API refreshes.
   - Because `getSwarData()` catches errors and returns `null`, `FutureBuilder` sees `snapshot.hasData == false` and `snapshot.hasError == false`, rendering `'No Data'` instead of an error message or retry button!
2. **Unawaited background refresh (`lib/features/home/presentation/cubit/home_cubit.dart:23`):**
   - `_homeRepo.getData(); // update Data` fires without `await` or error handling, causing unhandled async exceptions whenever the device is offline with cached data, and never notifies the UI if updated data arrives.
3. **Audio playback has no state management (`lib/features/surah/`):**
   - `SurahRepo` (`lib/features/surah/repo/surah_repo.dart:4`) creates a new `AudioPlayer()` per `SurahRepo()` instance.
   - `SurahDetailScreen.initState()` (`lib/features/surah/presentation/screens/surah_detail_screen.dart:23–26`) listens to `SurahRepo().audioPlayer.onPlayerComplete` on a throwaway instance and never cancels the subscription or disposes the player.
   - Tapping play on `SurahWidget` (`lib/features/surah/presentation/widget/surah_widget.dart:40`) creates yet another `AudioPlayer` that can never be paused, stopped, or disposed. Multiple ayahs play simultaneously and continue after navigating back.
   - There is no UI state for currently playing ayah, loading/buffering, pause/resume toggle, or playback errors.
4. **Disconnected local UI state (`lib/features/home/presentation/widgets/select_boutton.dart`):**
   - `SelectButton` manages `_selectedOption` internally (`'Surat'` / `'Doa'`), with no callback (`ValueChanged<String>`) or cubit integration, so tapping `'Doa'` changes button styling without changing the list displayed below.

---

## 3. Code Quality, Correctness & Maintainability

### Functional Bugs
- **Incorrect Ayah Count (`lib/features/home/presentation/screens/home_screen.dart:62–63`):**
  ```dart
  ayatCount: snapshot.data!.data.surahs[index].number,
  ```
  Passes the surah number (1–114) instead of `snapshot.data!.data.surahs[index].ayahs.length`.
- **Fragile Surah Name Slicing (`lib/features/home/presentation/screens/home_screen.dart:64–65`):**
  `snapshot.data!.data.surahs[index].name.substring(6)` assumes every Arabic surah name begins with a fixed 6-code-unit prefix (e.g., `"سُورَةُ "` — note diacritics can make `"سُورَةُ"` longer than 6 UTF-16 code units, slicing mid-word or throwing `RangeError` on short strings).
- **Hardcoded Static Placeholder UI (`lib/features/home/presentation/widgets/title_box_widget.dart:45–76`):**
  Hardcodes `'19:21'`, `'Ramadan 23, 1444 AH'`, `'Shubuh  4:17 AM'`, and an empty `onPressed: () {}` button.
- **Mixed Languages & Typos in UI:**
  - `lib/main.dart:26`: `title: 'Flutter Demo'` (stock template).
  - `lib/features/onboarding/presentation/screens/on_boarding_screen.dart:45,68`: Indonesian strings `'Baca Al-Quran Degan Mudah'` (typo for *"Dengan"*) and `'Baca Sekarang'`.
  - `lib/features/home/presentation/widgets/title_box_widget.dart:37,69`: English (`'Read the Quran Easily'`) mixed with Indonesian (`'Shubuh  4:17 AM'`).
  - `lib/features/home/presentation/screens/home_screen.dart:30` & `select_boutton.dart:41,69`: English (`'Categories'`) mixed with Indonesian (`'Surat'`, `'Doa'`).

### Dead Code & Naming Issues
- **Unused files & declarations:**
  - `lib/features/home/data/suwar_model.dart` (`SuwarModel`) — unused (likely leftover from an earlier API).
  - `lib/features/home/presentation/widgets/doa_widget.dart` (`DoaCard`) — unused.
  - `lib/features/home/data/sec_api.dart`: `welcomeFromJson`, `welcomeToJson`, and `SajdaClass` — unused (Quicktype-generated boilerplate; `Ayah.sajda` is typed `dynamic` instead of a union/parsed type).
  - `lib/features/surah/repo/surah_repo.dart`: `stopAudio`, `pauseAudio`, `resumeAudio` — never invoked.
  - `lib/core/themes/app_color.dart`: `AppColor.secondary` — unused.
  - `lib/core/services/DataBase/hive/hive_service.dart`: `putIfAbsent`, `getAll`, `delete`, `containsKey`, `getLength`, `clear`, `closeBox`, `deleteBox`, `closeAllBoxes`, `deleteAllBoxes` — unused.
  - `pubspec.yaml:40`: `modal_progress_hud_nsn` — unused dependency.
  - `assets/images/image_4.jpg` — unused asset (only `image_4.png` and `quran_1.jpg` are referenced).
- **Naming / Casing Inconsistencies:**
  - Typos: `onGenetationRoute` (`app_router.dart:14`), `select_boutton.dart`, `star_shap.dart`, `getSwarData`, `sec_api.dart`, `HomeLoaded.welcome`.
  - Directory casing: `lib/core/services/API/Errors/`, `lib/core/services/DataBase/` mix UpperCamelCase/ALL_CAPS with Dart's `snake_case` convention (`lowercase_with_underscores`).
- **Deprecated APIs & Lints (from `flutter analyze`):**
  - `Colors.grey.withOpacity(0.3)` deprecated in `lib/features/home/presentation/widgets/doa_widget.dart:49` and `surah_card.dart:54` (use `.withValues(alpha: 0.3)`).
  - `enum RevelationType { MECCAN, MEDINAN }` (`lib/features/home/data/sec_api.dart:200`) violates `constant_identifier_names` (use `meccan`, `medinan`).
  - `lib/core/services/API/Errors/dio_error_cases.dart` failed `dart format --output=none --set-exit-if-changed`.
- **`StarPainter.shouldRepaint` (`lib/features/home/presentation/widgets/star_shap.dart:50`):** Always returns `false`, ignoring changes to `color`, `strokeWidth`, `points`, or `innerRadiusRatio`.

---

## 4. Performance Review

| Area | Location | Issue | Impact |
| :--- | :--- | :--- | :--- |
| **Non-Virtualized Lists** | `home_screen.dart:22,48–51`, `surah_detail_screen.dart:33,60–63` | `ListView.builder(shrinkWrap: true, physics: NeverScrollableScrollPhysics())` nested inside `SingleChildScrollView`. | Forces Flutter to build and lay out all 114 `SurahCard`s or all 286 `SurahWidget`s (Al-Baqarah) upfront instead of lazily, causing frame drops and high memory spikes on route transition. |
| **Full-Quran Payload on Main Isolate** | `home_repo.dart:16–22`, `sec_api.dart:18–160` | Fetches entire `ar.alafasy` Quran JSON (all 114 surahs / 6,236 ayahs) in a single request, parses it synchronously on the UI isolate, re-serializes it via `toJson()`, and writes the whole blob into Hive. | Noticeable UI freeze/jank on first load and every background refresh; heavy network transfer when user only needs surah metadata first. |
| **Release Body Logging** | `dio_consumer.dart:11` | `LogInterceptor(responseBody: true, requestBody: true)` dumps multi-MB JSON to stdout/logcat on every fetch. | Severe CPU/memory pressure and log flooding during startup. |
| **Hive Open/Close Churn** | `hive_service.dart:38–97` | Every `get`/`put` opens and immediately closes `hive_box`. | Unnecessary disk I/O and serialization overhead, compounded by `FutureBuilder` re-triggering on rebuilds. |
| **Oversized & Unused Assets** | `assets/images/image_4.png` (483 KB, 1252×1012), `assets/images/image_4.jpg` (51 KB, unused) | Large PNG rendered at `207.w × 196.h` without `cacheWidth`/`cacheHeight`, plus an unused duplicate JPG bundled via `assets/images/`. | Inflated app bundle size and higher image decoding memory footprint. |
| **Missing `const` Widgets** | `home_screen.dart`, `surah_detail_screen.dart`, `on_boarding_screen.dart`, `surah_widget.dart` | Frequent non-`const` instantiations of static widgets (`SizedBox`, `Divider`, `CircularProgressIndicator`, `TextStyle`, `TitleBoxWidget`, `SelectButton`). | Avoidable object allocations during widget rebuilds. |

---

## 5. Accessibility (a11y) Review

| Issue | Evidence | Impact |
| :--- | :--- | :--- |
| **Missing Back Navigation on `SurahDetailScreen`** | `lib/features/surah/presentation/screens/surah_detail_screen.dart:31–73` | `Scaffold` has no `AppBar` or explicit back button. Users on iOS (without edge-swipe), web, desktop, or switch/assistive devices have no visible control to return to `HomeScreen`. |
| **Non-Semantic Tap Targets** | `lib/features/home/presentation/screens/home_screen.dart:53–60` | `GestureDetector` wraps `SurahCard` without `InkWell` or `Semantics(button: true, label: ...)`, omitting touch feedback and button semantics for screen readers (TalkBack / VoiceOver). |
| **Unlabeled Audio Play Buttons** | `lib/features/surah/presentation/widget/surah_widget.dart:38–47` | `IconButton` has no `tooltip` or semantic label indicating which ayah it plays or its play/pause state. |
| **Fixed Card Heights Clip Scaled Text** | `surah_card.dart:46` (`height: 68.h`), `doa_widget.dart:41` (`height: 85.h`) | Hard-coded heights break with `RenderFlex` overflow or clipped text when users enable larger OS accessibility font sizes. |
| **Insufficient Text Color Contrast** | `lib/core/themes/app_color.dart:6` (`#A8A8A8` on `#FFFFFF` in `on_boarding_screen.dart:48`) | Contrast ratio is ~2.38:1, failing WCAG 2.1 AA minimum (4.5:1 for normal text). Small `10.sp` labels (`title_box_widget.dart:56,71`, `doa_widget.dart:82`) also impair legibility. |
| **Missing RTL & Image Semantics** | `surah_card.dart:116`, `on_boarding_screen.dart:31`, `title_box_widget.dart:15` | Arabic surah names in `SurahCard` omit `textDirection: TextDirection.rtl`. Decorative images lack `excludeFromSemantics: true` or meaningful `semanticLabel`. |
| **No Custom Arabic Font / Localization Setup** | `lib/main.dart:25–33`, `pubspec.yaml:76–95` | Relies on system fallback font for Quranic Arabic script (Uthmani diacritics may render inconsistently across platforms) and does not configure `localizationsDelegates` / `supportedLocales`. |

---

## 6. Test Coverage Gaps

### Current Test Execution Result
- **Test files present:** 1 (`test/widget_test.dart`).
- **`flutter test` result:** **FAIL** (0 passed, 1 failed).
  - `test/widget_test.dart` is still the stock Flutter counter template (`expect(find.text('0'), findsOneWidget)` / `Icons.add`).
  - Before even reaching assertions, `tester.pumpWidget(MyApp(appRouter: AppRouter()))` throws `HiveError: You need to initialize Hive or provide a path to store the box.` because `OnBoardingScreen.initState()` immediately accesses the unmocked `HiveService()` singleton.

### Critical Coverage Gaps
- **0% unit test coverage** for:
  - `QuranData` / `Surah` / `Ayah` JSON serialization & malformed-payload handling (`sec_api.dart`).
  - `DioConsumer` and `DioErrorCases` / `ErrorModel` across all `DioExceptionType` branches (`dio_consumer.dart`, `dio_error_cases.dart`).
  - `HomeRepo` cache-write and network-error flows (`home_repo.dart`).
  - `HomeCubit` state transitions (cache hit, cache miss, corrupted cache fallback, network failure) (`home_cubit.dart`).
  - `SurahRepo` / audio controller playback lifecycle (`play`, `pause`, `stop`, `dispose`, URL validation).
  - `AppRouter` route matching and invalid argument handling (`app_router.dart`).
- **0% widget test coverage** for `OnBoardingScreen`, `HomeScreen` (loading, loaded, empty, error states), `SurahCard` (verifying real ayah count), `SurahDetailScreen`, and `SurahWidget`.

---

## 7. Prioritized Improvement Roadmap

### P0 — Fix Correctness, Crashes, & Release Blockers
1. **Fix `DioErrorCases` & `ErrorModel` (`SEC-03`):** Remove force-unwraps on `e.response!` and handle transport errors and arbitrary response formats safely.
2. **Fix `SurahCard` ayah count (`home_screen.dart:62–63`):** Pass `surah.ayahs.length` instead of `surah.number`; replace fragile `.substring(6)` with safe prefix stripping.
3. **Fix `AudioPlayer` lifecycle (`surah_repo.dart`, `surah_detail_screen.dart`, `surah_widget.dart`):** Manage a single scoped `AudioPlayer` (via a `SurahAudioCubit` or stateful controller), stop previous ayah before playing the next, cancel stream subscriptions, dispose on exit, and validate HTTPS audio URLs (`SEC-05`).
4. **Fix Android & macOS release config (`SEC-01`, `SEC-02`, `SEC-06`, `SEC-07`, `SEC-08`):** Add `INTERNET` to `main/AndroidManifest.xml`, configure real release signing + R8, replace `com.example.*` IDs, update `targetSdk`, and add `network.client` entitlement if targeting macOS.
5. **Gate `LogInterceptor` behind `kDebugMode` (`SEC-04`)** and stop closing `hive_box` after every operation (`SEC-10`).

### P1 — Stabilize Architecture, State Management, & Performance
6. **Complete `HomeCubit` BLoC pattern:** Inject `HomeRepo` and `HiveService` via constructor/DI, move all Hive caching into `HomeRepo`, emit `HomeLoading` / `HomeLoaded` / `HomeError`, provide `HomeCubit` above the Navigator (or share cleanly), and replace `FutureBuilder` in `HomeScreen` with `BlocBuilder` + a retry button.
7. **Restore lazy list virtualization:** Replace `SingleChildScrollView` + `ListView.builder(shrinkWrap: true)` with `CustomScrollView` + `SliverList` in `HomeScreen` and `SurahDetailScreen`.
8. **Offload heavy JSON parsing:** Use `compute()` / `Isolate.run()` for parsing the full Quran JSON payload (or fetch surah list metadata first and load surah ayahs on demand / bundle offline JSON).
9. **Add `Dio` timeouts (`SEC-11`)** and replace raw UI error strings with friendly, localized error messages (`SEC-09`).

### P2 — Polish UX, Accessibility, Tests, & Code Hygiene
10. **Fix accessibility gaps:** Add `AppBar` with back navigation to `SurahDetailScreen`, add tooltips/semantics to play buttons and surah cards, replace fixed card heights with `minHeight`/flexible constraints, improve `secondaryFont` contrast (≥ 4.5:1), and add a dedicated Arabic Quran font.
11. **Remove placeholder & dead code:** Wire up or remove `SelectButton` (`Doa` tab) and `TitleBoxWidget` hardcoded prayer times; remove unused `SuwarModel`, `DoaCard`, `SajdaClass`, `modal_progress_hud_nsn`, and `assets/images/image_4.jpg`; unify language/localization and fix `MaterialApp.title`.
12. **Clean up lints & formatting:** Fix `withOpacity` deprecations, `RevelationType` enum casing, `StarPainter.shouldRepaint`, method/file naming typos, and run `dart format`.
13. **Build automated test suite & CI:** Replace the broken counter smoke test with unit tests (models, `DioErrorCases`, `HomeRepo`, `HomeCubit`, audio controller) and widget tests (`OnBoardingScreen`, `HomeScreen`, `SurahDetailScreen`), and run `flutter analyze` + `flutter test` in GitHub Actions.
