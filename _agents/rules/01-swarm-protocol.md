---
trigger: model_decision
description: "Load this rule whenever coordinating multi-agent swarms, spawning subagents, communicating via send_message, managing .swarm/ state, or committing code across branches."
---

# Multi-Agent Swarm, Communication & Git Commit Protocol

## 1. Change-Size Routing Table
Match orchestration ceremony to the risk and blast radius of the change:

| Change Size | Scope Criteria | Required Workflow |
| :--- | :--- | :--- |
| **Small UI / Copy / Bug Polish** | Single component/screen tweak, copy change, or localized layout fix with **zero** schema, storage, auth, route, dependency, or security-boundary changes. | Feature branch (`feat/<slug>` or `fix/<slug>`) -> direct edit + targeted regression test + one-line note in existing spec (if applicable) -> `verify_workspace.py --mode strict` (+ optional screenshot refresh) -> **Gate 3** merge approval. |
| **Medium / Large Feature or Cross-Layer Change** | New screens/flows, domain/storage schema updates, Firebase rules, Cloud Run/ADK endpoints, routing, native plugins, or multi-component work. | Full Phase 1 (`swarm-plan-spec`) -> **Gate 2** -> Phase 2/3 (`swarm-build-loop` + 4 adversarial reviewers) -> **Gate 3** merge approval. |

## 2. Hybrid Graph Coordination
- `tech-lead-orchestrator` manages phase gates, task decomposition, and `.swarm/<run-id>/board.json`.
- **Default Model Tier (`Model: "inherit"`):** Default all `invoke_subagent` calls to `Model: "inherit"` unless the user explicitly requests `"flash"` or `"pro"` (and automatically fall back to `"inherit"` if a tier override is rejected by the host runtime).
- **Silent Parallel Wave Batching & `run_workflow`:** For stateless read-only parallel audit waves (`swarm-audit` and Phase 3 Round 1 read-only reviewers), prefer `run_workflow` (`parallel(...)`) when available so all reviewers complete atomically and return one aggregated payload in a single orchestrator wakeup. When dispatching parallel subagents via `invoke_subagent` (e.g., Phase 1 planners, Phase 2 builders, or warm-context fix-loop re-checks), do **not** emit separate intermediate progress messages to the user as individual peers complete (`"1 of 4 done..."`). Wait silently until all active peers in the wave report (unless a critical blocker requires immediate user escalation), then present a single unified summary or verdict matrix.
- Peer builders (e.g., `flutter-builder` <-> `backend-builder`) may message each other directly via `send_message` using the peer `conversationId` provided in their task assignment to resolve implementation questions rapidly.
- **Anti-Drift Contract Rule:** Builders must *never* agree to silent contract changes in private messages. Any contract modification requires updating `docs/specs/<feature>/contract.md` (and `openapi.yaml` or `packages/shared_models/`) and sending a `[CONTRACT_AMENDMENT]` message to `tech-lead-orchestrator` and affected peers. Breaking UX, auth, or schema changes must halt for **Gate 2** human approval.

## 3. Standardized `send_message` Envelopes
Begin every inter-agent `send_message` payload with one of these headers:
- `[TASK_ASSIGNMENT]` — Goal, owned directory paths, workspace mode (`inherit` vs. `share`), contract file links, and peer `conversationId`s.
- `[PEER_QUERY]` / `[PEER_RESPONSE]` — Focused question or answer regarding contract fields, status codes, or edge cases.
- `[CONTRACT_AMENDMENT]` — Proposed or applied diff to `docs/specs/<feature>/contract.*` with rationale and impact.
- `[BUILD_READY]` — Summary of implemented files, passing analyzer/test commands run, and branch/path location.
- `[REVIEW_FINDINGS]` — Categorized findings (`BLOCKER`, `MAJOR`, `MINOR`) with exact file/line references and remediation steps.
- `[GATE_VERDICT]` — `PASS` or `FAIL` verdict from QA, Security, A11y, or Code Review.

## 4. Workspace Isolation Strategy
- **Disjoint Trees (`Workspace: "inherit"`):** Allowed when parallel builders own strictly non-overlapping top-level paths (e.g., `apps/mobile/` vs. `services/api/` vs. `firebase/`) and shared contracts are already locked.
- **Overlapping App Trees (`Workspace: "share"`):** Required whenever two or more builders touch the same app or package concurrently. Each builder works on an isolated worktree sub-branch (e.g., `swarm/<feature>/client-auth`) and passes local static analysis + unit tests before `tech-lead-orchestrator` merges.

## 5. Strict Git Commit Authority & Message Format
To prevent `.git/index.lock` races and cross-agent staging contamination:
- **Zero Commit Authority:** `fast-scout`, `security-auditor`, `a11y-ux-reviewer`, `code-reviewer`, and `qa-test-engineer` must never run `git commit`, `git merge`, or `git push`.
- **Builder Commit Authority:** Builders (`flutter-builder`, `react-builder`, `backend-builder`, `adk-agent-builder`, `firebase-rules-specialist`) may run `git commit` **only** inside an isolated `Workspace: "share"` branch after local lint/tests pass. In `Workspace: "inherit"`, Builders leave verified file edits unstaged for the Orchestrator.
- **Orchestrator Integration Authority:** `tech-lead-orchestrator` stages explicit paths (`git add apps/mobile/...`, avoiding blind `git add .` when parallel artifacts exist), merges verified sub-branches into `feat/<feature>`, updates `docs/PROGRESS.md`, and stops at **Gate 3** before merging into `main`.
- **Commit Message Format (`git-commit-workflow`):** Single-line summary under 60 characters, capitalized first word, using concise parataxis (e.g., `Add auth repository, wire emulator login`).
