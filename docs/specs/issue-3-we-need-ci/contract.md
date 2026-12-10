# System & CI/CD Contract: `GitHub Actions Flutter CI (Issue #3)`

- **Feature Slug:** `issue-3-we-need-ci`
- **Target Branch:** `feat/issue-3-we-need-ci`
- **Status:** `Locked (Gate 2 — Amended per PR #4 Review)`
- **Impacted Components:** `.github/workflows/ci.yml`, `AGENTS.md`, `README.md`, `docs/PROGRESS.md` *(zero runtime changes under `apps/todo_app/`; `packages/`, `services/`, `agents/`, and `firebase/` remain `N/A`)*
- **Companion UX Spec:** `N/A — CI/CD Infrastructure Only`
- **Companion Schema:** `N/A — CI/CD Infrastructure Only`

---

## 1. Architecture & Boundary Decision Record (ADR)

### 1.1 Gate 1 + Gate 2 Topology Decision
Issue #3 ("We need CI!") and the PR #4 review feedback establish a focused, conventional Flutter CI workflow on GitHub Actions:

1. **Active Workflow Target — Conventional Flutter CI Only (`.github/workflows/ci.yml`):**
   - Run standard Dart and Flutter verification steps directly inside `apps/todo_app/` using official GitHub Actions (`actions/checkout@v4` and `subosito/flutter-action@v2` with `channel: stable` and `cache: true`).
   - Keep `.github/workflows/ci.yml` minimal, readable, and strictly scoped to the active Flutter stack: **zero** Firebase, Node, Python, `uv`, Go, Playwright, or internal harness script orchestration in the workflow.
   - Local agent/workspace checks (`verify_workspace.py --mode strict`) remain available for local developer and swarm workflows; if Firebase, Cloud Run, or other stacks are added later, their CI steps will be added explicitly as part of those future features.
2. **Explicitly Omitted Deployment Targets (`N/A`):**
   - No cloud deployment workflows, no Workload Identity Federation, no `id-token: write`, and zero repository secrets.

### 1.2 Compute & Persistence Split
- **Local-Only Client (`apps/todo_app/`):** Unchanged. Multi-platform Flutter 3.50+ / Dart 3.14+ (`environment: sdk: ^3.14.0`) Todo application using on-device `SharedPreferencesAsync` persistence.
- **Firebase / Cloud Run / ADK:** `N/A — Strictly Local-Only Architecture`.

---

## 2. Authentication, Authorization, Supply-Chain Security & Trust Boundary

- **Required Client Headers / Identity / On-Device Storage:** `N/A — CI/CD Infrastructure Only`.
- **GitHub Actions Security Controls:**
  1. **Least-Privilege Token:** Top-level `permissions: { contents: read }` with `persist-credentials: false` on `actions/checkout@v4`; zero write permissions and zero `${{ secrets.* }}` references.
  2. **Fork-Safe Triggers:** Strictly `pull_request` (`branches: [main]`), `push` (`branches: [main]`), and `workflow_dispatch`; zero `pull_request_target`.
  3. **Zero Script Injection:** Zero `${{ ... }}` interpolation inside any `run:` block.
  4. **Bounded Concurrency & Timeouts:** `timeout-minutes: 15`; PR-only `cancel-in-progress` concurrency (`main` push builds are never canceled).
  5. **Pinned Official Actions:** `actions/checkout@v4` and `subosito/flutter-action@v2`.

---

## 3A–5. Cloud Firestore, Local Persistence, HTTP API & ADK Contracts

`N/A — CI/CD Infrastructure Only.` Existing `apps/todo_app/` persistence contract in [`docs/specs/issue-1-create-new-flutter-application/contract.md`](../issue-1-create-new-flutter-application/contract.md) is unchanged.

---

## 6. GitHub Actions Workflow Contract (`.github/workflows/ci.yml`)

| Property | Contract Value |
| :--- | :--- |
| **Workflow `name`** | `Flutter CI` |
| **Job ID / Required Check `name`** | `verify` / **`Flutter CI`** |
| **Triggers** | `pull_request` (`branches: [main]`), `push` (`branches: [main]`), `workflow_dispatch` |
| **Runner & Timeout** | `ubuntu-latest`, `timeout-minutes: 15` |
| **Working Directory** | `apps/todo_app` |
| **Steps** | 1. `actions/checkout@v4` (`persist-credentials: false`)<br>2. `subosito/flutter-action@v2` (`channel: stable`, `cache: true`)<br>3. `flutter pub get`<br>4. `dart format --output=none --set-exit-if-changed .`<br>5. `flutter analyze --fatal-warnings`<br>6. `flutter test`<br>7. `flutter build web --no-pub` |

---

## 7. Branch Protection & Required Status Check Contract (`main`)

Enforcing **`Flutter CI`** as a mandatory PR merge gate on `main` is configured in GitHub Repository Settings (requires repository admin authority; `redbrogdon-antigravity[bot]` intentionally lacks `administration: write`):

### 7.1 One-Minute GitHub UI Runbook (Repository Ruleset)
1. Merge the Issue #3 PR into `main` and confirm **Actions -> Flutter CI** registers the check **`Flutter CI`**.
2. Open **`https://github.com/redbrogdon/harness_test4/settings/rules`** -> **New ruleset -> New branch ruleset**.
3. Set Name: `Protect main`, Enforcement: `Active`, Target: **Include default branch** (`main`).
4. Enable **Restrict deletions**, **Block force pushes**, **Require a pull request before merging**, and **Require status checks to pass** -> **Add checks** -> select **`Flutter CI`** (`GitHub Actions`).
5. Click **Create**.

### 7.2 Optional One-Command `gh api` Equivalent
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
            "context": "Flutter CI",
            "integration_id": 15368
          }
        ]
      }
    }
  ]
}
EOF
```

---

## 8. Anti-Drift Amendment Log

| Date | Author Agent | Summary of Change | Breaking? (Gate 2 Re-Approval) |
| :--- | :--- | :--- | :--- |
| `2026-12-10` | `system-architect` | Initial polyglot CI contract draft for Issue #3 | N/A |
| `2026-12-10` | `tech-lead-orchestrator` | Simplified `.github/workflows/ci.yml` per PR #4 maintainer feedback to a conventional Flutter-only workflow (`Flutter CI`: `pub get`, `dart format`, `flutter analyze --fatal-warnings`, `flutter test`, `flutter build web --no-pub`) with zero Firebase, Node, Python, Go, or harness-script references | Approved directly via PR #4 maintainer review |
