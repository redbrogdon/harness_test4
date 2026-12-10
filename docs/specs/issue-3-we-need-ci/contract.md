# System & CI/CD Contract: `GitHub Actions Strict CI (Issue #3)`

- **Feature Slug:** `issue-3-we-need-ci`
- **Target Branch:** `feat/issue-3-we-need-ci`
- **Status:** `Draft (Awaiting Gate 2 Approval)`
- **Impacted Components:** `.github/workflows/ci.yml`, `AGENTS.md`, `docs/PROGRESS.md` *(zero runtime changes under `apps/todo_app/`; `packages/`, `services/`, `agents/`, and `firebase/` remain `N/A`)*
- **Companion UX Spec:** `N/A — CI/CD Infrastructure Only`
- **Companion Schema:** `N/A — CI/CD Infrastructure Only`

---

## 1. Architecture & Boundary Decision Record (ADR)

### 1.1 Gate 1 + Gate 2 Topology Decision
Issue #3 ("We need CI!") requests GitHub Actions workflows that execute the codebase's test and verification suites on pull requests (as a merge requirement) and whenever new code lands on `main`. Approving this specification locks both **Gate 1 (CI/CD Topology)** and **Gate 2 (Workflow & Governance Contract)**:

1. **Active Workflow Target — Verification Only (`.github/workflows/ci.yml`):**
   - Tailor `_agents/skills/add-cicd-github-actions/resources/ci.workflow.yml` into `.github/workflows/ci.yml` as the single canonical GitHub Actions verification pipeline for `redbrogdon/harness_test4`.
   - Execute `python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict` as the single source of truth so local pre-merge checks and remote CI checks never drift.
   - Retain dynamic polyglot stack detection (`flutter`, `dart_workspace`, `node`, `firebase_tests`, `playwright`, `python`, `go`, plus `uv_harness`) so adding React, Cloud Run, ADK, or Firebase components later activates their CI toolchains automatically with zero workflow rewrites.
2. **Explicitly Omitted Cloud Deployment Targets (`N/A`):**
   - `.github/workflows/deploy-cloud-run.yml`: `N/A` — zero `services/` directories exist.
   - `.github/workflows/deploy-firebase.yml`: `N/A` — zero `firebase/` directories exist; `apps/todo_app/` is strictly local-only.
   - Google Cloud Workload Identity Federation (`_agents/skills/add-cicd-github-actions/scripts/setup_workload_identity.sh`), `id-token: write`, and GitHub Variables (`GCP_PROJECT_ID`, `GCP_WORKLOAD_IDENTITY_PROVIDER`, `GCP_SERVICE_ACCOUNT`, `GCP_REGION`): `N/A` — no cloud infrastructure or deployment target is in scope. Zero repository secrets or long-lived tokens are needed or referenced.

### 1.2 Compute & Persistence Split
- **Local-Only Client (`apps/todo_app/`):** Unchanged. Multi-platform Flutter 3.50+ / Dart 3.14+ (`environment: sdk: ^3.14.0`) Todo application using on-device `SharedPreferencesAsync` persistence. Verified in CI via `dart format`, `flutter analyze --fatal-warnings`, `flutter test`, craftsmanship/import/viewport audits, and `flutter build web --no-pub`.
- **Firebase Client Essentials (`firebase/`):** `N/A — Strictly Local-Only Architecture`.
- **Serverless Backend (`services/`):** `N/A — Strictly Local-Only Architecture`.
- **AI Agent (`agents/`):** `N/A — Strictly Local-Only Architecture`.

### 1.3 Local Development & CI Parity Strategy
- **Zero Emulators / Zero Cloud Dependencies:** The entire CI workflow runs hermetically on GitHub-hosted `ubuntu-latest` runners using only public package registries (`pub.dev`, PyPI via `uv` for PEP 723 harness script tests).
- **Exact Local Parity Command:** Developers and swarm agents reproduce the full CI gate locally before opening or updating a PR via:
  ```bash
  python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict
  ```

---

## 2. Authentication, Authorization, Supply-Chain Security & Trust Boundary

- **Required Client Headers (HTTP / SSE):** `N/A — CI/CD Infrastructure Only`.
- **Identity & Tenant Scoping:** `N/A — CI/CD Infrastructure Only`.
- **On-Device Trust Boundary:** `N/A — CI/CD Infrastructure Only` (no modifications to `apps/todo_app/` runtime code or storage contract).

