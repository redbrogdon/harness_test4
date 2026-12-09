---
name: update-dependencies
description: >-
  Safely checks and upgrades SDK bounds and direct dependencies across polyglot
  monorepo components: Dart/Flutter (pubspec.yaml), React/Node (package.json),
  Python/uv (pyproject.toml), and Go (go.mod), followed by static analysis and
  test verification.
---

# Update Dependencies (Polyglot Safe Upgrader)

Use this skill to audit outdated packages, align local SDK lower bounds where appropriate, apply safe dependency upgrades across active workspace components, and verify every updated target compiles and passes tests cleanly.

---

## Core Guardrails

1. **Direct Dependencies Only:** Update version constraints only for packages already declared as direct or dev dependencies in project manifests (`pubspec.yaml`, `package.json`, `pyproject.toml`, `go.mod`). Never promote transitive dependencies into direct manifests.
2. **Preserve Workspace / Path Links:** Never overwrite local monorepo path or workspace references (such as `path: ../../packages/shared_models` or npm/uv workspace links) with registry version numbers.
3. **Prompt Before Breaking Majors in Node/Python:** Apply compatible minor/patch updates automatically; pause and confirm with the user before upgrading across major framework boundaries (e.g., React, Next.js, Vite, ESLint, FastAPI, or ADK major versions) unless explicitly requested.
4. **Verify or Revert:** Every upgraded component must pass dependency resolution, static analysis/typechecking, and automated tests before finishing. If an upgrade introduces an unresolvable conflict or regression, revert that manifest + lockfile to its clean pre-upgrade state and report the blocker clearly.

---

## Step 1: Discover Active Manifests

Scan the workspace (or the specific component path requested by the user) for initialized manifests across:
- `packages/*` (`pubspec.yaml`, `package.json`) — **upgrade shared packages first** so downstream apps/services validate against updated shared models.
- `apps/*` (`pubspec.yaml` for Flutter, `package.json` for React/Vite/Next.js).
- `services/*` (`pyproject.toml` for Python/FastAPI, `pubspec.yaml` for Dart Cloud Run, `go.mod` for Go Cloud Run).
- `agents/*` (`pyproject.toml` for Google ADK Python agents).
- `firebase/` (`package.json` if a security-rules test harness is present).

If a requested manifest is missing or unreadable, fail early and report the exact path.

---

## Step 2: Stack-Specific Upgrade Workflows

### A. Dart & Flutter (`apps/*`, `packages/*`, `services/*`)

1. **Inspect `pubspec.yaml` & Local Dart SDK:**
   - Read `pubspec.yaml` to note direct `dependencies:`, `dev_dependencies:`, local `path:` dependencies, and the `environment.sdk` constraint.
   - Run `dart --version` to obtain the installed stable Dart SDK version (e.g., `3.12.0`).
2. **Check & Resolve Compatible Package Upgrades:**
   - If `dart-mcp-server` is enabled, invoke its `pub` tool (`outdated` then `upgrade`) on the subproject root; otherwise run `flutter pub outdated` / `dart pub outdated` followed by `flutter pub upgrade` / `dart pub upgrade`.
3. **Update `pubspec.yaml` Constraints Cleanly:**
   - **Dart SDK Lower Bound:** If the local stable Dart SDK version is newer than the lower bound of `environment.sdk`, bump the lower bound to match (e.g., `sdk: '>=3.8.0 <4.0.0'` -> `sdk: '>=3.12.0 <4.0.0'`).
   - **Direct & Dev Packages:** Update each upgraded direct/dev package constraint in `pubspec.yaml` to its resolved caret version (e.g., `go_router: ^14.6.2` -> `go_router: ^14.8.1`).
   - **Never** add transitive dependencies from `pubspec.lock` into `pubspec.yaml`.
4. **Verify:**
   - Run `flutter pub get` (or `dart pub get`), `flutter analyze` / `dart analyze`, and `flutter test` / `dart test`.

---

### B. React / TypeScript / Node (`apps/*`, `firebase/`)

1. **Audit Outdated Packages:**
   - Run `npm outdated` in the subproject directory to compare `Current`, `Wanted` (semver-compatible), and `Latest` (potentially major) versions.
2. **Apply Safe Upgrades:**
   - Apply compatible minor/patch updates first (`npm update` and update caret ranges in `package.json` if requested, or targeted `npm install <pkg>@^<wanted>`).
   - If major version jumps exist in `Latest` (e.g., `vite`, `next`, `react`, `typescript`, `eslint`), list them concisely and confirm with the user before applying major bumps.
3. **Verify:**
   - Run `npx tsc --noEmit`, `npx eslint .`, and `npm test -- --run` (if a test script exists).

---

### C. Python & Google ADK (`services/*`, `agents/*` with `uv`)

1. **Upgrade Lockfile Within Declared Bounds:**
   - Run `uv lock --upgrade` inside the service or agent directory to resolve the latest compatible versions of all dependencies.
   - Sync the virtual environment with `uv sync --all-extras --dev`.
   - If minimum bounds in `pyproject.toml` (`dependencies` / `[dependency-groups]`) should be raised or a major upper bound prevents a requested upgrade, confirm major bumps with the user before editing `pyproject.toml`.
2. **Verify:**
   - Run `uv run ruff check .`, optional `uv run pyright` / `mypy`, and `uv run pytest`.

---

### D. Go (`services/*` with `go.mod`)

1. **Upgrade Module Dependencies:**
   - Check the local toolchain via `go version`.
   - Run `go get -u ./...` followed by `go mod tidy` inside `services/<name>/` to pull latest minor/patch module releases and prune unused `go.sum` entries.
2. **Verify:**
   - Run `go vet ./...` and `go test ./...`.

---

## Step 3: Workspace-Wide Verification & Concise Summary

1. Execute the polyglot verifier across all touched components:
   ```bash
   python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode local
   ```
2. Present a **concise, clean summary** grouped by subproject path listing **only** the SDK constraints and direct/dev dependencies whose versions changed (`package: old -> new`). Avoid dumping raw lockfile diffs or noisy command logs.
