# SteadyLearn

A student learning app built for unstable connections. Lessons, progress and
notes keep working offline and sync by themselves when the network returns.

## The problems it solves

| Student complaint | What the app does |
| --- | --- |
| Lessons stop when the internet drops | Resumable downloads, adaptive streaming, and a player that reopens at the same second |
| Progress gets lost | Every change is saved on the phone first and queued in a durable outbox |
| Purchased material is hard to find | "My learning" opens first, with one tap to continue the last lesson |
| Paid, but the course is not there | Open orders are remembered and checked again with the server |
| Quiz answers disappear | Answers are saved on the phone at once, and the server keeps the time |
| Unclear errors | Each error says what happened, whether work is safe, and what to do next |

## Run it

Requires a current stable Flutter SDK (Dart 3.7 or newer) and an Android device
or emulator.

```bash
flutter pub get
flutter run
```

Use the student demo account listed in the API documentation, or register.

To point the app at another server:

```bash
flutter run --dart-define=API_BASE_URL=https://example.com/api/v1 --dart-define=WS_URL=wss://example.com/ws
```

## Test and build

```bash
flutter analyze
flutter test
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

## Structure

```text
lib/
  app/                 App widget, routing, theme, bottom navigation
  core/
    config/            Build-time settings
    network/           API client, token refresh, error model, connectivity
    storage/           SQLite database, secure token store, download folder
    sync/              Outbox, sync engine, realtime events, sync scheduling
    widgets/           Shared loading, empty, error and sync status views
  features/
    auth/              Sign in, register, restore a session offline
    courses/           Catalogue, wishlist, course details
    learning/          Resume, progress, video/audio/article/PDF lessons
    downloads/         Resumable lesson downloads
    notes/             Offline notes linked to a moment in a lesson
    quizzes/           Timed quizzes with safe answers
    payments/          Checkout and order confirmation
    profile/           Account, sync status, sign out
```

Features are split into `domain`, `data` and `presentation` where they need it.

## How data flows

```text
Screen  <-- watches --  SQLite  <-- pull --  API
Screen  -- change -->   SQLite + outbox (one transaction)  -- push -->  API
```

- The outbox keeps one `mutationId` per change, so repeating a request is safe.
- Changes that were never sent are merged; changes that were sent are kept.
- A note edited on two devices keeps both texts.
- A rejected change is undone, explained in Profile, and the server copy is
  restored.
- The sync cursor is saved in the same transaction as the data it covers.

## Git workflow

`feature/*` branches are merged into `dev` through pull requests, and `dev` is
merged into `main` for a release. Commits follow Conventional Commits.

## Not included yet

Course chat, assignments, reviews, certificates, push notifications, background
audio, Bangla translation, and the instructor and admin tools.