### 2.1 GitHub Actions Trust Boundary & Supply-Chain Controls
1. **Strict Least-Privilege `GITHUB_TOKEN`:**
   - Declare top-level `permissions: { contents: read }` explicitly.
   - Grant **zero** write scopes (`contents: write`, `pull-requests: write`, `id-token: write`, `packages: write`, `statuses: write` are all absent).
   - Reference **zero** `${{ secrets.* }}` values anywhere in `.github/workflows/ci.yml`.
2. **Fork-Safe Event Triggers (Zero `pull_request_target`):**
   - Trigger strictly on `pull_request` (`branches: [main]`), `push` (`branches: [main]`), `workflow_call`, and `workflow_dispatch`.
   - Never use `pull_request_target` so untrusted fork PRs execute in an unprivileged, read-only context.
3. **Zero Script Injection in `run:` Blocks:**
   - Never interpolate untrusted GitHub event fields (`github.event.pull_request.title`, `github.event.pull_request.body`, `github.head_ref`, commit messages, or actor names) inside `run:` shell scripts.
   - Only trusted boolean values emitted by `steps.detect.outputs.*` (strictly `"true"` or `"false"`) and `${GITHUB_OUTPUT}` are referenced in shell steps.
4. **Action Version Pinning:**
   - Every third-party action is explicitly pinned to an official major version tag (and may optionally be tightened to full 40-char commit SHAs in a future hardening pass):
     - `actions/checkout@v4`
     - `actions/setup-python@v5`
     - `astral-sh/setup-uv@v5`
     - `actions/setup-node@v4`
     - `actions/setup-java@v4`
     - `subosito/flutter-action@v2`
     - `actions/setup-go@v5`
     - `golangci/golangci-lint-action@v6`
5. **Bounded Execution & Concurrency Hygiene:**
   - Job timeout capped at `timeout-minutes: 20` to prevent runaway runner consumption.
   - Concurrency cancels superseded PR runs immediately while protecting `main` push builds from cancellation.

### 2.2 GitHub App Permission Prerequisite for Phase 2 Push (Gate 4 Notice)
- **Required Prerequisite Before Pushing `.github/workflows/ci.yml`:**
  - Pushing commits that create or modify files under `.github/workflows/` via the `redbrogdon-antigravity[bot]` GitHub App installation (`159933130`) requires granting **`Workflows: Read and write`** (`workflows: write`) on installation `159933130`.
  - Without `workflows: write`, GitHub's Git endpoint rejects the push (`refusing to allow a GitHub App to create or update workflow '.github/workflows/ci.yml' without 'workflows' permission`).
  - **Maintainer Action (Before Phase 2 Push):** In GitHub App settings for `redbrogdon-antigravity` -> **Permissions & events -> Repository permissions -> Workflows**, set to **Read and write** and accept the updated permission on installation `159933130` for `redbrogdon/harness_test4`.
- **Intentionally Withheld Admin Scope:**
  - `redbrogdon-antigravity[bot]` intentionally lacks `administration: write`. Configuring `main` Branch Protection / Repository Rulesets remains a human maintainer action (Section 7).

---

## 3A. Cloud Firestore & Storage Schema (For `firebase-rules-specialist`)

`N/A — CI/CD Infrastructure Only.` No Firebase services, security rules, or indexes exist in this repository.

---

## 3B. On-Device Local Persistence Schema

`N/A — CI/CD Infrastructure Only.` The existing local persistence contract for `apps/todo_app/` locked in [`docs/specs/issue-1-create-new-flutter-application/contract.md`](../issue-1-create-new-flutter-application/contract.md) is unchanged.

---

## 4. HTTP / Streaming API Contract (`services/<name>/`)

`N/A — CI/CD Infrastructure Only.`

---

## 5. ADK Agent Contract (`agents/<name>/`)

`N/A — CI/CD Infrastructure Only.`

---

## 6. GitHub Actions Workflow Contract (`.github/workflows/ci.yml`)

