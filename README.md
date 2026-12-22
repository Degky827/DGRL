<p align="center">
  <img src="assets/images/dgrl_logo.png" alt="DGRL Logo" width="88" />
</p>

<h1 align="center">Digital Grade-Report Locker (DGRL)</h1>

<p align="center">
  A secure, multi-platform academic result management and transcript portal built with <strong>Flutter</strong>, <strong>Riverpod</strong>, <strong>GoRouter</strong>, and <strong>Firebase</strong>.
</p>

---

## Overview

**DGRL** streamlines academic record management for universities and colleges. Students can securely view semester results, monitor credit-weighted GPA/CGPA analytics, request course registrations and clearances, and export official PDF transcripts. Administrators manage student provisioning, courses, grades, bulk Excel imports, and student services through a role-protected dashboard.

---

## Tech Stack

| Layer | Technology |
|---|---|
| **Frontend** | Flutter (Material Design 3) — Android, iOS, Web, Windows, macOS, Linux |
| **State Management** | Riverpod (`flutter_riverpod`) |
| **Navigation & Guards** | GoRouter (`go_router`) with reactive auth & role redirects |
| **Authentication** | Firebase Authentication (email/password, custom claims, server-verified student linkage) |
| **Database** | Cloud Firestore with strict role/ownership security rules & real-time listeners |
| **Backend Functions** | Firebase Cloud Functions v2 (`cloud_functions` + Node 22) |
| **File Storage** | Firebase Storage (5 MB profile image rules) |
| **Charts & Reporting** | `fl_chart`, `pdf`, `printing`, `excel` |
| **Local Persistence** | `shared_preferences` |

---

## Key Features

### Student Portal
- **Dashboard & Analytics** — Real-time overview of enrolled courses, semester GPA, cumulative CGPA, and performance charts.
- **Semester Results & Breakdown** — Detailed assessment breakdown (mid-term, assignment, final exam, letter grade, quality points).
- **PDF Transcript Export** — Generate, print, download, and share single-semester or full-history academic transcripts.
- **Academic Services** — Course registration requests, clearance requests, academic calendar, attendance tracking, and in-app messaging.
- **Profile & Security** — Profile editing, photo uploads (`image_picker`), password updates, and dark/light theme persistence.

### Admin Panel
- **Secure Student Provisioning** — Server-side `createStudent` Cloud Function creating Firebase Auth accounts and `students/{id}` records atomically.
- **Course & Grade Management** — Full CRUD with deterministic IDs, credit-hour validation, and additive score bounds (`<= 100`).
- **Bulk Excel Import** — `.xlsx` import staging, row-level validation, and duplicate detection for students, courses, and grades.
- **Student Services & Reports** — Review course registration and clearance requests, publish announcements/events, record attendance, and view grade distribution reports.

---

## Project Architecture

The codebase follows a **feature-first** structure under `lib/`:

```text
lib/
├── main.dart                          # Bootstrap & ProviderScope
├── firebase_options.dart              # Firebase platform configuration
├── app/
│   ├── app.dart                       # DGRLApp (MaterialApp.router + theme)
│   └── router/
│       └── app_router.dart            # GoRouter with reactive auth/role guards
├── core/
│   ├── config/                        # Compile-time env config & Firebase/Emulator init
│   ├── theme/                         # AppColors, AppTheme, ThemeNotifier
│   └── utils/                         # Validation, logging, platform emulator helpers
└── features/
    ├── auth/                          # AuthRepository, authSessionProvider, Login/Splash/ForgotPassword
    ├── student/                       # Domain models, Firestore/Functions repositories, StudentPortalNotifier, Dashboard/GPA/Profile
    ├── admin/                         # Excel import, local emulator seeding, AdminPanel & StudentServices
    ├── notifications/                 # NotificationService & NotificationScreen
    └── pdf/                           # Transcript generator, web/native report export, PdfExportScreen
```

---

## Getting Started

### Prerequisites
- **Flutter SDK** `>= 3.41.0` (Dart `^3.11.0`)
- **Node.js** `22` (for Cloud Functions & release checks)
- **Firebase CLI** & **Java JDK 11+** (for local Firebase Emulators)

### 1. Install Dependencies

```sh
flutter pub get --enforce-lockfile
npm ci --prefix functions
```

### 2. Run the App

**Connected to live Firebase (`grade-2f7fc`):**

```sh
flutter run
```

**Connected to local Firebase Emulators:**

```sh
# Start Auth, Firestore, Functions, and Storage emulators
firebase emulators:start --only auth,firestore,functions,storage

# Run Flutter against local emulators
flutter run --dart-define=USE_FIREBASE_EMULATOR=true
```

> On Android emulators, pass `--dart-define=EMULATOR_HOST=10.0.2.2`.
> Optional compile-time defines: `--dart-define=ADMIN_EMAIL=...` and `--dart-define=SUPPORT_EMAIL=...`.

---

## Verification & Release Checks

Run static analysis, Flutter tests, Cloud Functions validation tests, and emulator rule checks:

```sh
dart analyze lib test
flutter test --no-pub
node --test functions/validation.test.cjs
firebase emulators:exec --project demo-dgrl --only auth,firestore "node functions/check.cjs"
```

For web release builds and static bundle verification:

```sh
flutter build web --release --no-pub --output=build/release-web
node tool/check-release.cjs
```

See [ROLLOUT.md](ROLLOUT.md) for production deployment, custom claim setup, and security checklist details.

---

## License

MIT
