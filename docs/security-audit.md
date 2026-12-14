# Security Audit Report — `omarek386/quran_app`

- **Repository:** `omarek386/quran_app`
- **Audited Commit:** `6fd96b2` (`main`)
- **Audit Date:** 2026-12-14
- **Scope:** Full repository static review (all Dart source files in `lib/`, tests in `test/`, `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `assets/`, and platform configurations under `android/`, `ios/`, `macos/`, `linux/`, `windows/`, `web/`).
- **Methodology:** Manual file-by-file source and configuration review, pattern scanning for secrets and insecure platform flags, and local static toolchain checks. No dynamic penetration testing, live network interception, or online CVE database lookup was performed; items requiring runtime or external confirmation are explicitly marked **`needs verification`**.

---

## Executive Summary

`quran_app` is an unauthenticated, read-only Flutter application that fetches Quran surah/ayah text and recitation audio URLs from a public HTTPS API (`api.alquran.cloud`), caches the payload locally in Hive, and streams ayah audio via `audioplayers`.

No hardcoded secrets, API keys, tokens, private keys, authentication bypasses, or TLS verification overrides were found in the repository. Because the app handles only public read-only religious text/audio and collects no user credentials or PII, **no Critical vulnerabilities** were identified.

However, the audit identified **3 High**, **7 Medium**, **5 Low**, and **4 Informational** findings affecting release readiness, runtime availability (crashes/DoS on network errors), production log leakage, unvalidated remote media URLs, macOS sandbox networking, and dependency hygiene.

| Severity | Count | Finding IDs |
| :--- | :---: | :--- |
| **Critical** | 0 | — |
| **High** | 3 | `SEC-01`, `SEC-02`, `SEC-03` |
| **Medium** | 7 | `SEC-04`, `SEC-05`, `SEC-06`, `SEC-07`, `SEC-08`, `SEC-09`, `SEC-10` |
| **Low** | 5 | `SEC-11`, `SEC-12`, `SEC-13`, `SEC-14`, `SEC-15` |
| **Info** | 4 | `SEC-16`, `SEC-17`, `SEC-18`, `SEC-19` |

---

## 1. Attack Surface Overview

| Surface | Observed Implementation | Exposure Assessment |
| :--- | :--- | :--- |
| **Authentication & Sessions** | None. No login, tokens, cookies, or user accounts exist. | Low — no credential/session attack surface. |
| **Network Client (`Dio`)** | Single public `GET` endpoint (`https://api.alquran.cloud/v1/quran/ar.alafasy`) via `DioConsumer`. | Medium — untrusted JSON response parsed without schema validation; full response body logged in release builds; crashes on transport errors. |
| **Media Streaming (`audioplayers`)** | Streams arbitrary URL strings from `ayah.audio` using `UrlSource(audioUrl)`. | Medium — remote/cached URLs are not validated for HTTPS scheme or trusted hostnames before playback. |
| **Local Storage (`hive_flutter`)** | Unencrypted local box `hive_box` storing key `quran_data` (serialized `QuranData` map). | Low–Medium — stores public data only, but `HiveService` closes the box after every operation (concurrency hazard) and Android `allowBackup` is left at default. |
| **Platform IPC / Deep Links** | Only Android `MainActivity` is exported (`MAIN`/`LAUNCHER`); no custom URI schemes, WebViews, or native platform channels (`MainActivity.kt` and `AppDelegate.swift` are default Flutter templates). | Low — minimal IPC surface. |
| **User Input** | No text input fields, search bars, or file pickers exist in the UI. | Low — no direct user-typed injection vectors today. |
| **Secrets & Credentials** | Pattern scan and full file inspection found no API keys, bearer tokens, `.env` files, keystores, or service config files. | Clean. |

---

## 2. Findings Table

| ID | Severity | Category | Summary | Evidence (File Paths) | Status / Verification |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `SEC-01` | **High** | Platform / Release Config | Android release build is signed with the debug keystore and has no R8/ProGuard shrinking or obfuscation configured. | `android/app/build.gradle.kts` (lines 33–39) | Verified in source |
| `SEC-02` | **High** | Permissions | `android.permission.INTERNET` is declared only in `debug` and `profile` manifests, not in `main/AndroidManifest.xml`. | `android/app/src/main/AndroidManifest.xml`, `android/app/src/debug/AndroidManifest.xml` (line 6), `android/app/src/profile/AndroidManifest.xml` (line 6) | Missing in main manifest; whether a transitive plugin manifest merges `INTERNET` at release build time **`needs verification`** |
| `SEC-03` | **High** | Error Handling / Availability | `DioErrorCases.throwDioExceptions` force-unwraps `e.response!.data` and `e.response!.statusCode` even for transport errors where `e.response` is `null`, and `ErrorModel.fromJson` expects keys (`ErrorMessage`, integer `status`) that do not match `api.alquran.cloud` or non-JSON responses. | `lib/core/services/API/Errors/dio_error_cases.dart` (lines 7–45), `lib/core/services/API/Errors/error_model.dart` (lines 7–12) | Verified in source |
| `SEC-04` | **Medium** | Logging / Info Exposure | `DioConsumer` unconditionally attaches `LogInterceptor(responseBody: true, requestBody: true)` in all build modes; unguarded `log()` calls also exist in repo/UI. | `lib/core/services/API/consumers/dio_consumer.dart` (line 11), `lib/features/home/repo/home_repo.dart` (line 23), `lib/features/home/presentation/screens/home_screen.dart` (line 45) | Verified in source |
| `SEC-05` | **Medium** | Input Validation / Network | Remote `ayah.audio` URLs from JSON/Hive cache are passed directly to `UrlSource(audioUrl)` without validating `https://` scheme or trusted audio hostnames. | `lib/features/surah/repo/surah_repo.dart` (lines 6–8), `lib/features/surah/presentation/widget/surah_widget.dart` (line 40), `lib/features/home/data/sec_api.dart` (line 149) | Verified in source; whether live `api.alquran.cloud` responses currently emit `https://` or `http://` audio URLs **`needs verification`** |
| `SEC-06` | **Medium** | Platform / Permissions | macOS App Sandbox is enabled, but `com.apple.security.network.client` entitlement is absent in both `Release.entitlements` and `DebugProfile.entitlements`. | `macos/Runner/Release.entitlements` (lines 4–8), `macos/Runner/DebugProfile.entitlements` (lines 4–11) | Verified in source; runtime block on macOS **`needs verification`** |
| `SEC-07` | **Medium** | Platform / Release Config | Placeholder bundle/application IDs (`com.example.quran_app` / `com.example.quranApp`) remain across Android, iOS, macOS, and Linux targets. | `android/app/build.gradle.kts` (lines 9, 24), `android/app/src/main/kotlin/com/example/quran_app/MainActivity.kt` (line 1), `ios/Runner.xcodeproj/project.pbxproj` (lines 371, 550, 572), `macos/Runner/Configs/AppInfo.xcconfig` (line 11), `linux/CMakeLists.txt` (line 10) | Verified in source |
| `SEC-08` | **Medium** | Platform Config | Android `targetSdk = 33` is outdated (misses newer OS security defaults and Play Store target-API compliance) and `minSdk = 30` is unusually high without documented rationale. | `android/app/build.gradle.kts` (lines 27–28) | Verified in source; store submission requirements **`needs verification`** against current Google Play policy |
| `SEC-09` | **Medium** | Input Validation / Error Handling | Untrusted JSON, Hive cache snapshots, route arguments, and surah names undergo unchecked casts, force-unwraps (`!`), unguarded `.substring(6)`, unawaited background refresh, and raw exception strings rendered directly in the UI. | `lib/features/home/data/sec_api.dart` (lines 18–160), `lib/features/home/presentation/cubit/home_cubit.dart` (lines 21–31), `lib/core/router/app_router.dart` (line 34), `lib/features/home/presentation/screens/home_screen.dart` (lines 46, 64–65), `lib/core/services/API/consumers/dio_consumer.dart` (lines 24, 44, 64, 84, 104) | Verified in source |
| `SEC-10` | **Medium** | Data Storage / Concurrency | `HiveService` closes the Hive box at the end of every single `get`/`put` call while `OnBoardingScreen`, `HomeScreen`, and background refresh invoke `getSwarData()` concurrently. | `lib/core/services/DataBase/hive/hive_service.dart` (lines 38–97), `lib/features/home/presentation/cubit/home_cubit.dart` (lines 16–35), `lib/features/onboarding/presentation/screens/on_boarding_screen.dart` (line 18), `lib/features/home/presentation/screens/home_screen.dart` (line 40) | Verified in source; exact runtime crash frequency under concurrent loads **`needs verification`** |
| `SEC-11` | **Low** | Network / Availability | `Dio` instance is created with no `connectTimeout`, `receiveTimeout`, or `sendTimeout`, risking indefinite hung connections on degraded networks. | `lib/core/services/API/consumers/dio_consumer.dart` (lines 9–12), `lib/core/router/app_router.dart` (line 15) | Verified in source |
| `SEC-12` | **Low** | Data Storage / Privacy | Android `android:allowBackup` is not explicitly set to `false`, and Hive data is stored unencrypted on disk. | `android/app/src/main/AndroidManifest.xml` (lines 2–5), `lib/core/services/DataBase/hive/hive_service.dart` (lines 15–35) | Verified in source |
| `SEC-13` | **Low** | Dependencies | `hive` (`2.2.3`) / `hive_flutter` (`1.1.0`) are unmaintained upstream; 29 locked dependencies in `pubspec.lock` have newer compatible releases, and Android uses Kotlin Gradle plugin `1.8.22`. | `pubspec.yaml` (lines 36–43, 53), `pubspec.lock`, `android/settings.gradle.kts` (lines 20–23), `android/gradle/wrapper/gradle-wrapper.properties` (line 5) | Outdated versions verified via `flutter pub outdated`; CVE status of locked versions **`needs verification`** |
| `SEC-14` | **Low** | Supply Chain | `modal_progress_hud_nsn` (`^0.5.1`, locked `0.5.1`) is declared in `pubspec.yaml` but unused across `lib/` and `test/`. | `pubspec.yaml` (line 40), `pubspec.lock` (lines 299–306) | Verified in source |
| `SEC-15` | **Low** | Web Platform Config | `web/index.html` defines no Content-Security-Policy (CSP) meta tag and retains template metadata. | `web/index.html` (lines 1–39), `web/manifest.json` (lines 1–36) | Verified in source; server-side HTTP security headers **`needs verification`** |
| `SEC-16` | **Info** | Secrets & Transport Baseline | No hardcoded credentials, secrets, TLS certificate bypasses (`badCertificateCallback`), or cleartext exceptions (`usesCleartextTraffic` / `NSAllowsArbitraryLoads`) were found. | Entire repository | Verified via full review & ripgrep scan |
| `SEC-17` | **Info** | Transport Security | No TLS certificate pinning is configured. Acceptable for public read-only Quran data; re-evaluate if authenticated APIs are introduced. | `lib/core/services/API/consumers/dio_consumer.dart` | Verified in source |
| `SEC-18` | **Info** | Privacy | Requests to `api.alquran.cloud` and audio CDN hosts expose user IP addresses and request metadata to third-party operators; no privacy policy is documented in the repository. | `lib/core/services/API/constants/api_endpoints.dart` (line 2), `lib/features/surah/repo/surah_repo.dart` (line 7) | Verified in source |
| `SEC-19` | **Info** | Build Hygiene | Legacy `android.enableJetifier=true` is enabled, and unused asset `assets/images/image_4.jpg` is bundled into app packages. | `android/gradle.properties` (line 3), `pubspec.yaml` (lines 66–67), `assets/images/image_4.jpg` | Verified in source |

---

## 3. Detailed Technical Analysis & Remediation Suggestions

### 3.1 Platform Configuration & Permissions

#### `SEC-01` (High) — Android Release Signing with Debug Key & Missing Minification
- **Evidence:** `android/app/build.gradle.kts` (lines 33–39) sets `signingConfig = signingConfigs.getByName("debug")` inside `buildTypes.release` and does not configure `isMinifyEnabled = true` or `isShrinkResources = true`.
- **Impact:** Any release APK/AAB built with the current configuration is signed with the publicly known Android debug key, preventing Google Play upload and weakening binary integrity guarantees. Leaving R8/ProGuard disabled ships unshrunk bytecode and symbols.
- **Remediation Suggestion:**
  - Configure a release `signingConfig` backed by a private release keystore referenced via local/CI environment variables or a git-ignored `key.properties` file (never commit keystores or passwords).
  - Enable `isMinifyEnabled = true` and `isShrinkResources = true` for `release` builds and test thoroughly with appropriate ProGuard rules for plugins.

#### `SEC-02` (High) — Missing `INTERNET` Permission in Main Android Manifest
- **Evidence:** `android/app/src/main/AndroidManifest.xml` does not contain `<uses-permission android:name="android.permission.INTERNET"/>`. It exists only in `android/app/src/debug/AndroidManifest.xml` (line 6) and `android/app/src/profile/AndroidManifest.xml` (line 6).
- **Impact:** Release builds on Android will fail all HTTP/HTTPS requests to `api.alquran.cloud` and audio playback URLs unless a plugin's merged manifest happens to add `INTERNET` (`needs verification` via a release manifest merge check).
- **Remediation Suggestion:** Explicitly declare `<uses-permission android:name="android.permission.INTERNET"/>` in `android/app/src/main/AndroidManifest.xml`.

#### `SEC-06` (Medium) — Missing macOS Outbound Network Client Entitlement
- **Evidence:** `macos/Runner/Release.entitlements` enables `com.apple.security.app-sandbox` (`true`) with no other entitlements; `macos/Runner/DebugProfile.entitlements` enables `app-sandbox`, `allow-jit`, and `network.server`, but omits `com.apple.security.network.client`.
- **Impact:** Under macOS App Sandbox, outbound API and audio streaming connections are blocked (`needs verification` by building/running on macOS).
- **Remediation Suggestion:** If macOS is a supported target, add `<key>com.apple.security.network.client</key><true/>` to both `Release.entitlements` and `DebugProfile.entitlements`. If desktop targets are not supported, document supported platforms or remove unused platform folders.

#### `SEC-07` (Medium) — Placeholder Application / Bundle Identifiers
- **Evidence:** `com.example.quran_app` / `com.example.quranApp` appears in `android/app/build.gradle.kts` (lines 9, 24), `MainActivity.kt` (line 1), `ios/Runner.xcodeproj/project.pbxproj` (lines 371, 550, 572), `macos/Runner/Configs/AppInfo.xcconfig` (line 11), and `linux/CMakeLists.txt` (line 10).
- **Impact:** App stores reject `com.example.*` identifiers; on-device installs can collide with other demo apps using the same default package name.
- **Remediation Suggestion:** Replace all `com.example.*` namespaces and bundle identifiers with a domain-owned reverse-DNS identifier before distribution.

#### `SEC-08` (Medium) — Android SDK Target Configuration
- **Evidence:** `android/app/build.gradle.kts` (lines 27–28) hardcodes `minSdk = 30` and `targetSdk = 33`.
- **Impact:** `targetSdk = 33` does not opt into Android 14/15+ runtime security hardenings and may be rejected by Google Play (`needs verification` against current Play target API policy). `minSdk = 30` drops Android 10 and earlier devices without a visible technical requirement.
- **Remediation Suggestion:** Delegate to `flutter.targetSdkVersion` (or pin to current Google Play target SDK, e.g., 35+) and review whether `flutter.minSdkVersion` (or API 23/24) is more appropriate for `minSdk`.

#### Platform Flags Confirmed Safe (`SEC-16` / Baseline)
- **Android cleartext traffic:** `android:usesCleartextTraffic` is not set; with `minSdk = 30` (API 28+), cleartext HTTP is disabled by default.
- **Android exported components:** Only `.MainActivity` is `android:exported="true"`, which is required for the launcher `MAIN`/`LAUNCHER` intent filter. No exported services, receivers, or content providers exist.
- **iOS ATS:** `ios/Runner/Info.plist` contains no `NSAppTransportSecurity` or `NSAllowsArbitraryLoads` overrides; HTTPS is enforced by default.

---

### 3.2 Network Endpoints, Transport, & Logging

#### Inventory of Network Endpoints Observed in Code
| Endpoint / Source | Protocol | Location | Auth / Secrets | Notes |
| :--- | :--- | :--- | :--- | :--- |
| `https://api.alquran.cloud/v1/quran/ar.alafasy` | HTTPS (`GET`) | `lib/core/services/API/constants/api_endpoints.dart` (line 2), invoked via `lib/features/home/repo/home_repo.dart` (line 16) | None (public API) | Full Quran edition payload (~114 surahs, ~6,236 ayahs). `HomeRepo` passes the full URL to `_homeApi.get(ApiEndpoints.baseUrl)` despite `DioConsumer` already setting `dio.options.baseUrl = ApiEndpoints.baseUrl`. |
| Dynamic `ayah.audio` URLs | Dynamic (`UrlSource`) | `lib/features/surah/repo/surah_repo.dart` (line 7), triggered in `lib/features/surah/presentation/widget/surah_widget.dart` (line 40) | None | Derived directly from JSON/Hive `ayah["audio"]`. Scheme/host not validated before playback. |

#### `SEC-04` (Medium) — Unconditional Full-Body HTTP Logging in Production
- **Evidence:** `lib/core/services/API/consumers/dio_consumer.dart` (line 11):
  ```dart
  dio.interceptors.add(LogInterceptor(responseBody: true, requestBody: true));
  ```
  Additionally, `lib/features/home/repo/home_repo.dart` (line 23) calls `log('QuranData: $quranData')` and `lib/features/home/presentation/screens/home_screen.dart` (line 45) calls `log('Error: ${snapshot.error}')`.
- **Impact:** In release builds, `LogInterceptor` dumps the entire multi-megabyte Quran JSON payload into device logs (`logcat` / unified log), degrading performance and memory. If authenticated requests or user-specific endpoints are added later, headers/tokens/PII would be exposed in device logs.
- **Remediation Suggestion:** Guard `LogInterceptor` behind `if (kDebugMode)` (from `package:flutter/foundation.dart`), set `responseBody: false` for large payloads, and ensure sensitive headers are never logged.

#### `SEC-05` (Medium) — Unvalidated Remote Audio URLs Passed to `audioplayers`
- **Evidence:** `lib/features/surah/presentation/widget/surah_widget.dart` (line 40) passes `ayah.audio` directly to `SurahRepo().playAudio(ayah.audio)` -> `audioPlayer.play(UrlSource(audioUrl))` (`lib/features/surah/repo/surah_repo.dart`, lines 6–8).
- **Impact:** Any tampered upstream response, CDN misconfiguration, or altered local Hive cache could cause the media engine to fetch arbitrary schemes (`http://`, `file://`, `content://`) or untrusted third-party domains. If upstream audio URLs ever use `http://`, playback will also fail silently under Android API 28+ / iOS ATS (`needs verification` against live API output).
- **Remediation Suggestion:** Validate `Uri.tryParse(audioUrl)` before calling `UrlSource`: require `uri.scheme == 'https'`, non-empty host, and ideally verify the host against an explicit allowlist (e.g., `cdn.islamic.network` — `needs verification` of the exact audio CDN domain returned by `api.alquran.cloud`).

#### `SEC-11` (Low) — Missing HTTP Timeouts on `Dio`
- **Evidence:** `lib/core/services/API/consumers/dio_consumer.dart` (lines 9–12) sets only `baseUrl` and `LogInterceptor`, leaving `connectTimeout`, `receiveTimeout`, and `sendTimeout` unset.
- **Impact:** Stalled connections or unresponsive upstream servers can leave requests hanging indefinitely, holding sockets and showing a permanent loading spinner.
- **Remediation Suggestion:** Configure explicit `BaseOptions` timeouts (e.g., `connectTimeout: Duration(seconds: 15)`, `receiveTimeout: Duration(seconds: 30)`, `sendTimeout: Duration(seconds: 15)`).

---

### 3.3 Error Handling & Input Validation

#### `SEC-03` (High) — Null-Dereference & Schema-Mismatch Crashes in `DioErrorCases` / `ErrorModel`
- **Evidence:**
  - `lib/core/services/API/Errors/dio_error_cases.dart` (lines 9–22): `connectionTimeout`, `sendTimeout`, `receiveTimeout`, `badCertificate`, `cancel`, `connectionError`, and `unknown` all fall through to:
    ```dart
    throw ServerErrors(errorModel: ErrorModel.fromJson(e.response!.data));
    ```
  - For all transport-level errors (offline device, DNS failure, timeout, TLS handshake failure), `e.response` is `null`, causing an immediate unhandled `Null check operator used on a null value` error.
  - Even for `DioExceptionType.badResponse` (lines 24–43), `ErrorModel.fromJson` (`lib/core/services/API/Errors/error_model.dart`, lines 7–12) assumes `e.response!.data` is a `Map<String, dynamic>` containing `String` key `"ErrorMessage"` and `int` key `"status"`. HTML gateway error pages (502/503), plain text bodies, or `api.alquran.cloud`'s own JSON structure (which uses `code`/`status`/`data`) cause a `TypeError` crash.
- **Impact:** Any network outage, timeout, or non-200 HTTP response crashes the error handler itself instead of producing a graceful domain error.
- **Remediation Suggestion:**
  - Handle each `DioExceptionType` explicitly without force-unwrapping `e.response`.
  - Defensively check `e.response?.data is Map` and parse fields with null-safe fallbacks (e.g., `json['status']`, `json['data']`, `e.response?.statusCode ?? -1`, and `e.message ?? 'Network request failed'`).

#### `SEC-09` (Medium) — Unchecked Deserialization, Unsafe Casts, Unawaited Refresh, and Raw Error Exposure
- **Evidence:**
  - `lib/features/home/data/sec_api.dart` (lines 18–160): Every `fromJson(json)` accepts untyped `dynamic` and directly indexes fields without type/null validation; line 106 force-unwraps `revelationTypeValues.map[json["revelationType"]]!`. An unexpected enum value or missing field crashes parsing.
  - `lib/core/router/app_router.dart` (line 34): `Surah surah = settings.arguments as Surah;` crashes if `arguments` is `null` or the wrong type.
  - `lib/features/home/presentation/screens/home_screen.dart` (lines 64–65): `snapshot.data!.data.surahs[index].name.substring(6)` throws `RangeError` if a surah name has fewer than 6 UTF-16 code units.
  - `lib/features/home/presentation/cubit/home_cubit.dart` (line 23): `_homeRepo.getData(); // update Data` is unawaited with no error handler; when offline with cached data, the background refresh throws an unhandled async exception. Line 22 (`QuranData.fromJson(snapshot)`) is also outside `try/catch`, so corrupted cache data permanently breaks startup instead of falling back to network fetch.
  - `lib/features/home/presentation/screens/home_screen.dart` (line 46) and `home_cubit.dart` (line 30): Raw `e.toString()` / `${snapshot.error}` is displayed directly to users, which can leak internal implementation details, URLs, or exception traces.
  - `lib/core/services/API/consumers/dio_consumer.dart` (lines 24, 44, 64, 84, 104): Force-casts `data as Map<String, dynamic>` when `isFormData` is `true`.
- **Remediation Suggestion:**
  - Validate JSON types and provide safe defaults or explicit `FormatException` handling in all `fromJson` factories; avoid `!` on enum map lookups.
  - Guard route arguments (`if (settings.arguments is! Surah) return _errorRoute();`).
  - Avoid magic-index `.substring(6)`; strip a known Arabic prefix safely (e.g., `RegExp` or `startsWith`) or display `surah.name` intact.
  - Wrap cached deserialization and background refresh in `try/catch` (or use `unawaited(_refreshSafely())`), and map exceptions to user-friendly error messages in the UI.

---

### 3.4 Data Storage & Privacy

#### `SEC-10` (Medium) — Concurrent Box-Closing Race Condition in `HiveService`
- **Evidence:** `lib/core/services/DataBase/hive/hive_service.dart` (lines 38–97) opens `hive_box` and then immediately calls `await box.close()` at the end of every method (`put`, `putIfAbsent`, `get`, `getAll`, `delete`, `containsKey`, `getLength`, `clear`) — contradicting its own comments on lines 26 and 99–101. Meanwhile, `OnBoardingScreen.initState()` (line 18) triggers `getSwarData()` (which opens/reads/closes and may fire off an unawaited `put`), and navigating to `HomeScreen` immediately triggers another `getSwarData()` on every `build()` (`home_screen.dart`, line 40).
- **Impact:** Overlapping async operations can close `hive_box` while another call is reading or writing, causing `HiveError: Box has already been closed` or inconsistent cache state (`needs verification` via concurrency test).
- **Remediation Suggestion:** Open `hive_box` once during `HiveService().init()` (or keep it open via `openBox` caching) and remove per-operation `await box.close()` calls. Also avoid storing deeply nested `Map<dynamic, dynamic>` without normalizing keys on read (`Map<String, dynamic>.from(...)`) or using typed Hive adapters / JSON strings.

#### `SEC-12` (Low) — Android Backup Default & Unencrypted Local Cache
- **Evidence:** `android/app/src/main/AndroidManifest.xml` (lines 2–5) omits `android:allowBackup="false"`, and `HiveService` opens Hive boxes without `encryptionCipher`.
- **Impact:** Currently **Low** because `hive_box` only caches public Quran data. If bookmarks, notes, user accounts, or tokens are added later, ADB/cloud backup or rooted-device inspection could expose them.
- **Remediation Suggestion:** Explicitly set `android:allowBackup="false"` (or configure `android:dataExtractionRules` / `android:fullBackupContent`) in `AndroidManifest.xml`. If sensitive user data is ever introduced, store secrets via `flutter_secure_storage` and encrypt sensitive Hive boxes with `HiveAesCipher`.

---

### 3.5 Dependencies & Supply Chain (`pubspec.yaml` & `pubspec.lock`)

#### Pinned Direct Dependencies (from `pubspec.yaml` and `pubspec.lock`)

| Package | Constraint (`pubspec.yaml`) | Locked (`pubspec.lock`) | Latest Observed (`flutter pub outdated`) | Usage & Risk Notes |
| :--- | :--- | :--- | :--- | :--- |
| `flutter_screenutil` | `^5.9.3` | `5.9.3` | `5.9.3` | Used across UI screens/widgets. |
| `dio` | `^5.8.0+1` | `5.8.0+1` | `5.11.1` | Used in `DioConsumer`. Behind latest patch/minor (`SEC-13`). |
| `flutter_bloc` | `^9.1.0` | `9.1.0` | `9.1.3` | Used for `HomeCubit` / `BlocProvider` (transitive `bloc` `9.0.0` vs `9.2.3`). |
| `audioplayers` | `^6.4.0` | `6.4.0` | `6.8.1` | Used in `SurahRepo` / `SurahDetailScreen`. Behind latest (`SEC-13`). |
| `hive_flutter` | `^1.1.0` | `1.1.0` | `1.1.0` | Used in `HiveService` (transitive `hive` `2.2.3`). Unmaintained upstream (`SEC-13`). |
| `cupertino_icons` | `^1.0.8` | `1.0.8` | `2.0.0` | Default icon font dependency. |
| `modal_progress_hud_nsn` | `^0.5.1` | `0.5.1` | `0.5.1` | **Unused** anywhere in `lib/` or `test/` (`SEC-14`). |
| `flutter_lints` *(dev)* | `^5.0.0` | `5.0.0` | `6.0.0` | Static lint ruleset. |

#### Notable Build / Transitive Versions
- **Dart SDK constraint:** `^3.7.2` (`pubspec.yaml:22`); `pubspec.lock` constrains `dart: ">=3.7.2 <4.0.0"`, `flutter: ">=3.27.0"`.
- **Android toolchain:** AGP `8.7.0`, Kotlin Android plugin `1.8.22` (`android/settings.gradle.kts:21–22`), Gradle `8.10.2` (`android/gradle/wrapper/gradle-wrapper.properties:5`).
- **Transitive packages behind latest:** `http` (`1.3.0` -> `1.7.0`), `crypto` (`3.0.6` -> `3.0.8`), `path_provider` (`2.1.5` -> `2.1.6`), `uuid` (`4.5.1` -> `4.7.0`), `synchronized` (`3.3.1` -> `3.6.1+3`), and 24 others reported by `flutter pub outdated`.
- **CVE Verification Status:** Exact CVE/advisory matching against OSV/GitHub Advisory Database was not executed in this offline static audit and **`needs verification`** (e.g., by enabling GitHub Dependabot alerts and running `osv-scanner` against `pubspec.lock`).

#### Remediation Suggestions (`SEC-13`, `SEC-14`)
- Remove unused `modal_progress_hud_nsn` from `pubspec.yaml`.
- Run `flutter pub upgrade` and review changelogs for `dio`, `audioplayers`, `flutter_bloc`, and transitive packages.
- Plan a migration away from unmaintained `hive` `2.2.3` / `hive_flutter` `1.1.0` (e.g., to `hive_ce`, `drift`, or `sqflite`, or bundle the static Quran text as an offline JSON asset).
- Upgrade Kotlin Gradle plugin from `1.8.22` to a current Kotlin 2.x release compatible with AGP `8.7.0` and Flutter.
- Enable GitHub Dependabot security alerts and CI dependency auditing.

---

### 3.6 Web & Build Hygiene (`SEC-15`, `SEC-19`)
- **`SEC-15` (Low):** `web/index.html` lacks a Content-Security-Policy (CSP) meta tag and retains default placeholder metadata (`description="A new Flutter project."`, `<title>quran_app</title>`). If deployed to the web, configure strict HTTP response headers (`Content-Security-Policy`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`) on the hosting server (`needs verification`).
- **`SEC-19` (Info):** Remove legacy `android.enableJetifier=true` from `android/gradle.properties` (line 3) unless a legacy Android Support Library dependency requires it, and delete unused `assets/images/image_4.jpg` (51 KB) so it is not shipped in release bundles.

---

## 4. Checks Executed in This Environment

All checks were run against commit `6fd96b2` using the preinstalled toolchain (`Flutter 3.50.0`, `Dart 3.14.0`). No application code or lockfile changes were retained (`flutter analyze` transiently updated `pubspec.lock` and `analysis_options.yaml` during package resolution; both files were restored via `git checkout -- pubspec.lock analysis_options.yaml`).

| Command | Exit Code | Exact Result Summary |
| :--- | :---: | :--- |
| `rg -i "(api[_-]?key\|secret\|token\|password\|passwd\|private[_-]?key\|bearer\|authorization\|http://\|allowBackup\|usesCleartextTraffic\|NSAllowsArbitraryLoads\|NSAppTransportSecurity\|badCertificateCallback\|networkSecurityConfig)" . --hidden --glob '!.git' --glob '!pubspec.lock' --glob '!.dart_tool'` | `0` | Matched only standard XML namespace/DTD `http://` URIs (`schemas.android.com`, `apple.com/DTDs`, `schemas.microsoft.com`). **0 secrets, 0 cleartext API URLs, 0 TLS bypasses found.** |
| `flutter analyze` | `1` | **17 info issues** (0 errors, 0 warnings): 2× `constant_identifier_names` (`sec_api.dart:200`), 2× `deprecated_member_use` (`withOpacity` in `doa_widget.dart:49`, `surah_card.dart:54`), and 13× Flutter 3.47+ `package:flutter/material.dart` deprecation infos (SDK-version-specific). |
| `flutter test` | `1` | **0 passed, 1 failed:** `test/widget_test.dart` (`Counter increments smoke test`) threw `HiveError: You need to initialize Hive or provide a path to store the box.` in `OnBoardingScreen.initState` -> `HomeCubit.getSwarData`, followed by `TestFailure: Found 0 widgets with text "0"`. |
| `dart format --output=none --set-exit-if-changed lib test` | `1` | 1 of 28 files unformatted: `lib/core/services/API/Errors/dio_error_cases.dart`. |
| `flutter pub outdated --no-color` | `0` | 29 locked upgradable dependencies in `pubspec.lock` and 3 major-version constrained dependencies (`cupertino_icons`, `flutter_lints`, `lints`). |

> **Checks NOT run:** Android Gradle release build (`flutter build apk --release`), iOS/macOS Xcode builds, dynamic network/MITM testing, live API response verification against `api.alquran.cloud`, and online CVE database scanning (e.g., `osv-scanner`). All findings depending on those remain clearly marked **`needs verification`**.
