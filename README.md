# Todo

[![Flutter CI](https://github.com/redbrogdon/harness_test4/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/redbrogdon/harness_test4/actions/workflows/ci.yml)

A calm, fast, strictly local-only multi-platform Flutter application for tracking a personal list of TODOs across Android, iOS, macOS, and Web.

## Workspace Layout

- `apps/todo_app/` — Flutter 3.50+ / Dart 3.14+ client (layered MVVM + `Command` + `Result` + `go_router` + standalone `material_ui` + `SharedPreferencesAsync` local persistence).
- `.github/workflows/ci.yml` — GitHub Actions **Flutter CI** workflow running formatting, static analysis (`--fatal-warnings`), tests, and Web build checks for `apps/todo_app/` on PRs to `main` and pushes to `main`.
- `docs/specs/` — Committed UX specifications, local persistence contracts, and theme preview galleries.
- `docs/PROGRESS.md` — Milestone and feature tracking ledger.

## Running Locally

```bash
cd apps/todo_app
cp config/dev.example.json config/dev.json
flutter run --dart-define-from-file=config/dev.json
```

In debug mode, open `/dev/design-system` (or tap the palette icon in the app bar) to explore all 10 candidate multi-axis themes, toggle Light/Dark mode, and test `100%`–`200%` text scaling.

## Verification

```bash
dart format --output=none --set-exit-if-changed apps/todo_app
flutter analyze --fatal-warnings apps/todo_app
flutter test apps/todo_app
(cd apps/todo_app && flutter build web --no-pub)
```