### 6.1 Top-Level Workflow Metadata
| Property | Contract Value | Rationale |
| :--- | :--- | :--- |
| **File Path** | `.github/workflows/ci.yml` | Standard GitHub Actions discovery path |
| **Workflow `name`** | `Polyglot Strict CI` | Matches canonical harness CI template |
| **Triggers (`on`)** | `pull_request` (`branches: [main]`), `push` (`branches: [main]`), `workflow_call`, `workflow_dispatch` | Gates every PR to `main`, verifies every commit landed on `main`, supports future deploy workflow reuse, and allows manual runs in the Actions tab |
| **`permissions`** | `contents: read` | Strict least privilege; zero write scopes, zero OIDC tokens, zero secrets |
| **`concurrency.group`** | `ci-${{ github.workflow }}-${{ github.ref }}` | Isolates concurrency per workflow and git ref (PR ref vs. `refs/heads/main`) |
| **`concurrency.cancel-in-progress`** | `${{ github.event_name == 'pull_request' }}` | Cancels stale in-flight PR runs on new pushes while **never** canceling `main` push verification runs |

### 6.2 Job & Runner Specification
| Property | Contract Value | Rationale |
| :--- | :--- | :--- |
| **Job ID** | `verify` | Stable machine identifier |
| **Display `name` (Required Check Name)** | `Verify Workspace (Strict Mode)` | Exact status check string registered in GitHub Branch Protection / Repository Rulesets |
| **Runner (`runs-on`)** | `ubuntu-latest` | Fast, standard Linux runner supporting Flutter Linux/Web toolchain, Dart, Python 3.12, and `uv` |
| **`timeout-minutes`** | `20` | Accommodates cold Flutter SDK + `pub get` + `flutter test` + `flutter build web` with generous margin while capping hangs |

### 6.3 Critical Toolchain & Dependency Requirements
1. **Critical `uv` Harness Fix (`has_uv_harness`):**
   - `_agents/skills/verify-codebase/scripts/verify_workspace.py` runs `image-script-tests` whenever `_agents/skills/image-asset-generator/scripts/test_process_images.py` exists.
   - `test_process_images.py` declares a PEP 723 inline dependency on `pillow>=10.0.0` (`#!/usr/bin/env -S uv run`). `verify_workspace.py` invokes `uv run _agents/skills/image-asset-generator/scripts/test_process_images.py` when `uv` is on `PATH`, falling back to bare `python3` otherwise.
   - In the stock `ci.workflow.yml` template, `astral-sh/setup-uv@v5` only ran when `services/*/pyproject.toml` or `agents/*/pyproject.toml` existed (`python == 'true'`). In this Flutter-only repo, `python` is `'false'`, which would omit `uv` and fail (or miss Pillow coverage with `ModuleNotFoundError: No module named 'PIL'`) on clean `ubuntu-latest` runners.
   - **Contract Fix:** Add `has_uv_harness` detection in the `detect` step (`[ -f "_agents/skills/image-asset-generator/scripts/test_process_images.py" ]`) and install `astral-sh/setup-uv@v5` whenever `steps.detect.outputs.python == 'true' || steps.detect.outputs.uv_harness == 'true'`.
   - Set `enable-cache: ${{ steps.detect.outputs.python == 'true' }}` on `astral-sh/setup-uv@v5` so `setup-uv` does not warn/fail searching for nonexistent `uv.lock`/`pyproject.toml` cache globs while no Python subproject exists, yet automatically enables dependency caching once Python services or agents are added.
2. **Flutter & Dart SDK Alignment:**
   - `apps/todo_app/pubspec.yaml` specifies `environment: sdk: ^3.14.0` (verified locally on `Flutter 3.50.1` • channel `stable` • `Dart 3.14.0`).
   - `subosito/flutter-action@v2` with `channel: stable` and `cache: true` installs the current Flutter stable release (`3.50.x` / Dart `3.14.x`), cleanly satisfying `^3.14.0`, and caches the SDK + pub cache across runs.
   - The dependency resolution step runs `(cd "apps/todo_app" && flutter pub get)` before `verify_workspace.py --mode strict` so `flutter build web --no-pub` executes without network fetches during the verification phase.
3. **Single Source of Truth Verification Command:**
   - Final step executes `python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict`, which currently runs all **19** strict checks:

