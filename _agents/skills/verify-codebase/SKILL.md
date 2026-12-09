---
name: verify-codebase
description: >-
  Polyglot two-speed codebase verification across Flutter, React/TypeScript,
  Dart packages, Cloud Run services (Python, Dart, Go), Google ADK agents, and
  Firebase security rules. Supports fast local iteration (--mode local) and
  zero-warning pre-merge/CI gating (--mode strict).
---

# Verify Codebase (Two-Speed Polyglot Verification)

Use this skill after implementing features, fixing bugs, upgrading dependencies, or preparing for **Gate 3 (Pre-Merge)** to verify code health, formatting, static analysis, automated tests, architectural boundaries, and spec alignment across the monorepo.

---

## Two-Speed Verification Model

This workspace enforces craftsmanship using two distinct verification speeds via `_agents/skills/verify-codebase/scripts/verify_workspace.py`:

| Mode | When to Use | Formatting Behavior | Analyzer Strictness | Additional Audits |
| :--- | :--- | :--- | :--- | :--- |
| **`--mode local`** | Builders iterating locally or preparing `[BUILD_READY]` | **Auto-formats** files in place (`dart format`, `prettier --write`, `ruff format`, `gofmt -w`) | Errors fail; **warnings are surfaced cleanly without blocking** exploratory edits | Unit, widget, and component tests for targeted subprojects |
| **`--mode strict`** | `qa-test-engineer`, Orchestrator **Gate 3**, and GitHub Actions CI | **Read-only check** (`--set-exit-if-changed`, `--check`, `gofmt -l`) — fails if unformatted | **Zero warnings allowed** (`--fatal-warnings`, `--max-warnings=0`, `ruff check`, `golangci-lint`) | Secret/hygiene scan, bare-`TODO` check, Firebase rules tests, ADK evals, architectural & `docs/` audit |

---

## Quick Commands

Run from the repository root:

```bash
# Mode 1: Fast local iteration across all scaffolded components
python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode local

# Mode 1 scoped to a single owned directory (ideal for Swarm Builders)
python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode local --only apps/mobile

# Mode 2: Full pre-merge / Gate 3 / CI verification across the workspace
python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict

# Mode 2 (mid-loop fix iteration only): skip ~20s Flutter Web build until final Gate 3 pass
python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict --skip-web-build
```

> **Gate 3 / CI Rule:** `--skip-web-build` is strictly for faster mid-loop strict iterations. Final Gate 3 sign-off and GitHub Actions CI **must** run `--mode strict` without `--skip-web-build`.

---

## Step-by-Step Verification Workflow

### Step 1: Run Automated Polyglot Checks
Execute `verify_workspace.py` with `--mode local` (during active build tasks) or `--mode strict` (for QA sign-off and Gate 3 pre-merge).

The runner auto-discovers every initialized subproject under `apps/*`, `packages/*`, `services/*`, `agents/*`, and `firebase/` and runs stack-appropriate checks:

1. **Flutter Apps (`apps/*` with `flutter` in `pubspec.yaml`):**
   - *Local:* `dart format .` -> `flutter analyze --no-fatal-warnings` -> `flutter test` (executing `pumpScreenMatrix` across compact/standard phone portrait, phone landscape, `200%` text scale, open soft-keyboard inset, tablet, desktop, light/dark themes, and `iOS`/`android`/`macOS` target platforms) -> deterministic `flutter-craft` scan (`WARN` on `Widget _build*()`, nested ternaries, domain UI imports, cross-feature `lib/ui/` leaks, circular `lib/` imports, deprecated `flutter/material.dart`, and raw `Color(0x...)` outside `lib/ui/core/themes/`)
   - *Strict:* `dart format --output=none --set-exit-if-changed .` -> `flutter analyze --fatal-warnings` -> `flutter test` -> `flutter-craft` (`FAIL` on any violation) -> multi-viewport matrix presence check -> unguarded `dart:io`/`dart:html` Web-compatibility guard -> `flutter build web --no-pub` (when `web/` exists; skippable mid-loop via `--skip-web-build`, mandatory at Gate 3 / CI)
2. **React / TypeScript Apps (`apps/*` or `packages/*` with `package.json`):**
   - *Local:* `npx prettier --write .` -> `npx tsc --noEmit` -> `npx eslint .` (warnings non-blocking) -> Vitest unit/component tests
   - *Strict:* `npx prettier --check .` -> `npx tsc --noEmit` -> `npx eslint . --max-warnings=0` -> Vitest suite -> **Playwright real-browser responsive & orientation matrix** (`npx playwright test` across `320x568` portrait, `390x844` portrait, `844x390` landscape, tablet, and desktop in Chromium + WebKit when `playwright.config.ts` is present)
3. **Pure-Dart Packages & Dart Cloud Run Services (`packages/*`, `services/*`):**
   - *Local:* `dart format .` -> `dart analyze --no-fatal-warnings` -> `dart test`
   - *Strict:* `dart format --output=none --set-exit-if-changed .` -> `dart analyze --fatal-warnings` -> `dart test`
4. **Python Cloud Run Services (`services/*` with `pyproject.toml`):**
   - *Local:* `uv run ruff format .` -> `uv run ruff check .` (warnings non-blocking where applicable) -> `uv run pytest`
   - *Strict:* `uv run ruff format --check .` -> `uv run ruff check .` -> `uv run pyright` / `mypy` (if configured) -> `uv run pytest`
