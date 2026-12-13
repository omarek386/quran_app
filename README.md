<div align="center">

<img width="100%" src="https://capsule-render.vercel.app/api?type=waving&color=0:21384A,50:396685,100:79ADAD&height=210&section=header&text=Quran%20App&fontSize=54&fontColor=FFFFFF&fontAlignY=38&desc=Flutter%20Quran%20Reader%20%26%20Ayah%20Audio%20Recitation%20Client&descAlignY=60&descSize=17&descColor=E6F1F1" alt="Quran App Header Banner" />

<p>
  <img src="https://img.shields.io/badge/Flutter-%3E%3D3.27.0-396685?style=for-the-badge&logo=flutter&logoColor=FFFFFF&labelColor=21384A" alt="Flutter >=3.27.0" />
  <img src="https://img.shields.io/badge/Dart-%5E3.7.2-396685?style=for-the-badge&logo=dart&logoColor=FFFFFF&labelColor=21384A" alt="Dart ^3.7.2" />
  <img src="https://img.shields.io/badge/BLoC-flutter__bloc%209.1-79ADAD?style=for-the-badge&logo=flutter&logoColor=79ADAD&labelColor=21384A" alt="flutter_bloc 9.1" />
  <img src="https://img.shields.io/badge/Cache-Hive-79ADAD?style=for-the-badge&logoColor=21384A&labelColor=21384A" alt="Hive Local Cache" />
  <img src="https://img.shields.io/badge/Audio-audioplayers%206.4-396685?style=for-the-badge&logoColor=FFFFFF&labelColor=21384A" alt="audioplayers 6.4" />
  <img src="https://img.shields.io/badge/API-Al%20Quran%20Cloud-79ADAD?style=for-the-badge&logoColor=21384A&labelColor=21384A" alt="Al Quran Cloud API" />
</p>

<p>
  <a href="#overview">Overview</a> •
  <a href="#features">Features</a> •
  <a href="#tech-stack">Tech Stack</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#getting-started">Getting Started</a> •
  <a href="#project-structure">Project Structure</a> •
  <a href="docs/CODE_REVIEW.md">Code Review</a>
</p>

</div>

---

## Overview

**`quran_app`** (*My Quran*) is a cross-platform Flutter application for browsing the 114 surahs of the Holy Quran, reading Arabic verses (ayahs) right-to-left, and streaming verse-by-verse audio recitations by **Sheikh Mishary Rashid Alafasy** (`ar.alafasy`).

