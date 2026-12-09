# Workspace Agent Contract (`AGENTS.md`)

## Current Status: Uninitialized Agentic Workspace Harness (`harness`)

This workspace is a fresh clone of the **Agentic Workspace Harness (`harness`)**. By design, it starts with **zero application code**—only agent profiles, swarm workflows, stack scaffolding skills, craftsmanship rules, portable permissions, safety hooks, and toggleable MCP configurations under `_agents/`.

---

## First-Run Instructions for Agents

1. **When the user pitches an app idea or asks to initialize the project:**
   - Immediately read and execute `_agents/skills/kickoff-new-project/SKILL.md`.
   - Follow a **phased, just-in-time** approach: interview the user briefly, scaffold *only* the components needed right now into monorepo-ready subdirectories (`apps/<name>/`, `services/<name>/`, `agents/<name>/`, `packages/<name>/`, `firebase/`), enable only the relevant MCP plugins in `_agents/plugins.json`, initialize `docs/PROGRESS.md`, rewrite this `AGENTS.md` file with the active project's architecture and commands, and delete `TEMPLATE_PLAN.md` + `_agents/scripts/harness_sandbox.py` once confirmed.

2. **When modifying or extending the base `harness` repository itself:**
   - Consult `TEMPLATE_PLAN.md` before changing customization layouts, rules, skills, permissions, or agent personas.
   - Use the gitignored `scratch/` sandbox runner (`python3 _agents/scripts/harness_sandbox.py init <name>` for interactive prompt/skill dogfooding, `smoke` for automated Dart/Flutter Pub Workspace + opt-in `--firebase`/`--react`/`--python`/`--go`/`--all` strict verification, `retro <name>`, and `clean`) to test harness changes without polluting the root repo.
   - When harvesting feedback or `_agents/` improvements from a real project clone (or `scratch/<name>/`) back into `harness`, read and execute `_agents/skills/template-retro/SKILL.md`.

---

## Core Workspace Topology Conventions

Even for single-component prototypes, always scaffold into dedicated subdirectories so future clients, backends, or AI agents can be added with zero file-moving refactors:

- `apps/<app-name>/` — Client applications (Flutter multi-platform or React via Vite SPA / Next.js).
- `packages/<pkg-name>/` — Shared libraries (e.g., pure-Dart `shared_models` shared by Flutter + Dart Cloud Run).
- `services/<service-name>/` — Cloud Run services (Python/FastAPI, Dart/`shelf`/`dart_frog`, or Go/`chi`).
- `agents/<agent-name>/` — Google ADK agents built and deployed via `agents-cli` (Vertex AI Agent Engine or Cloud Run).
- `firebase/` — Firestore/Storage security rules, indexes, and Local Emulator Suite configuration.
- `docs/specs/<feature>/` — Committed UX specs (`ux.md`), data/API contracts (`contract.md`, `openapi.yaml`), and ADRs.
- `docs/PROGRESS.md` — Committed milestone and feature ledger across sessions.
- `.swarm/` — Gitignored active swarm run boards, directory locks, and handoff state.
- `scratch/` — Gitignored local sandboxes (`harness` repo only) managed via `_agents/scripts/harness_sandbox.py`.

---

## Available Orchestration & Swarm Modes

- **Plan & Spec (`swarm-plan-spec`):** Runs discovery, UX design, and system/contract architecture in `docs/specs/<feature>/`, then **halts at Gate 2 for human review**.
- **Build Loop (`swarm-build-loop`):** Dispatches parallel stack builders against a locked contract and iterates autonomously with QA, Security, A11y, and Code Review until green, then **halts at Gate 3 before merging to `main`**.
- **Audit Swarm (`swarm-audit`):** Runs parallel read-only Security, Accessibility, Code Craftsmanship, and QA reviews.
- **GitHub Issue Factory (`github-issue-factory`):** Polls trust-gated GitHub issues & open PR feedback via `issue_queue.py` (with optional GitHub App bot auth), runs Two-Step Gate 2 spec review or fast-path polish in isolated worktrees, updates threads, and opens strict-verified PRs.
- **Workspace Precedence:** Inside `harness` workspaces, prefer this repo's 13 swarm personas (e.g., `firebase-rules-specialist`, `a11y-ux-reviewer`) over overlapping machine-global plugin subagents (`firestore-rules-author`, `flutter_a11y_agent`) so permission boundaries and `.swarm/` handoffs stay unified.
