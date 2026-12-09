---
name: swarm-plan-spec
description: >-
  Orchestrates Phase 1 Discovery and Specification using fast-scout, product-ux-designer,
  and system-architect to author committed UX flows (docs/specs/<feature>/ux.md) and
  typed API/Firestore contracts (docs/specs/<feature>/contract.md), then halts at Human
  Gate 2 for user review before any feature code is written. Use when planning a new
  feature, redesigning a workflow, or locking cross-stack contracts before parallel build.
---

# Swarm Mode 1: Plan & Spec (`swarm-plan-spec`)

This skill executes **Phase 1 (Discovery & Contract Lock)** of the Agent Graph. It produces complete, cross-aligned UX and system/API contract specifications under `docs/specs/<feature-slug>/` and **halts strictly at Gate 2** for human approval before any application, backend, or security-rule implementation begins.

## Prerequisites & Rules

1. Read `_agents/rules/00-core-guardrails.md` and `_agents/rules/01-swarm-protocol.md` before spawning subagents.
2. If the repository is still uninitialized (no `apps/`, `services/`, `agents/`, or `firebase/` directories exist yet), run `_agents/skills/kickoff-new-project/SKILL.md` (**Gate 1**) first so the target stack topology is confirmed.
3. Select a concise, lowercase, hyphenated `<feature-slug>` (e.g., `habit-streaks`, `team-billing`, `voice-journal`).

---

## Step-by-Step Orchestration Procedure

### Step 1: Fast Codebase Reconnaissance (`fast-scout`)
Spawn `fast-scout` via `invoke_subagent` with `Model: "inherit"` (optional `"flash"` override if explicitly requested and supported) and `Workspace: "inherit"` to gather a compact snapshot of the existing workspace without polluting orchestrator context:
- Active directories (`apps/*`, `packages/*`, `services/*`, `agents/*`, `firebase/`), `AGENTS.md`, and `docs/PROGRESS.md`.
- Existing routes, domain models, Firestore collections/rules, and prior specs in `docs/specs/`.
- Any ambiguous product requirements that require a quick user clarification (use `ask_question` if genuine product trade-offs exist before drafting specs).

### Step 2: Parallel Specialist Dispatch (`product-ux-designer` + `system-architect`)
Before launching specialists, prepare a concise **Orchestrator Seed Brief** (feature slug, impacted directories, active persistence mode, core entity names, and key user constraints) and include it identically in both initial `[TASK_ASSIGNMENT]` prompts so neither specialist stalls guessing baseline names.

Invoke both planning specialists concurrently via `invoke_subagent` (`Model: "inherit"`, `Workspace: "inherit"`—and batch their completions silently until both report):

1. **`product-ux-designer` (`Model: "inherit"`):**
   - **Assigned Output:** `docs/specs/<feature-slug>/ux.md` structured from `_agents/skills/swarm-plan-spec/resources/ux_template.md`.
   - **Mandate:** Define user stories, route/navigation flows, all 5 screen states (loading, empty, populated, validation/network error, offline), responsive breakpoints (`<600px`, `600-839px`, `>=840px`), light/dark design tokens, and WCAG 2.1 AA accessibility semantics (`48x48dp` / `44x44px` targets, contrast, focus order).
2. **`system-architect` (`Model: "inherit"`, optional `"pro"` override if requested & supported):**
   - **Assigned Output:** `docs/specs/<feature-slug>/contract.md` structured from `_agents/skills/swarm-plan-spec/resources/contract_template.md` (plus `docs/specs/<feature-slug>/openapi.yaml` when Python/Go Cloud Run or React is in scope, or contract notes for `packages/shared_models/` when Flutter pairs with Dart Cloud Run).
   - **Mandate:** Apply the Local-Only On-Device vs. Firebase Client Essentials vs. Cloud Run vs. ADK Agent Engine rubric, specify auth/App Check headers (or local trust boundaries), Firestore paths/types/bounds/immutability/indexes (`get`/`list`/`create`/`update`/`delete` matrix) or versioned on-device JSON envelope invariants, REST/SSE schemas, ADK tool/state prefixes, and local emulator configuration.
   - **Gate 1 Check:** If `system-architect` recommends adding a brand-new top-level service, client, or ADK agent directory not yet in the workspace, flag it explicitly for **Gate 1 + Gate 2** confirmation.

### Step 3: Proposer-First Cross-Pollination & Single `[BUILD_READY]` Rule (`send_message`)
Immediately after `invoke_subagent` returns both `conversationId`s, send a peer-wiring `send_message` assigning a deterministic **proposer/reviewer handshake** so the two specialists never deadlock waiting on each other:
1. **`system-architect` (Proposer):** Drafts initial schema keys, route params, bounds, and error codes first, then sends a concise `[PEER_QUERY]` summary to `product-ux-designer`.
2. **`product-ux-designer` (Reviewer & UX Proposer):** Replies with `[PEER_RESPONSE]` confirming every UI state, filter, sort order, validation message, and route matches—or requesting concrete contract adjustments.
3. **Final Writes Before `[BUILD_READY]`:** Both specialists apply any agreed edits to their respective spec files and emit `[BUILD_READY]` **at most once, strictly after peer alignment and all final file writes complete** (never mutate spec files again after sending `[BUILD_READY]`).

### Step 4: Spec Verification & Consistency Check
Once both specialists reply with `[BUILD_READY]`:
1. Read `docs/specs/<feature-slug>/ux.md` and `docs/specs/<feature-slug>/contract.md` (and `openapi.yaml` if generated).
2. Verify zero placeholder `TBD` gaps remain, cross-check field names and route paths between both files, and record the spec status in `docs/PROGRESS.md` as `Spec Ready (Awaiting Gate 2)`.

### Step 5: HARD STOP at Human Gate 2
**Do NOT spawn any Phase 2 builders (`flutter-builder`, `react-builder`, `backend-builder`, `adk-agent-builder`, `firebase-rules-specialist`) or write application code in this turn.**

Present a concise **Gate 2 Review Summary** to the user containing:
1. Clickable links to `docs/specs/<feature-slug>/ux.md` and `docs/specs/<feature-slug>/contract.md` (plus `openapi.yaml` if created).
2. High-level summary of key UX flows, Firestore/API boundary choices, and which builders will run in Phase 2.
3. Any explicit product or architectural trade-offs requiring user confirmation.
4. Prompt the user: *"Please review the UX and Contract specs above. Reply to approve (or request adjustments) and launch `swarm-build-loop`."*
