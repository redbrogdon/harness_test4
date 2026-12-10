# Workspace Agent Contract (`AGENTS.md`) — Todo

## 1. Project Overview
**Todo** is a calm, fast, strictly local-only multi-platform Flutter application (`apps/todo_app/`) for tracking a personal list of TODOs across Android, iOS, macOS, and Web. All data persists privately on-device via `SharedPreferencesAsync` behind a `LocalStorageService` + `TodoRepository` interface (zero backend, zero Firebase, zero `dart:io`).

---

## 2. Active Workspace Architecture & Components

All components live in dedicated subdirectories so new clients, services, shared packages, or AI agents can be added without moving existing files:

- `apps/todo_app/` — Multi-platform Flutter 3.50+ / Dart 3.14+ client (Android, iOS, macOS, Web) using layered MVVM (`ChangeNotifier`, disposal-safe `Command0`/`Command1`, sealed `Result<T>`), `go_router`, standalone `package:material_ui/material_ui.dart`, `shared_preferences`, and `package:checks`.
- `.github/workflows/ci.yml` — GitHub Actions **Flutter CI** workflow running `flutter pub get`, `dart format`, `flutter analyze --fatal-warnings`, `flutter test`, and `flutter build web --no-pub` in `apps/todo_app/` on pull requests targeting `main`, pushes to `main`, and `workflow_dispatch` (strict `contents: read`, zero secrets).
- `docs/specs/` — Committed UX specs (`ux.md`), local persistence/system contracts (`contract.md`), and visual theme previews.
- `docs/PROGRESS.md` — Committed milestone and issue progress ledger.

### Enabled MCP Plugins (`_agents/plugins.json`)
- `dart-mcp` (enabled)
- `firebase-mcp` (dormant)
- `cloud-run-mcp` (dormant)

---

## 3. Local Development & Verification Commands

### Running Locally (Local-Only, Zero Emulators)
```bash
cd apps/todo_app
flutter run --dart-define-from-file=config/dev.json
```

### Static Analysis, Formatting & Tests (`verify-codebase`)
```bash
# Fast local iteration:
python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode local

# Pre-merge / strict zero-warning gate:
python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict

# Direct Flutter checks:
dart format apps/todo_app
flutter analyze --fatal-warnings apps/todo_app
flutter test apps/todo_app
(cd apps/todo_app && flutter build web --no-pub)
```

---

## 4. Orchestration, Design System & Swarm Workflows

- **Design System Workbench (`_agents/skills/design-system-workbench/SKILL.md`):** Explores 10 switchable themes and reusable UI primitives in a zero-dependency `/dev/design-system` route, locking the winning tokens and catalog into `docs/design-system.md`.
- **Plan & Spec (`_agents/skills/swarm-plan-spec/SKILL.md`):** Runs discovery, UX design (`docs/specs/<feature>/ux.md`), and API/schema contract definition (`docs/specs/<feature>/contract.md`), then **halts at Gate 2 for human approval**.
- **Build Loop (`_agents/skills/swarm-build-loop/SKILL.md`):** Dispatches parallel stack builders against a locked contract and iterates with QA, Security, Accessibility, and Code Review until zero `BLOCKER`/`MAJOR` findings remain, then **halts at Gate 3 before merging to `main`**.
- **Audit Swarm (`_agents/skills/swarm-audit/SKILL.md`):** Runs parallel read-only Security, Accessibility, Code Craftsmanship, and QA reviews across the repository or branch diff.

---

## 5. Human Review Gates & Progress Tracking

1. **Gate 1 (Topology):** Confirm stack additions or cloud project layout (`single` vs. `dev`+`prod`) before scaffolding or provisioning.
2. **Gate 2 (Contract):** Obtain user sign-off on `docs/specs/<feature>/` before launching parallel feature builders (and on any breaking `[CONTRACT_AMENDMENT]`).
3. **Gate 3 (Pre-Merge):** Present verification verdicts and diff summary on `feat/<slug>` before merging into `main`.
4. **Gate 4 & Role Permissions:** Enforced via `_agents/hooks.json` + `_agents/permissions.json`—auto-allows safe inner-loop checks/emulators, blocks `.env`/key file access, enforces per-agent path/command scopes, and requires explicit UI confirmation for `git push`, `gh pr merge`, cloud deploys, IAM/secret changes, or destructive commands.

Always keep `docs/PROGRESS.md` updated as specs lock and milestones merge.

---

## 6. Expanding the Stack Later (Just-in-Time Additions)

Dormant stack skills and scoped rules remain available under `_agents/`:
- **Add a Flutter client:** Read `_agents/skills/add-client-flutter/SKILL.md` (`apps/<name>/`).
- **Add a React SPA or Next.js client:** Read `_agents/skills/add-client-react/SKILL.md` (`apps/<name>/`).
- **Add Firebase Auth / Firestore / Storage / Hosting:** Read `_agents/skills/add-backend-firebase/SKILL.md` (`firebase/`).
- **Add a Cloud Run backend (Python, Dart, or Go):** Read `_agents/skills/add-backend-cloud-run/SKILL.md` (`services/<name>/`).
- **Add a Google ADK AI agent:** Read `_agents/skills/add-backend-adk-agent/SKILL.md` (`agents/<name>/`).
- **Provision live GCP / Firebase projects:** Read `_agents/skills/connect-cloud-env/SKILL.md`.
- **Add GitHub Actions CI/CD (Workload Identity Federation, if hosted on GitHub):** Read `_agents/skills/add-cicd-github-actions/SKILL.md`.
- **Toggle MCP servers:** Run `python3 _agents/skills/kickoff-new-project/scripts/configure_plugins.py --enable <plugin>`.
- **Adjust project-wide or per-agent permissions:** Edit `_agents/permissions.json`.
- **Log feedback to improve `harness`:** Read `_agents/skills/template-retro/SKILL.md` (`docs/TEMPLATE_FEEDBACK.md`).