| # | Target | Stack | Check Name | Command / Enforcement |
| :--- | :--- | :--- | :--- | :--- |
| 1 | `apps/todo_app` | `flutter` | `format` | `dart format --output=none --set-exit-if-changed .` |
| 2 | `apps/todo_app` | `flutter` | `analyze` | `flutter analyze --fatal-warnings` |
| 3 | `apps/todo_app` | `flutter` | `test` | `flutter test` (all 56 unit, repository, ViewModel, widget, a11y, and multi-viewport tests) |
| 4 | `apps/todo_app` | `flutter` | `flutter-craft` | Bans `Widget _build*()`, nested ternaries, `lib/domain/` UI imports, cross-feature UI imports, circular imports, stray `Color(0x...)` hex colors, and deprecated `package:flutter/material.dart` |
| 5 | `apps/todo_app` | `flutter` | `viewport-matrix` | Verifies `pumpScreenMatrix` multi-viewport/orientation harness coverage in `test/*_test.dart` |
| 6 | `apps/todo_app` | `flutter` | `web-imports` | Verifies zero unguarded `dart:io`, `dart:html`, or `dart:ffi` imports in `lib/` |
| 7 | `apps/todo_app` | `flutter` | `build-web` | `flutter build web --no-pub` |
| 8 | `workspace` | `workspace` | `ai-sdk-freshness` | Zero deprecated Gemini/Vertex SDKs or retired `gemini-1.x`/`pro` models |
| 9 | `docs/specs` | `workspace` | `specs-hygiene` | Zero unresolved placeholder markers in locked `docs/specs/**/*.md` files |
| 10 | `_agents` | `harness` | `harness-json` | Valid JSON configs & 1-to-1 persona coverage in `_agents/permissions.json` |
| 11 | `_agents` | `harness` | `harness-frontmatter` | Valid YAML frontmatter & `tools:` policy alignment across `_agents/` markdown files |
| 12 | `_agents/scripts` | `harness` | `guard-tests` | `python3 _agents/scripts/test_pre_tool_guard.py` |
| 13 | `_agents/scripts` | `harness` | `post-guard-tests` | `python3 _agents/scripts/test_post_tool_craft_guard.py` |
| 14 | `_agents/skills/image-asset-generator` | `harness` | `image-script-tests` | `uv run _agents/skills/image-asset-generator/scripts/test_process_images.py` (with PEP 723 Pillow) |
| 15 | `_agents/skills/verify-codebase` | `harness` | `verifier-tests` | `python3 _agents/skills/verify-codebase/scripts/test_verify_workspace.py` |
| 16 | `_agents/skills/github-issue-factory` | `harness` | `issue-factory-tests` | `python3 _agents/skills/github-issue-factory/scripts/test_issue_queue.py` |
| 17 | `workspace` | `workspace` | `secret-scan` | Zero stray `.env` or service-account JSON key files in source trees |
| 18 | `workspace` | `workspace` | `todo-hygiene` | Zero bare context-free deferred-work comments in source files |
| 19 | `docs/PROGRESS.md` | `workspace` | `docs-ledger` | Confirms `docs/PROGRESS.md` milestone ledger is present |

### 6.4 Authoritative Workflow Blueprint (`.github/workflows/ci.yml`)
The Phase 2 builder must author `.github/workflows/ci.yml` matching this exact contract:

