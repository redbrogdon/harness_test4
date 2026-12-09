---
trigger: always_on
---

# Core Workspace & Operational Guardrails

## 1. Subdirectory Topology (Monorepo-Ready from Day 1)
Never scaffold application code flat at the repository root. Place every component in its dedicated top-level folder so new clients, backends, or AI agents can be added without refactoring paths:
- `apps/<name>/` — Client applications (Flutter or React).
- `packages/<name>/` — Shared pure-Dart or shared schema packages.
- `services/<name>/` — Cloud Run serverless backends (Python, Dart, or Go).
- `agents/<name>/` — Google ADK agents managed with `agents-cli`.
- `firebase/` — Security rules (`firestore.rules`, `storage.rules`), indexes, and emulator configs.
- `docs/specs/<feature>/` — Committed UX specs (`ux.md`), API/schema contracts (`contract.md`, `openapi.yaml`), and ADRs.
- `docs/PROGRESS.md` — Committed milestone ledger updated as features complete.

## 2. Local-First & Secret Hygiene
- Default to **Firebase Local Emulator Suite** and local service processes during development before provisioning or targeting live cloud environments.
- Never commit secrets, API keys, `.env` files, or GCP service-account JSON keys. Production secrets belong in **Google Cloud Secret Manager**; CI/CD uses **Workload Identity Federation**.

## 3. Human Review Gates
Respect the four human review checkpoints:
- **Gate 1 (Topology):** Confirm stack choices and single-project vs. `dev`+`prod` cloud layout before scaffolding or provisioning.
- **Gate 2 (Contract):** Obtain user sign-off on `docs/specs/<feature>/` before launching parallel feature builders (and escalate any breaking contract amendments).
- **Gate 3 (Pre-Merge):** Present verification verdicts and diff summary on `feat/<slug>` before merging into `main`.
- **Gate 4 (External/Destructive):** Never bypass UI confirmation for `git push`, `gh pr merge`, cloud deploys, IAM/secret mutations, or destructive git/filesystem commands.

## 4. Portable Project-Wide & Per-Agent Permissions (`_agents/permissions.json`)
- `_agents/hooks.json` and `_agents/scripts/pre_tool_guard.py` enforce `_agents/permissions.json` across every repository clone:
  - **Project-Wide:** Auto-allows local inner-loop checks/tests/emulators, blocks access to `.env` and service-account secret files, prompts on package installs/network calls, and enforces `force_ask` on Gate 3 (`main` merges), Gate 4 (deploys/pushes/destructive ops), and edits to permission/hook configs.
  - **Per-Agent:** Restricts each of the 13 personas to its owned file paths, stack command profile, and git-commit authority—hard-denying out-of-scope actions in background swarms (`deny`) while prompting for approval in solo 1-on-1 Main Agent sessions (`force_ask`), and unconditionally blocking mutations from read-only reviewer/scout personas.
