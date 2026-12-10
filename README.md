# Todo

A calm, fast, strictly local-only multi-platform Flutter application for tracking a personal list of TODOs across Android, iOS, macOS, and Web.

## Workspace Layout

- `apps/todo_app/` — Flutter 3.50+ / Dart 3.14+ client (layered MVVM + `Command` + `Result` + `go_router` + standalone `material_ui` + `SharedPreferencesAsync` local persistence).
- `.github/workflows/ci.yml` — GitHub Actions **Polyglot Strict CI** workflow (`Verify Workspace (Strict Mode)`) running strict formatting, analysis, tests, web build, and harness checks on PRs to `main` and pushes to `main`.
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
# Single-command strict CI parity gate (same check run by GitHub Actions):
python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict

# Direct Flutter checks:
dart format apps/todo_app
flutter analyze --fatal-warnings apps/todo_app
flutter test apps/todo_app
(cd apps/todo_app && flutter build web --no-pub)
```
