# Code Review & Improvement Report — `quran_app`

> **Repository:** `omarek386/quran_app`  
> **Framework / SDK:** Flutter (project constraint `sdk: ^3.7.2`, `flutter: >=3.27.0`)  
> **Scope:** Full static audit of `lib/`, `test/`, `pubspec.yaml`, `pubspec.lock`, `assets/`, and platform manifests (`android/`, `ios/`, `macos/`, `web/`).

---

## 1. Executive Summary

`quran_app` is an early-stage Flutter application that fetches the full Arabic Quran and Sheikh Mishary Alafasy ayah-by-ayah audio metadata from [Al Quran Cloud](https://api.alquran.cloud/v1/quran/ar.alafasy), caches the response locally via Hive, lists all 114 surahs on the home screen, and opens individual surahs with per-ayah audio playback.

The codebase has a clear feature-first folder structure (`core/`, `features/onboarding`, `features/home`, `features/surah`), but currently contains several high-impact runtime bugs, concurrency hazards, and architectural anti-patterns that affect release builds, offline reliability, audio playback, and UI accuracy.

### Findings by Severity

| Severity | Total | Fixed in This PR | Open (Action Needed) | Key Themes |
| :--- | :---: | :---: | :---: | :--- |
| **Critical** | 3 | 3 (partial/full) | 2 (follow-up) | Overlapping/leaked `AudioPlayer` instances, null-dereference crash in `DioErrorCases`, missing Android `INTERNET` permission & macOS client entitlement |
| **High** | 5 | 2 (partial/full) | 5 | Wrong `ayatCount` (`surah.number`), Hive open/close race conditions & offline unhandled refresh, `FutureBuilder` inside `build()` + unused `HomeState`, fragile `.substring(6)` Arabic truncation, broken default test suite |
| **Medium** | 6 | 2 | 5 | Non-virtualized `shrinkWrap` lists, main-thread multi-MB JSON parsing & unguarded `LogInterceptor`, accessibility & contrast gaps, hardcoded UI / dead widgets, security & release config |
| **Low** | 4 | 2 | 4 | Outdated/unused dependencies (`modal_progress_hud_nsn`, legacy `hive` v2), deprecated `withOpacity`, `StarPainter.shouldRepaint`, naming/lint hygiene |

---

## 2. Safe Fixes Implemented in This PR

Only minimal, low-risk, clearly-correct fixes were applied directly in code; larger architectural and behavioral refactors are documented below as actionable recommendations.

| File | Change Made | Why It Is Safe & Clearly Correct |
| :--- | :--- | :--- |
| `lib/features/home/presentation/screens/home_screen.dart` | Passed `surah.ayahs.length` instead of `surah.number` to `SurahCard.ayatCount` | Fixes every Surah card showing its index (`1 AYAT`, `2 AYAT`, …, `114 AYAT`) instead of its true ayah count (`7`, `286`, …, `6`). |
| `lib/core/services/API/Errors/dio_error_cases.dart` & `error_model.dart` | Guarded null `e.response` across all `DioExceptionType` cases and hardened `ErrorModel.fromJson` for missing keys / non-`int` `status` | Eliminates guaranteed `Null check operator used on a null value` and `TypeError` crashes on timeouts, offline requests, and `alquran.cloud` error payloads. |
| `lib/features/surah/repo/surah_repo.dart` & `lib/features/surah/presentation/screens/surah_detail_screen.dart` | Converted `SurahRepo` to a singleton sharing one `AudioPlayer`; stored and cancelled `onPlayerComplete` `StreamSubscription` and stopped playback in `dispose()` | Prevents creating a new leaked `AudioPlayer` on every ayah tap (overlapping audio) and stops audio cleanly when navigating back. |
| `lib/features/home/presentation/cubit/home_cubit.dart` | Attached an error handler to the background `_homeRepo.getData()` refresh call | Prevents unhandled asynchronous exceptions when launching offline with cached Hive data. |
| `lib/core/services/API/consumers/dio_consumer.dart` | Guarded `LogInterceptor` behind `kDebugMode` | Stops release builds from dumping multi-megabyte Quran JSON payloads to system logs. |
| `android/app/src/main/AndroidManifest.xml` | Added `<uses-permission android:name="android.permission.INTERNET"/>` | Unblocks network requests and audio streaming in Android release builds (`--release`). |
| `lib/features/home/presentation/widgets/star_shap.dart` | Implemented property comparison in `StarPainter.shouldRepaint` | Ensures custom star outline repaints whenever its color, stroke width, points, or radius ratio changes. |
| `lib/features/home/presentation/widgets/surah_card.dart` & `doa_widget.dart` | Replaced deprecated `Colors.grey.withOpacity(0.3)` with `Colors.grey.withValues(alpha: 0.3)` | Resolves Flutter 3.27+ `deprecated_member_use` lint warnings without visual change. |
| `lib/features/surah/presentation/widget/surah_widget.dart` | Added `tooltip: 'Play ayah ${ayah.numberInSurah}'` to the ayah play `IconButton` | Provides screen-reader labels and long-press tooltips for every ayah play control. |
| `test/dio_error_cases_test.dart` | Added 5 unit tests covering `DioErrorCases` null-response handling and `ErrorModel.fromJson` | Verifies the error-handling fixes with passing unit tests (`flutter test test/dio_error_cases_test.dart`). |

---

## 3. Detailed Findings

### Critical Severity

#### C-1. Audio Playback Lifecycle, Overlapping Players & Stream Leaks
- **Files:**
  - `lib/features/surah/repo/surah_repo.dart:3-21`
  - `lib/features/surah/presentation/widget/surah_widget.dart:38-47`
  - `lib/features/surah/presentation/screens/surah_detail_screen.dart:20-27`
- **Status:** Partially fixed in this PR (singleton `SurahRepo` + `dispose()` cleanup). Full player state management remains open.
- **Problem:**
  1. Previously, `SurahRepo` instantiated a fresh `AudioPlayer()` on every `SurahRepo()` call. Every tap on `SurahWidget`'s play button created an untracked native `AudioPlayer`, allowing multiple ayahs to play simultaneously with no way to pause, stop, or reclaim native audio resources.
  2. `SurahDetailScreen.initState()` called `SurahRepo().audioPlayer.onPlayerComplete.listen(...)` on a *different* `SurahRepo` instance than `SurahWidget`, and never cancelled the `StreamSubscription` or stopped playback when leaving the screen.
  3. **Remaining gaps:**
     - `SurahWidget` has no playback state UI (play/pause/loading indicator, active ayah highlight, seek/progress bar).
     - `SurahRepo().playAudio(ayah.audio)` is called without catching playback or network errors (e.g., offline streaming failure) and ignores the `ayah.audioSecondary` fallback URLs returned by `api.alquran.cloud`.
     - `SurahRepo` is still a global singleton rather than an injected service or scoped `AudioCubit` with explicit `dispose()`.
- **Recommendation:**
  - Introduce an `AudioPlayerCubit` (or `SurahAudioController`) provided to `SurahDetailScreen` via `BlocProvider`, tracking `{currentAyahNumber, playerState, isLoading, errorMessage}`.
  - Support play/pause/resume toggling, auto-advance to next ayah (optional), fallback to `ayah.audioSecondary` if the primary URL fails, and surface playback errors via `SnackBar`.
  - Dispose the `AudioPlayer` and stream subscriptions cleanly in `Cubit.close()`.

---

#### C-2. Null-Dereference Crash & Schema Mismatch in API Error Handling
- **Files:**
  - `lib/core/services/API/Errors/dio_error_cases.dart:6-46`
  - `lib/core/services/API/Errors/error_model.dart:1-14`
  - `lib/core/services/API/consumers/dio_consumer.dart:9-12`
- **Status:** Crash fixed in this PR; `Dio` timeout configuration remains open.
- **Problem:**
  1. Previously, all timeout, certificate, cancel, connection, and unknown `DioException` cases fell through to `ErrorModel.fromJson(e.response!.data)`. Whenever there is no HTTP response (offline, DNS failure, timeout), `e.response` is `null`, throwing a `TypeError` (`Null check operator used on a null value`) instead of `ServerErrors`.
  2. `ErrorModel.fromJson` assumed keys `"ErrorMessage"` (`String`) and `"status"` (`int`). However, `api.alquran.cloud` returns `{"code": 404, "status": "NOT FOUND", "data": "..."}` (where `status` is a `String` and `ErrorMessage` is absent), and proxies/CDNs can return plain HTML strings.
  3. **Remaining gap:** `DioConsumer` configures no `connectTimeout`, `receiveTimeout`, or `sendTimeout` on `Dio.options`, allowing stalled mobile connections to hang indefinitely.
- **Recommendation:**
  - Configure explicit `BaseOptions` timeouts (e.g., `connectTimeout: Duration(seconds: 15)`, `receiveTimeout: Duration(seconds: 30)`) in `DioConsumer`.
  - Override `ServerErrors.toString()` to return `errorModel.errorMessage` so UI error surfaces show human-readable messages instead of `Instance of 'ServerErrors'`.

---

#### C-3. Missing Network Permissions / Entitlements & Placeholder Release Config
- **Files:**
  - `android/app/src/main/AndroidManifest.xml:1-46`
  - `macos/Runner/Release.entitlements:1-9` & `macos/Runner/DebugProfile.entitlements:1-13`
  - `android/app/build.gradle.kts:9, 24-38`
- **Status:** Android `INTERNET` permission fixed in this PR; macOS entitlements and Gradle release settings remain open.
- **Problem:**
  1. `android/app/src/main/AndroidManifest.xml` omitted `<uses-permission android:name="android.permission.INTERNET"/>` (only present in `src/debug/AndroidManifest.xml`), causing Android release builds to fail all API and audio network calls.
  2. `macos/Runner/Release.entitlements` and `DebugProfile.entitlements` omit `com.apple.security.network.client`, blocking outbound HTTPS traffic in sandboxed macOS builds.
  3. `android/app/build.gradle.kts` hardcodes `minSdk = 30` (Android 11+, needlessly excluding older devices) and `targetSdk = 33` (below current Google Play Store requirements of API 34/35+), uses placeholder `applicationId = "com.example.quran_app"`, and signs `release` builds with the `debug` signing config.
- **Recommendation:**
  - Add `<key>com.apple.security.network.client</key><true/>` to both macOS `.entitlements` files if macOS is a supported target.
  - Use `flutter.minSdkVersion` (or API 23/24) and `flutter.targetSdkVersion` (API 35) in `android/app/build.gradle.kts`, set a unique reverse-domain `applicationId`, and configure a proper release keystore before store distribution.

---

### High Severity

#### H-1. Incorrect Ayat Count Displayed on Every Surah Card
- **File:** `lib/features/home/presentation/screens/home_screen.dart:61-63`
- **Status:** Fixed in this PR.
- **Problem:** `SurahCard(ayatCount: snapshot.data!.data.surahs[index].number, ...)` passed the Surah's 1–114 ordinal number instead of `surah.ayahs.length`. Every Surah displayed the wrong verse count (e.g., Al-Fatihah showed `1 AYAT` instead of `7 AYAT`; Al-Baqarah showed `2 AYAT` instead of `286 AYAT`).
- **Fix Applied:** Changed to `snapshot.data!.data.surahs[index].ayahs.length`.

---

#### H-2. `HomeCubit` Unused States, `FutureBuilder` in `build()`, and Router Cubit Leaks
- **Files:**
  - `lib/features/home/presentation/screens/home_screen.dart:39-47`
  - `lib/features/home/presentation/cubit/home_cubit.dart:11-36`
  - `lib/features/home/presentation/cubit/home_state.dart:1-20`
  - `lib/core/router/app_router.dart:14-38`
- **Status:** Open — Recommended refactor.
- **Problem:**
  1. `HomeScreen` is a `StatelessWidget` that invokes `BlocProvider.of<HomeCubit>(context).getSwarData()` directly inside `build()` as the `future` argument to `FutureBuilder`. Every rebuild (rotation, window resize, keyboard, returning from `SurahDetailScreen`) re-triggers Hive I/O, full-Quran JSON deserialization, and a full network download!
  2. `HomeState` defines `HomeInitial`, `HomeLoading`, `HomeLoaded`, and `HomeError`, yet `HomeLoading` and `HomeLoaded` are never emitted, and no widget uses `BlocBuilder`. When `getSwarData()` catches an error, it calls `emit(HomeError(...))` and returns `null`, so `FutureBuilder` ignores the error and renders `'No Data'` with no retry button.
  3. `AppRouter.onGenetationRoute` (also misspelled) creates a brand-new `HomeCubit(apiConsumer: DioConsumer(dio: Dio()))` at the top of the method before the `switch`:
     - Navigating to `Routes.surahDetail` or the fallback error route instantiates a `HomeCubit` that is never provided or closed (resource leak).
     - `OnBoardingScreen` and `HomeScreen` receive completely separate `HomeCubit` instances, defeating the prefetch started in `OnBoardingScreen.initState()`.
  4. Line 34 (`Surah surah = settings.arguments as Surah;`) performs an unchecked cast that crashes if `arguments` is null or of another type.
- **Recommendation:**
  - Provide a single shared `HomeCubit` above `MaterialApp` (or inject `HomeRepo` via `RepositoryProvider`), have `HomeCubit.loadQuranData()` emit `HomeLoading`, `HomeLoaded(data)`, and `HomeError(message)` properly, and replace `FutureBuilder` in `HomeScreen` with `BlocBuilder<HomeCubit, HomeState>` including a retry action on error.
  - Only instantiate route-specific cubits inside their matching `case` branch, validate `settings.arguments is Surah`, and rename `onGenetationRoute` → `onGenerateRoute`.

---

#### H-3. Hive Concurrency Races, Repeated Box Open/Close & Untyped Cache Storage
- **Files:**
  - `lib/core/services/DataBase/hive/hive_service.dart:26-97`
  - `lib/features/home/repo/home_repo.dart:15-25`
  - `lib/features/home/presentation/cubit/home_cubit.dart:16-35`
- **Status:** Unhandled offline refresh exception fixed in this PR; Hive open/close & storage design remain open.
- **Problem:**
  1. Every method in `HiveService` (`put`, `get`, `putIfAbsent`, `getAll`, `delete`, `containsKey`, `getLength`, `clear`) opens the box and immediately calls `await box.close()`, contradicting the file's own comments on lines 26 and 99. Because `OnBoardingScreen.initState()` and `HomeScreen` (plus the background refresh) invoke `HiveService().get` and `HiveService().put` concurrently on the same box (`'hive_box'`), one call can close the box while another is mid-read or mid-write, causing `HiveError: Box has already been closed`.
  2. Storing the entire Quran (`quranData.toJson()`, ~5–7 MB of deeply nested maps and 6,236 ayah objects) under a single untyped Hive key forces full-graph serialization on the UI thread on every launch. On reload, Hive returns nested maps as `Map<dynamic, dynamic>`, which only works today because `QuranData.fromJson(json)` uses untyped `dynamic` parameters.
  3. On every app launch with cached data, `HomeCubit` triggers an unconditional background download of the entire Quran — even though Quran text is immutable!
- **Recommendation:**
  - Open `'hive_box'` once during `HiveService.init()` and keep it open for the app lifetime (remove `await box.close()` from read/write helpers).
  - Avoid re-downloading the entire 5–7 MB Quran on every launch once cached; instead version the cache key (e.g., `quran_ar_alafasy_v1`) or provide a manual refresh / reciter switch.
  - Consider storing either the raw JSON string (encoded/decoded in a background isolate via `compute()`) or per-Surah keys (`surah_1`..`surah_114`) plus a lightweight index so the Home screen loads instantaneously without deserializing all 6,236 ayahs upfront.

---

#### H-4. Fragile Arabic Surah Name Truncation & Missing Arabic/RTL Polish
- **Files:**
  - `lib/features/home/presentation/screens/home_screen.dart:64-65`
  - `lib/features/home/presentation/widgets/surah_card.dart:115-123`
  - `lib/features/surah/presentation/widget/surah_widget.dart:53-60`
  - `lib/features/onboarding/presentation/screens/on_boarding_screen.dart:45, 68`
- **Status:** Open — Recommended.
- **Problem:**
  1. `home_screen.dart:64-65` strips the `"سُورَةُ "` prefix via hardcoded `.substring(6)`. With Arabic diacritics (tashkeel), `"سُورَةُ "` is **8** UTF-16 code units (`س`+`ُ`+`و`+`ر`+`َ`+`ة`+`ُ`+space), so `.substring(6)` slices mid-word/diacritic, leaving an orphaned damma (`ُ`) and leading space — and throws a `RangeError` if any title has fewer than 6 code units.
  2. `SurahCard` renders `nameArabic` without `textDirection: TextDirection.rtl`, without `Flexible`, and without `overflow`/`maxLines`, risking horizontal `RenderFlex overflow` on narrow viewports or long names.
  3. `SurahWidget` sets `textDirection: TextDirection.rtl` (good), but uses the default platform font in bold without a dedicated Quranic Uthmani/Naskh font or increased line height (`height: 1.8–2.2`), causing tashkeel/harakat marks to clip or collide vertically. Also lacks `SelectableText` or proper Bismillah handling (in `api.alquran.cloud`, Ayah 1 of non-Fatihah/non-Tawbah surahs includes Bismillah inline).
  4. UI copy inconsistently mixes Indonesian (`'Baca Al-Quran Degan Mudah'` — typo for *"Dengan"*, `'Baca Sekarang'`, `'Surat'`, `'Doa'`, `'Shubuh'`) and English (`'My Quran'`, `'Read the Quran Easily'`, `'Categories'`), while `MaterialApp.title` (`lib/main.dart:26`) is still `'Flutter Demo'` and no `flutter_localizations` setup exists.
- **Recommendation:**
  - Strip the Surah prefix safely with a diacritic-aware regex (e.g., `name.replaceFirst(RegExp(r'^سُ?ورَ?ةُ?\s+'), '')`) instead of `.substring(6)`.
  - Add `textDirection: TextDirection.rtl` to `SurahCard`'s Arabic text, wrap in `Flexible` with `overflow: TextOverflow.ellipsis`, bundle a Quranic font (e.g., Amiri / Scheherazade New / KFGQPC Uthmanic Script) in `pubspec.yaml`, and set `height: 1.9` on ayah text.
  - Standardize app language and configure `flutter_localizations` + `l10n` for English/Arabic/Indonesian support.

---

#### H-5. Broken Default Test Suite & Minimal Test Coverage
- **File:** `test/widget_test.dart:1-32`
- **Status:** Partially addressed in this PR (`test/dio_error_cases_test.dart` added); `test/widget_test.dart` and broader coverage remain open.
- **Problem:**
  - Running `flutter test` currently **fails** on `test/widget_test.dart`, which is still the stock Flutter counter smoke test:
    1. Pumping `MyApp` mounts `OnBoardingScreen`, whose `initState()` immediately calls `HomeCubit.getSwarData()` → `HiveService().get(...)`, throwing `HiveError: You need to initialize Hive or provide a path to store the box.`
    2. It asserts `find.text('0')` and `find.byIcon(Icons.add)`, which do not exist in the app.
  - Beyond the new `test/dio_error_cases_test.dart` unit tests, there are **no** model, repository, cubit, audio, or widget tests covering the codebase.
  - Direct singleton calls (`HiveService()`, `SurahRepo()`) and hardwired `DioConsumer(dio: Dio())` inside `AppRouter` prevent clean test isolation without dependency injection.
- **Recommendation:**
  - Inject `HomeRepo`, `HiveService`, and `SurahRepo` via constructors (with default fallbacks if needed) so tests can supply fakes/mocks.
  - Replace `test/widget_test.dart` with real widget tests (Onboarding → Home navigation, Surah list rendering, SurahDetail rendering) and add unit tests for:
    - `QuranData.fromJson` / `toJson` round-trip (including `sajda` boolean vs `SajdaClass` object handling).
    - `DioErrorCases` & `ErrorModel` across all `DioExceptionType` values.
    - `HomeCubit` cache-hit, cache-miss, and offline-error transitions.

---

### Medium Severity

#### M-1. Non-Virtualized Lists (`shrinkWrap: true` Inside `SingleChildScrollView`)
- **Files:**
  - `lib/features/home/presentation/screens/home_screen.dart:22, 48-51`
  - `lib/features/surah/presentation/screens/surah_detail_screen.dart:33, 60-66`
- **Status:** Open — Recommended.
- **Problem:** Placing `ListView.builder(shrinkWrap: true, physics: NeverScrollableScrollPhysics())` inside a `SingleChildScrollView` disables lazy sliver virtualization. Flutter eagerly inflates and lays out all 114 `SurahCard`s on the Home screen and all **286** `SurahWidget`s at once when opening Surah Al-Baqarah, causing visible jank on low/mid-range devices.
- **Recommendation:** Replace `SingleChildScrollView` + `Column` + `ListView.builder(shrinkWrap: true)` with a `CustomScrollView` containing `SliverToBoxAdapter` (for the header) and `SliverList.builder` (for Surahs / Ayahs).

---

#### M-2. Main-Thread Multi-Megabyte JSON Parsing & Production Body Logging
- **Files:**
  - `lib/core/services/API/consumers/dio_consumer.dart:11`
  - `lib/core/services/API/constants/api_endpoints.dart:2`
  - `lib/features/home/repo/home_repo.dart:15-24`
  - `lib/features/home/presentation/cubit/home_cubit.dart:22`
- **Status:** `LogInterceptor` guarded with `kDebugMode` in this PR; background-isolate parsing and endpoint pagination remain open.
- **Problem:**
  1. Previously, `LogInterceptor(responseBody: true, requestBody: true)` logged the entire multi-MB Quran API JSON response unconditionally, including in release builds.
  2. `QuranData.fromJson(...)` parses all 114 surahs and 6,236 ayahs synchronously on the main UI isolate, blocking frame rendering during initial load and cache reads.
  3. Downloading the entire Quran in one endpoint (`/v1/quran/ar.alafasy`) delays first-contentful paint on slow connections compared to loading Surah metadata first (`/v1/surah`) and fetching/caching individual surahs on demand (`/v1/surah/{number}/ar.alafasy`).
- **Recommendation:**
  - Offload JSON parsing to a background isolate via Flutter's `compute()` (or `Isolate.run()`).
  - Consider fetching the lightweight 114-surah metadata list first for fast startup, then fetching/caching surah ayahs on demand (or pre-bundling the immutable Arabic Quran text as a compressed local JSON asset and only streaming/caching audio).

---

#### M-3. Accessibility (a11y) & Dynamic Font Scaling Gaps
- **Files:**
  - `lib/features/home/presentation/screens/home_screen.dart:53`
  - `lib/features/home/presentation/widgets/surah_card.dart:46, 75-123`
  - `lib/features/home/presentation/widgets/doa_widget.dart:41`
  - `lib/features/surah/presentation/widget/surah_widget.dart:38-47`
  - `lib/features/home/presentation/widgets/title_box_widget.dart:15-19`
  - `lib/features/onboarding/presentation/screens/on_boarding_screen.dart:31, 48`
  - `lib/core/themes/app_color.dart:6`
- **Status:** Play button `tooltip` added in this PR; remaining a11y items open.
- **Problem:**
  1. `HomeScreen` wraps each `SurahCard` in `GestureDetector` rather than `InkWell` / `Semantics(button: true)`, omitting touch ripples, keyboard focusability, and screen-reader button traits.
  2. `SurahCard` (`height: 68.h`) and `DoaCard` (`height: 85.h`) use fixed container heights instead of `constraints: BoxConstraints(minHeight: ...)`, causing text clipping/overflow when users enable OS large-font accessibility scaling.
  3. `AppColor.secondaryFont` (`#A8A8A8`) on white (`#FFFFFF`) yields a contrast ratio of **2.38:1**, failing WCAG 2.1 AA (4.5:1 minimum for normal text).
  4. Decorative illustrations (`quran_1.jpg`, `image_4.png`) lack `excludeFromSemantics: true` (or meaningful `semanticLabel`).
- **Recommendation:**
  - Replace `GestureDetector` on `SurahCard` with `Material` + `InkWell` and wrap cards in `Semantics(button: true, label: 'Surah ${surah.number}, ${surah.englishName}, ${surah.ayahs.length} ayahs')`.
  - Switch fixed card heights to `minHeight` constraints with flexible padding.
  - Darken `AppColor.secondaryFont` to at least `#6E6E6E` (5.07:1 on white) and mark decorative images with `excludeFromSemantics: true`.

---

#### M-4. Unwired / Hardcoded UI Controls & Dead Code
- **Files:**
  - `lib/features/home/presentation/widgets/title_box_widget.dart:45-76`
  - `lib/features/home/presentation/widgets/select_boutton.dart:12-77`
  - `lib/features/home/presentation/widgets/doa_widget.dart:1-109`
  - `lib/features/home/data/suwar_model.dart:1-40`
  - `lib/features/home/data/sec_api.dart:7-9, 131, 176-198`
  - `assets/images/image_4.jpg`
- **Status:** Open — Recommended.
- **Problem:**
  1. `TitleBoxWidget` displays hardcoded static values (`'19:21'`, `'Ramadan 23, 1444 AH'`, `'Shubuh  4:17 AM'`) and a no-op `MaterialButton(onPressed: () {})`.
  2. `SelectButton` toggles local `_selectedOption` (`'Surat'` / `'Doa'`) visually, but exposes no callback and does not change the list displayed in `HomeScreen`. Also starts with `_selectedOption = null` so neither tab appears active initially.
  3. Dead code & unused assets still shipped in the repo/bundle:
     - `lib/features/home/data/suwar_model.dart` (legacy model, never imported).
     - `lib/features/home/presentation/widgets/doa_widget.dart` (`DoaCard`, never imported).
     - `welcomeFromJson`, `welcomeToJson`, and `SajdaClass` in `sec_api.dart` (unused Quicktype output; `Ayah.sajda` is typed as `dynamic` because the API returns `false` or a `Map` object).
     - `assets/images/image_4.jpg` (51 KB unused duplicate of `image_4.png`), while `image_4.png` (493 KB, 1252×1012) is decoded at full resolution despite rendering at `207.w × 196.h`.
- **Recommendation:**
  - Wire `SelectButton` via a callback/state or hide the `'Doa'` tab until Doa data exists; replace static clock/prayer placeholders with real time/prayer calculation or remove misleading hardcoded dates.
  - Remove unused files (`suwar_model.dart`, `image_4.jpg`) and optimize `image_4.png` (compress/resize or pass `cacheWidth`).
  - Properly model `Ayah.sajda` (e.g., `SajdaInfo?` parsing `false` → `null` and `Map` → `SajdaClass.fromJson`).

---

#### M-5. Security & Defensive Validation Considerations
- **Files:**
  - `lib/core/services/API/consumers/dio_consumer.dart:11`
  - `lib/features/surah/repo/surah_repo.dart:12-14`
  - `android/app/build.gradle.kts:33-38`
- **Status:** `LogInterceptor` guarded with `kDebugMode` in this PR; remaining items open.
- **Problem:**
  1. `SurahRepo.playAudio(String audioUrl)` passes API-sourced URLs directly to `UrlSource(audioUrl)` without verifying `https://` scheme or non-empty URI validity.
  2. `DioConsumer` had unconditional request/response body logging (now restricted to `kDebugMode`); if authenticated user endpoints are added later, avoid logging authorization headers even in debug logs.
  3. `android/app/build.gradle.kts` signs release builds with debug keys (`signingConfigs.getByName("debug")`) and has no ProGuard/R8 shrinking (`isMinifyEnabled`) configured.
- **Recommendation:**
  - Validate `Uri.tryParse(audioUrl)` has `scheme == 'https'` before invoking `AudioPlayer.play`.
  - Configure proper release signing via environment/key.properties (excluded from git) and enable R8 minification for production Android releases.

---

#### M-6. UI Layout & Navigation Polish
- **Files:**
  - `lib/features/surah/presentation/screens/surah_detail_screen.dart:31-58`
  - `lib/features/home/presentation/screens/home_screen.dart:24`
  - `lib/features/onboarding/presentation/screens/on_boarding_screen.dart:54-56`
- **Status:** Open — Recommended.
- **Problem:**
  1. `SurahDetailScreen` has no `AppBar` or visible back button — on iOS/web/desktop users have no visible back affordance unless they know the swipe gesture.
  2. `HomeScreen` applies `padding: EdgeInsets.only(left: 20.w)` with no symmetric right padding, relying on inner widgets (`SurahCard`'s `margin: EdgeInsets.only(right: 13.w)`) for uneven horizontal spacing (`20.w` left vs `13.w` right).
  3. `OnBoardingScreen` uses `Navigator.pushNamed(context, Routes.home)` instead of `pushReplacementNamed`, allowing the back button from `HomeScreen` to return to Onboarding on every launch.
- **Recommendation:**
  - Add an `AppBar` (or back `IconButton`) to `SurahDetailScreen`, use `pushReplacementNamed` from `OnBoardingScreen`, and standardize horizontal padding via `EdgeInsets.symmetric(horizontal: 20.w)`.

---

### Low Severity

#### L-1. Dependency Health & Unused Package
- **Files:** `pubspec.yaml:30-54`, `pubspec.lock`
- **Status:** Open — Recommended.
- **Findings (`flutter pub outdated`):**
  - **Unused direct dependency:** `modal_progress_hud_nsn: ^0.5.1` is declared in `pubspec.yaml:40` but never imported anywhere in `lib/` or `test/`.
  - **Unmaintained local storage package:** `hive_flutter: ^1.1.0` resolves `hive: 2.2.3`, which has been unmaintained since 2022.
  - **Outdated direct/dev packages (locked versions vs latest):**
    | Package | Locked | Latest | Notes |
    | :--- | :--- | :--- | :--- |
    | `audioplayers` | `6.4.0` | `6.8.1` | Minor/patch bug fixes across platforms |
    | `dio` | `5.8.0+1` | `5.11.1` | Minor/patch updates |
    | `flutter_bloc` | `9.1.0` | `9.1.3` | Patch updates (`bloc` `9.0.0` → `9.2.3`) |
    | `cupertino_icons` | `1.0.8` | `2.0.0` | Major version available (`1.0.9` compatible) |
    | `flutter_lints` | `5.0.0` | `6.0.0` | Updated recommended Flutter lint rules |
- **Recommendation:**
  - Remove unused `modal_progress_hud_nsn`.
  - Run `flutter pub upgrade` to pick up compatible `audioplayers`, `dio`, and `flutter_bloc` fixes.
  - Plan migration from legacy `hive` v2 to `hive_ce` / `hive_ce_flutter` (drop-in maintained community fork) or `drift` / `sqflite` for structured relational queries (surahs, ayahs, bookmarks, search).

---

#### L-2. Static Analysis Warnings & Deprecated APIs
- **Files:**
  - `lib/features/home/data/sec_api.dart:200`
  - `lib/features/home/presentation/widgets/surah_card.dart:54` *(fixed)*
  - `lib/features/home/presentation/widgets/doa_widget.dart:49` *(fixed)*
- **Problem:**
  - `RevelationType.MECCAN` and `RevelationType.MEDINAN` trigger `constant_identifier_names` lint infos (Dart enum values should use `lowerCamelCase`: `meccan`, `medinan`).
  - `Colors.grey.withOpacity(0.3)` triggered `deprecated_member_use` infos (resolved in this PR via `.withValues(alpha: 0.3)`).
- **Recommendation:** Rename enum values to `meccan` / `medinan` and keep `flutter analyze` green in CI.

---

#### L-3. `StarPainter.shouldRepaint` Always Returned `false`
- **File:** `lib/features/home/presentation/widgets/star_shap.dart:50`
- **Status:** Fixed in this PR.
- **Problem:** Returning `false` unconditionally prevented the star badge from repainting if `color`, `strokeWidth`, `points`, or `innerRadiusRatio` changed dynamically (e.g., on theme switch or selection state).

---

#### L-4. Naming Conventions & Code Hygiene
- **Files:** Multiple under `lib/`
- **Status:** Open — Recommended.
- **Observations:**
  - Directory casing violates Dart's `snake_case` convention: `lib/core/services/API/`, `lib/core/services/API/Errors/`, `lib/core/services/DataBase/`.
  - Folder naming inconsistency: `lib/features/home/presentation/widgets/` (plural) vs `lib/features/surah/presentation/widget/` (singular).
  - Typos in files and symbols: `select_boutton.dart`, `star_shap.dart`, `onGenetationRoute`, `getSwarData`, `sec_api.dart`, `HomeLoaded.welcome`.
  - `home_cubit.dart:1` imports `package:flutter/material.dart` solely for `@immutable` (can use `package:flutter/foundation.dart` or `package:meta/meta.dart`).
  - `lib/main.dart:26` still sets `MaterialApp(title: 'Flutter Demo')` and `ColorScheme.fromSeed(seedColor: Colors.deepPurple)` instead of matching `AppColor.primary`.

---

## 4. Prioritized Action Roadmap

### Phase 1 — Immediate Stability (Quick Wins)
1. **Fix remaining `HiveService` lifecycle bug:** Keep `'hive_box'` open after `HiveService.init()` instead of closing it on every read/write (`hive_service.dart`).
2. **Eliminate `FutureBuilder` in `build()`:** Emit `HomeLoading` / `HomeLoaded` / `HomeError` from `HomeCubit`, share one `HomeCubit` across onboarding & home, and switch `HomeScreen` to `BlocBuilder` with a retry button.
3. **Fix Arabic Surah prefix stripping:** Replace `.substring(6)` with diacritic-safe prefix removal (`home_screen.dart:64-65`).
4. **Add `Dio` timeouts** and override `ServerErrors.toString()`.

### Phase 2 — Core Experience & Quality
5. **Build `AudioPlayerCubit`:** Support play/pause/loading state per ayah, `audioSecondary` fallback, error `SnackBar`, and proper `AudioPlayer.dispose()`.
6. **Virtualize scrolling:** Migrate `HomeScreen` and `SurahDetailScreen` from `SingleChildScrollView` + `shrinkWrap` `ListView` to `CustomScrollView` + `SliverList.builder`.
7. **Upgrade Arabic typography & accessibility:** Bundle a Uthmani/Naskh Quran font with generous line height, replace fixed card heights with `minHeight`, use `InkWell` + `Semantics`, and raise `secondaryFont` contrast to WCAG AA.
8. **Repair & expand tests:** Inject dependencies, replace the broken counter test in `test/widget_test.dart`, and add unit/widget tests for models, error handling, cubit states, and screens.

### Phase 3 — Production & Architecture Hardening
9. **Optimize startup payload:** Fetch Surah metadata first (or bundle immutable Arabic Quran text as a local asset) and parse large JSON off the UI isolate using `compute()`.
10. **Clean up & modernize:** Remove dead code/assets (`suwar_model.dart`, `doa_widget.dart`, `image_4.jpg`, `modal_progress_hud_nsn`), migrate `hive` v2 → `hive_ce` (or `drift`), update Android `applicationId`/`minSdk`/`targetSdk`/signing, and add macOS network client entitlement.