```yaml
name: Polyglot Strict CI

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]
  workflow_call:
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: ci-${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}

jobs:
  verify:
    name: Verify Workspace (Strict Mode)
    runs-on: ubuntu-latest
    timeout-minutes: 20

    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Detect active stack manifests
        id: detect
        run: |
          has_flutter="false"
          has_dart_workspace="false"
          has_node="false"
          has_firebase_tests="false"
          has_playwright="false"
          has_python="false"
          has_uv_harness="false"
          has_go="false"

          if [ -f "pubspec.yaml" ] && grep -Eq '^[[:space:]]*workspace[[:space:]]*:' pubspec.yaml; then
            has_flutter="true"
            has_dart_workspace="true"
          fi
          if compgen -G "apps/*/pubspec.yaml" > /dev/null || \
             compgen -G "packages/*/pubspec.yaml" > /dev/null || \
             compgen -G "services/*/pubspec.yaml" > /dev/null; then
            has_flutter="true"
          fi
          if compgen -G "apps/*/package.json" > /dev/null || \
             compgen -G "packages/*/package.json" > /dev/null || \
             [ -f "firebase/package.json" ]; then
            has_node="true"
          fi
          if [ -f "firebase/package.json" ]; then
            has_firebase_tests="true"
          fi
          if compgen -G "apps/*/playwright.config.*" > /dev/null; then
            has_playwright="true"
          fi
          if compgen -G "services/*/pyproject.toml" > /dev/null || \
             compgen -G "agents/*/pyproject.toml" > /dev/null; then
            has_python="true"
          fi
          if [ -f "_agents/skills/image-asset-generator/scripts/test_process_images.py" ]; then
            has_uv_harness="true"
          fi
          if compgen -G "services/*/go.mod" > /dev/null; then
            has_go="true"
          fi

          {
            echo "flutter=${has_flutter}"
            echo "dart_workspace=${has_dart_workspace}"
            echo "node=${has_node}"
            echo "firebase_tests=${has_firebase_tests}"
            echo "playwright=${has_playwright}"
            echo "python=${has_python}"
            echo "uv_harness=${has_uv_harness}"
            echo "go=${has_go}"
          } >> "${GITHUB_OUTPUT}"

      - name: Set up Python 3.12
        uses: actions/setup-python@v5
        with:
          python-version: "3.12"

      - name: Set up uv
        if: steps.detect.outputs.python == 'true' || steps.detect.outputs.uv_harness == 'true'
        uses: astral-sh/setup-uv@v5
        with:
          enable-cache: ${{ steps.detect.outputs.python == 'true' }}

      - name: Install Python environments
        if: steps.detect.outputs.python == 'true'
        run: |
          for toml in services/*/pyproject.toml agents/*/pyproject.toml; do
            [ -e "${toml}" ] || continue
            dir="$(dirname "${toml}")"
            echo "Syncing uv environment in ${dir}..."
            (cd "${dir}" && uv sync --frozen --all-extras --dev || uv sync --all-extras --dev)
          done

      - name: Set up Node.js 22
        if: steps.detect.outputs.node == 'true'
        uses: actions/setup-node@v4
        with:
          node-version: "22"

      - name: Install Node dependencies
        if: steps.detect.outputs.node == 'true'
        run: |
          for pkg in apps/*/package.json packages/*/package.json firebase/package.json; do
            [ -e "${pkg}" ] || continue
            dir="$(dirname "${pkg}")"
            echo "Installing npm packages in ${dir}..."
            (cd "${dir}" && if [ -f package-lock.json ]; then npm ci; else npm install; fi)
          done

      - name: Set up Java 21 & Firebase CLI (Security Rules Emulator)
        if: steps.detect.outputs.firebase_tests == 'true'
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: "21"

      - name: Install Firebase CLI for Emulator rules tests
        if: steps.detect.outputs.firebase_tests == 'true'
        run: npm install -g firebase-tools

      - name: Install Playwright browsers (Chromium & WebKit)
        if: steps.detect.outputs.playwright == 'true'
        run: |
          for cfg in apps/*/playwright.config.*; do
            [ -e "${cfg}" ] || continue
            dir="$(dirname "${cfg}")"
            echo "Installing Playwright browsers in ${dir}..."
            (cd "${dir}" && npx --no-install playwright install --with-deps chromium webkit)
          done

      - name: Set up Flutter & Dart SDK
        if: steps.detect.outputs.flutter == 'true'
        uses: subosito/flutter-action@v2
        with:
          channel: stable
          cache: true

      - name: Resolve Dart & Flutter dependencies
        if: steps.detect.outputs.flutter == 'true'
        run: |
          if [ "${{ steps.detect.outputs.dart_workspace }}" = "true" ]; then
            flutter pub get
          else
            for pubspec in packages/*/pubspec.yaml services/*/pubspec.yaml apps/*/pubspec.yaml; do
              [ -e "${pubspec}" ] || continue
              dir="$(dirname "${pubspec}")"
              if grep -Eq '^[[:space:]]*flutter[[:space:]]*:' "${pubspec}"; then
                (cd "${dir}" && flutter pub get)
              else
                (cd "${dir}" && dart pub get)
              fi
            done
          fi

      - name: Set up Go & golangci-lint
        if: steps.detect.outputs.go == 'true'
        uses: actions/setup-go@v5
        with:
          go-version: stable

      - name: Install golangci-lint
        if: steps.detect.outputs.go == 'true'
        uses: golangci/golangci-lint-action@v6
        with:
          only-new-issues: false
          skip-run: true

      - name: Run polyglot strict workspace verification
        run: python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict
```

---