Quran text and audio URLs are retrieved from the public [Al Quran Cloud API](https://api.alquran.cloud/v1/quran/ar.alafasy) via **Dio** and cached locally on-device with **Hive** for faster subsequent loads. The project uses a feature-first directory layout (`core/`, `features/onboarding/`, `features/home/`, `features/surah/`) and includes Flutter target scaffolds for Android, iOS, Web, macOS, Linux, and Windows.

---

## Features

Implemented in the current codebase:

- **Onboarding & Startup Prefetch** (`OnBoardingScreen`) — Displays an introductory screen and triggers `HomeCubit.getSwarData()` in `initState()` before navigating to the Home screen.
- **Complete Surah Directory** (`HomeScreen` & `SurahCard`) — Lists all surahs from the `ar.alafasy` dataset with an 8-pointed `StarPainter` numbered badge, English name, Arabic name, revelation type (`MECCAN` / `MEDINAN`), and ayah count.
- **Arabic RTL Surah Reader** (`SurahDetailScreen` & `SurahWidget`) — Opens any selected surah showing its English name, English translation, verse number badges (`numberInSurah`), and right-to-left (`TextDirection.rtl`) Arabic ayah text.
- **Per-Ayah Audio Streaming** (`SurahRepo` & `audioplayers`) — Plays ayah audio recitations via `UrlSource` on tap and stops playback when completed or when leaving the Surah detail screen.
- **Local Caching with Hive** (`HiveService` & `HomeRepo`) — Persists fetched Quran data in a local Hive box (`hive_box`, key `quran_data`) and serves cached data on subsequent loads while refreshing in the background.
- **Responsive UI Scaling** (`flutter_screenutil`) — Adapts dimensions and font sizes from a `360 × 690` design baseline with `minTextAdapt` and `splitScreenMode` enabled.

> **Note on work-in-progress UI elements:** The clock, Hijri date, and prayer-time button in `TitleBoxWidget` display static placeholder text, and the `Surat` / `Doa` category buttons in `SelectButton` currently toggle local button styling only.

---

## Tech Stack

| Layer | Package / Tool | Version (`pubspec.yaml` / `pubspec.lock`) | Role in This Repository |
| :--- | :--- | :--- | :--- |
| **Framework** | Flutter SDK | `>=3.27.0` | Cross-platform UI framework |
| **Language** | Dart SDK | `^3.7.2` | Application language |
| **State Management** | `flutter_bloc` (`bloc`) | `^9.1.0` (`9.1.0`) | `HomeCubit` & `BlocProvider` wiring |
| **Networking** | `dio` | `^5.8.0+1` (`5.8.0+1`) | HTTP client behind `ApiConsumer` / `DioConsumer` |
| **Local Storage** | `hive_flutter` (`hive`) | `^1.1.0` (`2.2.3`) | On-device key-value cache (`HiveService`) |
| **Audio Playback** | `audioplayers` | `^6.4.0` (`6.4.0`) | Streaming ayah MP3 recitations (`UrlSource`) |
| **Responsive Layout** | `flutter_screenutil` | `^5.9.3` (`5.9.3`) | Responsive `.w`, `.h`, `.r`, `.sp` sizing |
| **Icons** | `cupertino_icons` | `^1.0.8` (`1.0.8`) | iOS-style icon font |
| **Linting** | `flutter_lints` | `^5.0.0` (`5.0.0`) | Recommended Dart/Flutter static analysis rules |
| **Data Source** | Al Quran Cloud API | `v1` (`ar.alafasy`) | `https://api.alquran.cloud/v1/quran/ar.alafasy` |

> *Note:* `modal_progress_hud_nsn` (`^0.5.1`) is currently declared in `pubspec.yaml` but is not yet imported in `lib/`.

---

## Architecture

The app follows a **feature-first layered architecture** separating shared infrastructure (`lib/core`) from feature modules (`lib/features`).

```mermaid
flowchart LR
    classDef navy fill:#21384A,stroke:#79ADAD,stroke-width:1.5px,color:#FFFFFF
    classDef blue fill:#396685,stroke:#79ADAD,stroke-width:1.5px,color:#FFFFFF
    classDef teal fill:#79ADAD,stroke:#21384A,stroke-width:1.5px,color:#0D1B24

    Main["main.dart<br/>HiveService.init + ScreenUtilInit"]:::navy
    Router["AppRouter<br/>Routes: onboarding / home / surahDetail"]:::navy

    Onboard["OnBoardingScreen"]:::blue
    Home["HomeScreen<br/>TitleBox + SelectButton + SurahCard"]:::blue
    Detail["SurahDetailScreen<br/>SurahWidget (RTL Ayahs)"]:::blue

    Cubit["HomeCubit / HomeState"]:::blue
    HRepo["HomeRepo"]:::blue
    SRepo["SurahRepo (Singleton)"]:::blue

    Dio["DioConsumer → ApiConsumer"]:::teal
    Hive["HiveService (hive_box)"]:::teal
    Audio["AudioPlayer (audioplayers)"]:::teal
    API[("Al Quran Cloud API<br/>/v1/quran/ar.alafasy")]:::navy

    Main --> Router
    Router --> Onboard
    Router --> Home
    Router --> Detail

    Onboard --> Cubit
    Home --> Cubit
    Home -. "Navigator + Surah arg" .-> Detail

    Cubit --> Hive
    Cubit --> HRepo
    HRepo --> Dio
    HRepo --> Hive
    Dio --> API

    Detail --> SRepo
    SRepo --> Audio
```

### Routing & Navigation

Named routes are centralized in `lib/core/router/routes.dart` and resolved by `AppRouter` (`lib/core/router/app_router.dart`):

| Route Constant | Route Name | Screen | Arguments |
| :--- | :--- | :--- | :--- |
| `Routes.onBoarding` *(initial)* | `'onboarding'` | `OnBoardingScreen` | — |
| `Routes.home` | `'home'` | `HomeScreen` | — |
| `Routes.surahDetail` | `'surahDetail'` | `SurahDetailScreen` | `Surah` |

---

## Getting Started

### Prerequisites

- **Flutter SDK** `>=3.27.0`
- **Dart SDK** `^3.7.2`
- Platform tooling for your target device (Android SDK / Xcode / Chrome / desktop toolchain)
  - *Android note:* `android/app/build.gradle.kts` currently sets `minSdk = 30` (Android 11) and `targetSdk = 33`.

### Installation & Running

```bash
# 1. Clone the repository
git clone https://github.com/omarek386/quran_app.git
cd quran_app

# 2. Fetch Flutter packages
flutter pub get

# 3. Run the app on a connected device or emulator
flutter run
```

### Analysis & Tests

```bash
# Run static analysis
flutter analyze

# Run unit tests
flutter test test/dio_error_cases_test.dart
```

> *Note:* The default Flutter template test in `test/widget_test.dart` has not yet been updated for this app's widget tree and Hive initialization — see [`docs/CODE_REVIEW.md`](docs/CODE_REVIEW.md) for details.

---

## Project Structure

```text
quran_app/
├── android/                        # Android project configuration (Kotlin DSL Gradle)
├── ios/                            # iOS Runner configuration
├── web/                            # Web entrypoint & PWA manifest
├── macos/  linux/  windows/        # Desktop platform scaffolds
├── assets/
│   └── images/                     # Decorative illustrations (quran_1.jpg, image_4.png, image_4.jpg)
├── docs/
│   └── CODE_REVIEW.md              # Architecture, audio, caching, a11y & dependency audit
├── lib/
│   ├── main.dart                   # App entrypoint, Hive init, ScreenUtilInit, MaterialApp
│   ├── core/
│   │   ├── router/
│   │   │   ├── app_router.dart     # Named route generator & BlocProvider setup
│   │   │   └── routes.dart         # Route name constants
│   │   ├── services/
│   │   │   ├── API/
│   │   │   │   ├── Errors/         # dio_error_cases.dart, error_model.dart, server_errors.dart
│   │   │   │   ├── constants/      # api_endpoints.dart, data_keys.dart
│   │   │   │   └── consumers/      # api_consumer.dart, dio_consumer.dart
│   │   │   └── DataBase/
│   │   │       └── hive/
│   │   │           └── hive_service.dart
│   │   └── themes/
│   │       └── app_color.dart      # App color palette constants
│   └── features/
│       ├── onboarding/
│       │   └── presentation/screens/on_boarding_screen.dart
│       ├── home/
│       │   ├── data/               # sec_api.dart (QuranData/Surah/Ayah), suwar_model.dart
│       │   ├── repo/               # home_repo.dart
│       │   └── presentation/
│       │       ├── cubit/          # home_cubit.dart, home_state.dart
│       │       ├── screens/        # home_screen.dart
│       │       └── widgets/        # title_box_widget.dart, select_boutton.dart,
│       │                           # surah_card.dart, star_shap.dart, doa_widget.dart
│       └── surah/
│           ├── repo/               # surah_repo.dart (AudioPlayer wrapper)
│           └── presentation/
│               ├── screens/        # surah_detail_screen.dart
│               └── widget/         # surah_widget.dart
├── test/
│   ├── dio_error_cases_test.dart   # Unit tests for Dio error mapping & ErrorModel
│   └── widget_test.dart            # Default Flutter template test (needs update)
├── analysis_options.yaml           # flutter_lints configuration
└── pubspec.yaml                    # Package manifest & asset declarations
```

---

## Code Review & Improvement Roadmap

A detailed technical audit covering architecture, state management, audio playback lifecycle, Hive caching, performance, Arabic/RTL rendering, accessibility, security, testing gaps, and dependency health is available in **[`docs/CODE_REVIEW.md`](docs/CODE_REVIEW.md)**.

---

<div align="center">
  <img width="100%" src="https://capsule-render.vercel.app/api?type=waving&color=0:21384A,50:396685,100:79ADAD&height=100&section=footer" alt="Quran App Footer Banner" />
</div>
