# Workspace Agent Contract (`AGENTS.md`) — {{PROJECT_NAME}}

## 1. Project Overview
{{PROJECT_SUMMARY}}

---

## 2. Active Workspace Architecture & Components

All components live in dedicated subdirectories so new clients, services, shared packages, or AI agents can be added without moving existing files:

{{ACTIVE_COMPONENTS}}

### Enabled MCP Plugins (`_agents/plugins.json`)
{{ACTIVE_MCP_PLUGINS}}

---

## 3. Local Development & Verification Commands

### Running Locally (Emulator-First)
{{LOCAL_DEV_COMMANDS}}

### Static Analysis, Formatting & Tests (`verify-codebase`)
{{VERIFY_COMMANDS}}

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