5. **Go Cloud Run Services (`services/*` with `go.mod`):**
   - *Local:* `gofmt -w .` -> `go vet ./...` -> `go test ./...`
   - *Strict:* `gofmt -l .` (must be empty) -> `golangci-lint run` (fallback `go vet ./...`) -> `go test -race ./...`
6. **Google ADK Agents (`agents/*`):**
   - *Local:* `uv run ruff format .` -> `uv run ruff check .` -> `uv run pytest`
   - *Strict:* `uv run ruff format --check .` -> `uv run ruff check .` -> `uv run pytest` + ADK evaluation sanity checks (when offline/mocked eval datasets are configured)
7. **Firebase Security Rules (`firebase/`):**
   - Validates presence of default-deny `firestore.rules` / `storage.rules` and runs `@firebase/rules-unit-testing` (`firebase emulators:exec --project demo-app --only firestore "npm --prefix firebase test"` or `npm test` inside `firebase/`) when `firebase/package.json` is installed.
8. **AI SDK Freshness, Locked-Spec Hygiene & Dart Pub Workspace Checks:**
   - Scans `apps/`, `packages/`, `services/`, and `agents/` for deprecated Gemini/Vertex AI SDKs (`google-generativeai`, `vertexai.generative_models`, `google_generative_ai`, `firebase_vertexai`, `@google/generative-ai`, `firebase/vertexai`) and retired `gemini-1.x` / `gemini-pro` model strings (`WARN` in `local`, `FAIL` in `strict`).
   - Scans locked `docs/specs/**/*.md` files (excluding `Status: Draft` / `In Progress`) for unresolved `TBD` or `TODO` placeholders (`WARN` in `local`, `FAIL` in `strict`).
   - Verifies a root `pubspec.yaml` Dart Pub Workspace (`workspace:` + `resolution: workspace`) whenever 2+ Dart/Flutter subprojects coexist.
9. **Harness Self-Verification (`_agents/`):**
   - Validates JSON configs (`permissions.json`, `hooks.json`, `plugins.json`, `mcp_plugins/`), YAML frontmatter across `_agents/{agents,rules,skills}` (including validating every persona's explicit `tools:` list against Antigravity's built-in tool registry and `permissions.json`), internal `_agents/` markdown path references (when `TEMPLATE_PLAN.md` is present), `test_pre_tool_guard.py` permission tests, `test_verify_workspace.py` verifier tests, `test_process_images.py` asset-processor tests, and `harvest_template_diff.py` leak checks.

---

### Step 2: Architectural Boundary Check (`--mode strict` & Code Review)
Verify that structural layer boundaries hold across modified components:

1. **Client Layer Isolation:**
   - **Flutter (MVVM):** Views/Widgets depend only on ViewModels (`ChangeNotifier` / `ValueNotifier` / `Command`) and never import low-level HTTP clients, `cloud_firestore`, or platform SDKs directly.
   - **Themed UI:** Flutter widgets resolve colors, typography, and spacing from `Theme.of(context)` rather than hardcoded hex colors or magic pixel constants; React components use project design tokens/CSS variables consistently.
   - **React:** Presentational components stay free of raw `fetch`/Firebase SDK calls, delegating data access to typed hooks and service modules.
2. **Contract Fidelity:**
   - Shared pure-Dart DTOs live in `packages/shared_models/` when using Flutter + Dart Cloud Run.
   - Python/Go Cloud Run services and React clients match `docs/specs/<feature>/contract.md` and `openapi.yaml` without undocumented field drift.
3. **Environment & Test Isolation:**
   - Automated tests mock or emulate external services (Firebase Local Emulator Suite, fake repositories, `httpx.AsyncClient` / `MockClient`) with zero live cloud calls or cross-test state pollution.
4. **Craftsmanship Hygiene (`_agents/rules/02-code-craftsmanship.md`):**
   - Public classes, widgets, components, functions, and types have idiomatic doc comments (`///`, `/** */`, Google-style docstrings, Go doc comments).
   - No commented-out code blocks, debug print statements (`print()`, stray `console.log()`), committed `.env` files, or ownerless `TODO` comments remain.

---

### Step 3: Documentation & Milestone Audit (`--mode strict`)
Before declaring **Gate 3** ready:
1. **`docs/specs/<feature>/`:** Confirm `ux.md`, `contract.md`, and `openapi.yaml` (if present) accurately reflect the final implemented routes, schemas, error codes, and UI states.
2. **`docs/PROGRESS.md`:** Confirm completed milestones, active feature branches, and known follow-ups are up to date.
3. **`AGENTS.md`:** If a new app, service, agent, or package directory was added, confirm root `AGENTS.md` lists its directory and dev/test commands.

---

### Step 4: Final Verdict
Report the structured summary table from `verify_workspace.py` along with architectural and documentation check results:
- **PASS:** Every check in the active mode succeeded. Builders may send `[BUILD_READY]`; QA/Orchestrator may issue `[GATE_VERDICT] PASS` and present Gate 3 to the user.
- **FAIL:** Keep iterating to fix every failing check before completing the task. If an external blocker prevents resolution, report exact reproduction output and ask for guidance.
