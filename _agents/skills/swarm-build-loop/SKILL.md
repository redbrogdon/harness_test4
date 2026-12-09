---
name: swarm-build-loop
description: >-
  Orchestrates Phase 2 (Parallel Stack Builders) and Phase 3 (Adversarial QA, Security,
  Accessibility, and Code Craftsmanship Verification) against a Gate 2-approved feature
  contract. Manages feat/<slug> git branching, .swarm/<run-id>/board.json locks,
  inherit vs. share worktrees, [CONTRACT_AMENDMENT] anti-drift rules, iterative fix
  loops until zero BLOCKER/MAJOR findings remain, and halts at Gate 3 before merging to main.
---

# Swarm Mode 2: Parallel Build & Adversarial Verify Loop (`swarm-build-loop`)

This skill drives an approved feature specification from **locked contract** to **merge-ready feature branch** (`feat/<feature-slug>`) by coordinating parallel domain builders and iterating autonomously with adversarial reviewers until every quality, security, accessibility, and craftsmanship gate is green—halting at **Gate 3** for human sign-off before merging into `main`.

## Prerequisites & Guardrails

1. Read `_agents/rules/00-core-guardrails.md`, `_agents/rules/01-swarm-protocol.md`, and `_agents/rules/02-code-craftsmanship.md`.
2. Check the **Change-Size Routing Table** in `_agents/rules/01-swarm-protocol.md`: for **Small UI / Copy / Bug Polish** (single component/screen, zero schema/storage/auth/route/security-boundary changes), use the lightweight fast-path (branch -> direct edit + targeted regression test + one-line spec note -> `verify_workspace.py --mode strict` + optional screenshot refresh -> Gate 3) instead of spinning up a full 4-reviewer swarm.
3. For medium/large features, verify `docs/specs/<feature-slug>/ux.md` and `docs/specs/<feature-slug>/contract.md` exist and have **Gate 2** user approval. (For small single-component features where the user explicitly skips full `swarm-plan-spec`, author a lightweight inline `contract.md` and confirm scope with the user first.)

---

## Step-by-Step Orchestration Procedure

### Step 1: Feature Branch & Ephemeral Blackboard Setup
1. Create or switch to the integration branch `feat/<feature-slug>` from a clean `main` baseline.
2. Generate a timestamped `<run-id>` (e.g., `20261104-habit-streaks`) and initialize `.swarm/<run-id>/board.json` conforming to `_agents/skills/swarm-build-loop/resources/board_schema.json` (remember `.swarm/` is gitignored).
3. Stage and commit any uncommitted Gate 2 spec files (`docs/specs/<feature-slug>/...`) onto `feat/<feature-slug>` via `_agents/skills/git-commit-workflow/SKILL.md` before spawning parallel builders so worktrees branch from identical contract truth.
4. If `packages/shared_models/` is used by both Flutter and Dart Cloud Run, have `system-architect` (or a single pre-phase builder task) finalize and commit `packages/shared_models/` **before** launching parallel client + backend builders.

### Step 2: Workspace Mode & Model Tier Selection
Map each DAG task in `.swarm/<run-id>/board.json` to the right specialist, model tier (defaulting to `"inherit"` across all personas; treat `"pro"` as an optional override only when explicitly requested and supported), and isolation mode:

| Specialist Agent | Default `Model` Tier | Owned Path Scope | `Workspace` Mode Rule |
| :--- | :--- | :--- | :--- |
| `flutter-builder` | `"inherit"` | `apps/<flutter-app>/` *(plus `docs/design-system.md` when adding catalog primitives)* | `"inherit"` if sole writer to `apps/<flutter-app>/`; `"share"` if multiple tasks touch `apps/<flutter-app>/` concurrently |
| `react-builder` | `"inherit"` | `apps/<react-app>/` *(plus `docs/design-system.md` when adding catalog primitives)* | `"inherit"` if sole writer to `apps/<react-app>/`; `"share"` if concurrent writers touch `apps/<react-app>/` |
| `backend-builder` | `"inherit"` | `services/<service-name>/` | `"inherit"` if sole writer to `services/<service-name>/`; `"share"` if concurrent writers touch same service |
| `adk-agent-builder` | `"inherit"` | `agents/<agent-name>/` | `"inherit"` if sole writer to `agents/<agent-name>/`; `"share"` if concurrent writers touch same agent |
| `firebase-rules-specialist` | `"inherit"` *(optional `"pro"`)* | `firebase/` | `"inherit"` if sole writer to `firebase/`; `"share"` if concurrent tasks touch `firebase/` |

