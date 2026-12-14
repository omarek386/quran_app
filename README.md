<p align="center">
  <img src="https://capsule-render.vercel.app/api?type=waving&color=0:21384A,50:396685,100:79ADAD&height=200&section=header&text=Quran%20App&fontSize=52&fontColor=FFFFFF&fontAlignY=38&desc=Flutter%20Quran%20Reader%20%26%20Audio%20Recitation%20Client&descAlignY=60&descSize=18&animation=fadeIn" alt="Quran App Header" width="100%" />
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-SDK-396685?style=for-the-badge&logo=flutter&logoColor=FFFFFF&labelColor=21384A" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-%5E3.7.2-79ADAD?style=for-the-badge&logo=dart&logoColor=FFFFFF&labelColor=21384A" alt="Dart ^3.7.2" />
  <img src="https://img.shields.io/badge/State-flutter__bloc%209.1.0-396685?style=for-the-badge&labelColor=21384A" alt="flutter_bloc" />
  <img src="https://img.shields.io/badge/Cache-hive__flutter%201.1.0-79ADAD?style=for-the-badge&labelColor=21384A" alt="hive_flutter" />
  <img src="https://img.shields.io/badge/HTTP-dio%205.8.0%2B1-396685?style=for-the-badge&labelColor=21384A" alt="dio" />
  <img src="https://img.shields.io/badge/Audio-audioplayers%206.4.0-79ADAD?style=for-the-badge&labelColor=21384A" alt="audioplayers" />
</p>

<p align="center">
  <a href="docs/security-audit.md">
    <img src="https://img.shields.io/badge/Docs-Security%20Audit-79ADAD?style=flat-square&logo=shield&logoColor=FFFFFF&labelColor=21384A" alt="Security Audit" />
  </a>
  <a href="docs/code-review.md">
    <img src="https://img.shields.io/badge/Docs-Code%20Review-396685?style=flat-square&logo=readthedocs&logoColor=FFFFFF&labelColor=21384A" alt="Code Review" />
  </a>
</p>

---

## Overview

`quran_app` (**My Quran**) is a Flutter application for browsing surahs of the Holy Quran, reading Arabic ayat right-to-left, and streaming per-ayah audio recitations from the public [Al-Quran Cloud API](https://api.alquran.cloud/v1/quran/ar.alafasy) (`ar.alafasy` edition), with local caching via Hive.

---

## Implemented Features

- **Onboarding Screen (`OnBoardingScreen`):** Welcome screen that triggers initial Quran data loading and navigates to the home screen.
- **Surah Directory (`HomeScreen`):** Displays the list of surahs fetched from `https://api.alquran.cloud/v1/quran/ar.alafasy` (English name, Arabic name, revelation type, and numbered star badge) backed by local Hive caching (`hive_box` / `quran_data`).
- **Surah Detail & Audio Playback (`SurahDetailScreen`):** Displays each surah's English title, translation, and right-to-left Arabic ayat (`TextDirection.rtl`) with a play button per ayah powered by `audioplayers`.
- **Responsive Scaling:** Uses `flutter_screenutil` (`designSize: Size(360, 690)`).

> **Current Project Status:** This repository is an early prototype. Some UI elements (such as the time/prayer banner in `TitleBoxWidget` and the `Doa` category toggle in `SelectButton`) are static placeholders, and several known bugs and release-readiness items are documented in the audit reports linked below.

---

## Architecture & Project Structure

```text
lib/
├── main.dart                         # App entry point, Hive initialization, ScreenUtilInit, MaterialApp
├── core/
│   ├── router/                       # AppRouter & route constants (onboarding, home, surahDetail)
│   ├── services/
│   │   ├── API/                      # ApiConsumer, DioConsumer, ApiEndpoints, DataKeys, Errors/
│   │   └── DataBase/hive/            # HiveService singleton wrapper around hive_flutter
│   └── themes/                       # AppColor palette definitions
└── features/
    ├── onboarding/                   # OnBoardingScreen
    ├── home/                         # Data models (sec_api.dart), HomeRepo, HomeCubit, HomeScreen & cards
    └── surah/                        # SurahRepo (AudioPlayer wrapper), SurahDetailScreen, SurahWidget
```

---

## Tech Stack (Pinned in `pubspec.yaml`)

| Layer | Package | Version Constraint |
| :--- | :--- | :--- |
| Framework | `flutter` / Dart SDK | Dart `^3.7.2` |
| State Management | `flutter_bloc` | `^9.1.0` |
| Networking | `dio` | `^5.8.0+1` |
| Local Caching | `hive_flutter` | `^1.1.0` |
| Audio Playback | `audioplayers` | `^6.4.0` |
| Responsive UI | `flutter_screenutil` | `^5.9.3` |
| Icons / Lints | `cupertino_icons`, `flutter_lints` | `^1.0.8`, `^5.0.0` |

---

## Getting Started

### Prerequisites
- Flutter SDK (compatible with Dart `^3.7.2`)

### Run Locally

```bash
git clone https://github.com/omarek386/quran_app.git
cd quran_app
flutter pub get
flutter run
```

### Static Checks

```bash
flutter analyze
flutter test
dart format --output=none --set-exit-if-changed lib test
```

---

## Engineering & Security Documentation

| Document | Description |
| :--- | :--- |
| [**Security Audit (`docs/security-audit.md`)**](docs/security-audit.md) | Attack surface, platform permissions/config, network endpoints, local storage, pinned dependency risks, error handling, severity-rated findings table, and remediation suggestions. |
| [**Code Review (`docs/code-review.md`)**](docs/code-review.md) | Architecture, BLoC state management review, functional bugs, performance bottlenecks, accessibility gaps, test coverage status, and prioritized improvement roadmap. |

---

## Author

**Omar Khalifa**

<p align="left">
  <a href="https://github.com/omarek386">
    <img src="https://img.shields.io/badge/GitHub-omarek386-396685?style=for-the-badge&logo=github&logoColor=FFFFFF&labelColor=21384A" alt="GitHub" />
  </a>
  <a href="https://omarkhalifa.me">
    <img src="https://img.shields.io/badge/Website-omarkhalifa.me-79ADAD?style=for-the-badge&logo=googlechrome&logoColor=FFFFFF&labelColor=21384A" alt="Website" />
  </a>
  <a href="https://linkedin.omarkhalifa.me">
    <img src="https://img.shields.io/badge/LinkedIn-Omar%20Khalifa-396685?style=for-the-badge&logo=linkedin&logoColor=FFFFFF&labelColor=21384A" alt="LinkedIn" />
  </a>
  <a href="mailto:omar@omarkhalifa.me">
    <img src="https://img.shields.io/badge/Email-omar%40omarkhalifa.me-79ADAD?style=for-the-badge&logo=gmail&logoColor=FFFFFF&labelColor=21384A" alt="Email" />
  </a>
</p>

<p align="center">
  <img src="https://capsule-render.vercel.app/api?type=waving&color=0:21384A,50:396685,100:79ADAD&height=110&section=footer" alt="Footer" width="100%" />
</p>
