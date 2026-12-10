# Project Progress Ledger (`docs/PROGRESS.md`)

## Workspace Status
- **Active Topology:** `apps/todo_app/` (Multi-platform Flutter 3.50+ / Dart 3.14+ client, strictly local-only via `SharedPreferencesAsync`; zero backend/Firebase/Cloud Run/ADK)
- **Active CI/CD:** `.github/workflows/ci.yml` (`Flutter CI` — conventional Dart/Flutter format, analyze, test, and web build checks)
- **Enabled MCP Plugins:** `dart-mcp`
- **Locked Design System:** [`docs/design-system.md`](./design-system.md) (`Warm Sage Paper` + `Stacked Ritual` cross-platform launcher icons)

## Milestones & Features

| Issue / Milestone | Branch | Spec / Artifact Directory | Status | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **M0 — Workspace Init & 10-Theme Design System Workbench** | `main` (`PR #2`) | [`docs/design-system.md`](./design-system.md) | `Merged` | Scaffolded `apps/todo_app/`, enabled `dart-mcp`, locked **Warm Sage Paper** + exported 43 **Stacked Ritual** launcher icons across Android/iOS/macOS/Web. |
| **#1 — Create new Flutter application** | `main` (`PR #2`) | [`docs/specs/issue-1-create-new-flutter-application/`](./specs/issue-1-create-new-flutter-application/) | `Merged` | Full local-only MVVM Todo app merged on `main` (`4f83ea7`) after 4/4 adversarial PASS (`56/56` Flutter tests + `19/19` strict checks). |
| **#3 — We need CI!** | `main` (`PR #4`) | [`docs/specs/issue-3-we-need-ci/`](./specs/issue-3-we-need-ci/) | `Merged` | Conventional Flutter-only CI (`.github/workflows/ci.yml` / `Flutter CI`) merged on `main` (`070d61c`). |
| **#5 — README badge for CI** | `feat/issue-5-readme-badge-for-ci` | `N/A — Small Polish fast-path` | `Verified on feat/issue-5-readme-badge-for-ci (Awaiting Gate 3 Merge)` | Added clickable `Flutter CI` workflow status badge (`branch=main`) to the top of `README.md`. |