### Step 3: Parallel Phase 2 Dispatch & Peer Wiring
1. Launch all independent Phase 2 builders concurrently in a single `invoke_subagent` call with explicit `[TASK_ASSIGNMENT]` prompts specifying:
   - Exact owned directory paths (and forbidden directories).
   - `Workspace` mode (`"inherit"` = leave verified changes unstaged; `"share"` = commit to `swarm/<feature-slug>/<task-slug>` only after local formatter, linter, and unit tests pass).
   - Links to `docs/specs/<feature-slug>/ux.md` and `docs/specs/<feature-slug>/contract.md` (`openapi.yaml` / `packages/shared_models/`).
2. Record returned `conversationId`s in `.swarm/<run-id>/board.json` and immediately send a brief peer-directory `send_message` to active builders sharing peer `conversationId`s so client and backend/rules builders can exchange direct `[PEER_QUERY]` / `[PEER_RESPONSE]` clarifications.

### Step 4: Anti-Drift Contract Enforcement (`[CONTRACT_AMENDMENT]`)
While builders execute:
- Builders may **never** agree to private, undocumented payload or schema changes.
- If a `[CONTRACT_AMENDMENT]` arrives:
  - **Breaking Change** (alters user-visible UX flows, weakens auth/security boundaries, or changes core domain scope): Pause affected builders and escalate to the user for **Gate 2** re-approval.
  - **Non-Breaking Refinement** (e.g., adding an optional error detail field or composite index): Ensure `docs/specs/<feature-slug>/contract.md` (and `openapi.yaml` / `packages/shared_models/`) is updated first, then broadcast `[CONTRACT_AMENDMENT]` via `send_message` to all affected builders and QA.

### Step 5: Pre-Verification Branch Integration (If `Workspace: "share"` Was Used)
Once all Phase 2 builders report `[BUILD_READY]`:
- If builders ran in `Workspace: "share"`, merge their passing `swarm/<feature-slug>/<task-slug>` sub-branches into `feat/<feature-slug>` in dependency order.
- If builders ran in `Workspace: "inherit"`, verify `git status` shows edits strictly confined to declared owned directories.

### Step 6: Phase 3 Parallel Adversarial Verification Loop
Before dispatching LLM reviewers, ensure mechanical checks (`verify_workspace.py --mode strict`—including `flutter-craft` and `specs-hygiene`) have already caught deterministic issues (formatting, analyzer warnings, nested ternaries, `_build*()` helpers, stray hex colors, domain UI imports, or locked-spec `TBD`s).

For the three strictly read-only reviewers (`security-auditor`, `a11y-ux-reviewer`, `code-reviewer`) in Round 1, prefer **`run_workflow` (`parallel(...)`)** when available so all read-only reviews execute concurrently and return a single aggregated payload in one orchestrator wakeup (eliminating multi-wakeup placeholder turns). Run `qa-test-engineer` via `invoke_subagent` (since QA may write regression tests under `apps/*/test/**` and execute `verify-codebase`), or fall back to concurrent `invoke_subagent` calls for all four when `run_workflow` is unavailable or warm `conversationId` follow-ups are needed:
1. **`qa-test-engineer` (`Model: "inherit"`):** Runs `_agents/skills/verify-codebase/SKILL.md` (format check, hard zero-warning static analysis `--fatal-warnings` / `--max-warnings=0`, unit/widget/component/API/rules/eval suites; may use `--skip-web-build` mid-loop, but must run full `--mode strict` for final Gate 3 sign-off) and adds missing cross-layer integration or regression tests.
2. **`security-auditor` (`Model: "inherit"`, optional `"pro"` override if requested & supported):** Red-teams `firebase/*.rules` (`hasOnly`, default-deny, immutability, bounded `list`), JWT + App Check middleware, IDOR, ADK `ToolContext` auth, Secret Manager bindings, local-storage deserialization/size bounds, and secret leaks.
3. **`a11y-ux-reviewer` (`Model: "inherit"`):** Audits WCAG 2.1 AA compliance (`Semantics`/ARIA, inner `ExcludeSemantics` inside `InkWell.child`, `48x48dp`/`44x44px` targets, `4.5:1`/`3:1` contrast in light/dark themes, keyboard focus, `200%` text scaling, horizontal tile-row height uniformity) and all 5 UX states against `ux.md`. *(Skip only if zero client UI files exist in the feature).*
4. **`code-reviewer` (`Model: "inherit"`):** Audits `_agents/rules/02-code-craftsmanship.md` (guard clauses, shallow single-purpose functions & `build()` methods, explicit types, named params for >2 args/booleans, mandatory public doc comments, "why" inline comments, zero dead code, route-scoped modal safety, MVVM/layer boundaries).