## 7. Branch Protection & Required Status Check Contract (`main`)

Enforcing **`Verify Workspace (Strict Mode)`** as a mandatory PR merge gate on `main` is configured in GitHub Repository Settings (not inside `.github/workflows/ci.yml`) and requires repository admin authority (**Gate 4**). Because `redbrogdon-antigravity[bot]` intentionally lacks `administration: write`, the repository maintainer applies this one-time setting immediately after merging the PR for Issue #3 and letting the first workflow run register the check name.

### 7.1 One-Minute GitHub UI Runbook (Recommended: Repository Ruleset)
1. Merge the Issue #3 PR into `main` and confirm **Actions -> Polyglot Strict CI** registers the check **`Verify Workspace (Strict Mode)`**.
2. Navigate to **`https://github.com/redbrogdon/harness_test4/settings/rules`**.
3. Click **New ruleset -> New branch ruleset**.
4. Configure:
   - **Ruleset Name:** `Protect main`
   - **Enforcement status:** `Active`
   - **Target branches:** Click **Add target -> Include default branch** (`main`)
5. Under **Branch rules**, enable:
   - **Restrict deletions**
   - **Block force pushes**
   - **Require a pull request before merging** *(set Required approvals to `0` for solo maintainer flow or `1` for team review)*
   - **Require status checks to pass**:
     - Optionally enable **Require branches to be up to date before merging** (recommended so PRs are tested against latest `main`)
     - Click **Add checks** -> search and select **`Verify Workspace (Strict Mode)`** (source: `GitHub Actions`)
6. Click **Create**.

*(Classic equivalent: **Settings -> Branches -> Add classic branch protection rule** for branch name pattern `main` -> enable **Require a pull request before merging** and **Require status checks to pass before merging** -> select **`Verify Workspace (Strict Mode)`**.)*

### 7.2 Optional One-Command `gh api` Equivalent (Post-Merge Maintainer Admin Action)
After merging Issue #3 and verifying the first **`Verify Workspace (Strict Mode)`** check has reported on `main`, a repository admin authenticated via `gh auth login` may alternatively apply the Repository Ruleset in one command:

```bash
gh api \
  --method POST \
  -H "Accept: application/vnd.github+json" \
  /repos/redbrogdon/harness_test4/rulesets \
  --input - <<'EOF'
{
  "name": "Protect main",
  "target": "branch",
  "enforcement": "active",
  "conditions": {
    "ref_name": {
      "include": ["~DEFAULT_BRANCH"],
      "exclude": []
    }
  },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    {
      "type": "pull_request",
      "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false
      }
    },
    {
      "type": "required_status_checks",
      "parameters": {
        "strict_required_status_checks_policy": true,
        "do_not_enforce_on_create": false,
        "required_status_checks": [
          {
            "context": "Verify Workspace (Strict Mode)",
            "integration_id": 15368
          }
        ]
      }
    }
  ]
}
EOF
```

*(Note: `integration_id: 15368` is GitHub's official integration ID for GitHub Actions, binding the required status check exclusively to GitHub Actions runs rather than arbitrary third-party commit statuses.)*

---

## 8. Acceptance Criteria & Verification Plan

1. `.github/workflows/ci.yml` matches Section 6.4 verbatim and parses cleanly as valid YAML.
2. `AGENTS.md` documents `.github/workflows/ci.yml` under active workspace components / CI verification, and `docs/PROGRESS.md` records Issue #3 progress.
3. Local strict verification (`python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict`) passes all `19/19` checks with `0` warnings and `0` failures.
4. No files under `apps/todo_app/` are modified, zero secrets are referenced, and zero cloud deployment workflows are scaffolded.
5. After `workflows: write` is granted on installation `159933130` and the PR is opened, the remote **`Verify Workspace (Strict Mode)`** GitHub Actions check passes green on `feat/issue-3-we-need-ci`, and passes green again on `push` to `main` after Gate 3 merge.

---

## 9. Anti-Drift Amendment Log

| Date | Author Agent | Summary of Change | Breaking? (Gate 2 Re-Approval) |
| :--- | :--- | :--- | :--- |
| `2026-12-10` | `system-architect` | Initial CI/CD contract draft for Issue #3 (`.github/workflows/ci.yml`, `uv_harness` fix, `main` ruleset runbook, and GitHub App `workflows: write` prerequisite) | N/A |