#### Silent Batching & Autonomous Remediation Cycle
While parallel reviewers are executing, **do not post per-auditor status chatter to the user** (`"1 of 4 done..."`, `"2 of 4 done..."`). Wait silently until all active reviewers in the wave finish (unless a critical blocker requires immediate user input), then aggregate all `[REVIEW_FINDINGS]` and `[GATE_VERDICT]` messages into `.swarm/<run-id>/findings.md`:
- If **any** `BLOCKER` or `MAJOR` finding exists (or `verify-codebase` fails):
  1. Forward the deduplicated `[REVIEW_FINDINGS]` items via `send_message` to the owning builder's existing `conversationId` (reusing warm subagent context rather than spawning duplicates).
  2. Wait for `[BUILD_READY]`, re-run the affected reviewer(s) and `qa-test-engineer`, and repeat (cap at **3 autonomous fix iterations** before escalating persistent blockers to the user).
- Exit the loop **only** when `qa-test-engineer`, `security-auditor`, `a11y-ux-reviewer` (when UI is in scope), and `code-reviewer` all report `[GATE_VERDICT] PASS` with **zero `BLOCKER` or `MAJOR` findings**.

### Step 7: Atomic Commits, Visual Preview, Progress Ledger & HARD STOP at Gate 3
1. Update `.swarm/<run-id>/board.json` marking `"phase": "completed"` and all finished `verify-*` task statuses as `"completed"` alongside `"gates"`. Update `docs/PROGRESS.md` marking `<feature-slug>` as `Verified on feat/<feature-slug> (Awaiting Gate 3 Merge)` and updating `docs/specs/<feature-slug>/` status headers.
2. **Optional Gate 3 Visual Screenshot Preview (UI Features):** When a feature changes visible Flutter UI layouts and live browser/device preview is unavailable, render `2x` DPR screenshots of key Light/Dark screens into the conversation artifact directory using `test/helpers/screenshot_harness.dart` (`captureWidgetScreenshot`) and embed them in a Gate 3 visual preview artifact so subtle alignment or hierarchy issues can be spotted before merge.
3. Stage verified paths explicitly (`git add apps/... services/... firebase/... docs/...`—never blind `git add .` that could sweep stray files) and create clean, atomic commits on `feat/<feature-slug>` following `_agents/skills/git-commit-workflow/SKILL.md`.
4. Clean up any merged temporary `swarm/<feature-slug>/*` local sub-branches if created.
5. **HARD STOP at Human Gate 3:** Do **NOT** merge `feat/<feature-slug>` into `main`, run `git push`, or deploy to cloud environments without explicit user approval. Present:
   - Verification Verdict Matrix (`QA`, `Security`, `A11y/UX`, `Code Craftsmanship` + test/analyzer counts).
   - Optional visual screenshot gallery link (when captured in Step 7.2).
   - `git log main..feat/<feature-slug> --oneline` and changed-files summary.
   - Any optional `MINOR` polish notes logged in `.swarm/<run-id>/findings.md`.
   - Prompt the user to approve merging `feat/<feature-slug>` into `main` (and remind them that any subsequent `git push` or cloud deploy remains protected by **Gate 4**).
