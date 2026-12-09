---
name: kickoff-new-project
description: >-
  Initializes a fresh clone of the starter repository into an active project workspace.
  Use this skill whenever the user pitches a new app idea, asks to kick off or initialize
  the repository, or starts their first feature in an uninitialized clone where AGENTS.md
  is still in starter-template mode.
---

# Kickoff New Project (Phased, Just-in-Time Initialization)

This skill transitions a zero-code starter clone into an active, monorepo-ready workspace tailored to the user's immediate MVP goals—without scaffolding premature infrastructure or turning on idle MCP servers.

---

## Workflow Steps

### Step 1: Single-Turn Upfront Discovery & Gate 1 Proposal
Ensure local git tracking exists right away (if `.git/` is absent, run `git init -b main` before scaffolding so diffs and baseline commits work cleanly).

Review whatever the user already shared in their opening pitch, then use a **single upfront `ask_question` call** (skipping questions already answered in their prompt, max 3–4 crisp questions) to capture everything needed for **Gate 1** in one turn:
1. **App Goal, Display Name & Package Identity:** Confirm the human-facing **App Display Name** (e.g., `"Daily Habits"`), short hyphenated project/folder slug (e.g., `apps/mobile` + Dart package `daily_habits` + reverse-domain org `com.example` or custom), and 1–3 core MVP workflows—never leave placeholder names like `client_app` in native manifests or `config/dev.json`.
2. **Client Stack (Right Now):**
   - Flutter multi-platform (`apps/<slug>/`) — *recommended for iOS/Android/Desktop + Web*
   - React SPA with Vite + TypeScript (`apps/<slug>/`) — *recommended for fast web SPAs on Firebase Hosting*
   - React SSR/SEO with Next.js App Router + TypeScript (`apps/<slug>/`) — *recommended for SEO/SSR on Firebase App Hosting or Cloud Run*
   - Backend/Agent-only (no UI client yet)
3. **Persistence, Auth & Compute (Right Now vs. Deferred):**
   - **Local-only on-device persistence** *(first-class offline-first option: `shared_preferences` / versioned JSON behind a `LocalStorageService` + typed repositories, zero cloud/Firebase planned)*
   - Local in-memory / mock repositories first *(fastest UI iteration; defer backend/cloud setup)*
   - Firebase Local Emulator Suite (`firebase/`) for Auth, Firestore, and Storage
   - Cloud Run service (`services/<slug>/` — **always ask** whether this project should use **Dart**, **Python (`FastAPI`)**, or **Go (`chi`)**; never assume a default language)
   - Google ADK AI Agent (`agents/<slug>/` via `agents-cli`)
4. **Milestone 0 & Baseline Commit Preference:** Ask whether to launch the 10-theme `/dev/design-system` workbench (`design-system-workbench`) immediately after scaffolding, and whether to auto-commit the clean baseline scaffold on `main` once checks pass.

> **Principle:** Default to **local-first / emulator-first** prototyping. Encourage deferring live GCP/Firebase cloud project provisioning (`connect-cloud-env`) and CI/CD (`add-cicd-github-actions`) until the first local flow works.

---

### Step 2: Gate 1 Confirmation (Workspace & Stack Topology)
If the user already answered all topology choices in Step 1 (or their opening prompt), summarize the concrete **Gate 1 Plan** concisely and proceed once confirmed (avoid splitting discovery, product pitch, Gate 1, and baseline commit across 4 separate back-and-forth turns):
- **App Identity:** Display name (`"..."`), Dart/npm package name, org ID, and exact workspace-relative directories to scaffold now (e.g., `apps/mobile/` only, or `apps/mobile/` + `firebase/`).
- **Persistence Mode:** Local-only on-device, Local mocks, or Firebase Emulators / Cloud Run / ADK.
- **Deferred for Later:** Components recorded in `docs/PROGRESS.md` for future milestones (or explicitly marked omitted for strictly local-only apps).
- **MCP Servers to Enable:** Only the plugins matching the active stack (`dart-mcp`, `firebase-mcp`, and/or `cloud-run-mcp`).
- **Template Cleanup:** Rewriting root `AGENTS.md` and `README.md`, creating `docs/PROGRESS.md`, and deleting `TEMPLATE_PLAN.md`, `_agents/scripts/harness_sandbox.py`, and empty `scratch/`.

Ensure explicit user approval of this Gate 1 topology before mutating files in Step 3.

---

### Step 3: Verify Required Local Tooling (`check-dev-env`)
Read `_agents/skills/check-dev-env/SKILL.md` and run the diagnostic script **only** for the stacks approved at Gate 1:

```bash
# Example: Local-only Flutter app
python3 _agents/skills/check-dev-env/scripts/check_dev_env.py --flutter

# Example: Flutter + Firebase Emulators
python3 _agents/skills/check-dev-env/scripts/check_dev_env.py --flutter --firebase
```

- If a required binary (e.g., `flutter`, `node`, `uv`, `go`, `agents-cli`, or `java` for Firebase Emulators) is missing, surface the actionable install hint from `check_dev_env.py` and pause until resolved.
- Cloud authentication (`gcloud`, `firebase login`) is **non-blocking** when starting in local-only or emulator mode.

---

### Step 4: Delegate Scaffolding to Stack Skills
Read and execute **only** the `SKILL.md` runbooks corresponding to the approved Gate 1 components:

| Component Selected | Skill Runbook to Read & Execute | Target Directory |
| :--- | :--- | :--- |
| Flutter Client | `_agents/skills/add-client-flutter/SKILL.md` | `apps/<app_name>/` |
| React Client (Vite SPA or Next.js) | `_agents/skills/add-client-react/SKILL.md` | `apps/<app_name>/` |
| Firebase Auth / Firestore / Storage / Hosting | `_agents/skills/add-backend-firebase/SKILL.md` | `firebase/` |
| Cloud Run Backend (Python, Dart, or Go) | `_agents/skills/add-backend-cloud-run/SKILL.md` | `services/<service_name>/` |
| Google ADK Agent | `_agents/skills/add-backend-adk-agent/SKILL.md` | `agents/<agent_name>/` |

> **Important:** Keep all unused `_agents/skills/`, `_agents/rules/`, and `_agents/agents/` files intact! Dormant skills cost zero active MCP overhead and allow seamless expansion later.

---

### Step 5: Activate Only Needed MCP Plugins
Use `scripts/configure_plugins.py` to update `_agents/plugins.json` so only the relevant MCP servers run:

```bash
# Enable only the plugins matching the scaffolded stack:
# Available plugins: dart-mcp, firebase-mcp, cloud-run-mcp
python3 _agents/skills/kickoff-new-project/scripts/configure_plugins.py --enable dart-mcp firebase-mcp

# Verify active plugin configuration:
python3 _agents/skills/kickoff-new-project/scripts/configure_plugins.py --list
```

Mapping guide:
- **Flutter or Dart Cloud Run:** `dart-mcp` *(optional if `dart-mcp-server` is already enabled globally in your IDE, though enabling it keeps the repo self-contained on clean machines)*
- **Firebase (Auth, Firestore, Storage, Hosting, App Hosting, AI Logic):** `firebase-mcp`
- **Cloud Run Services or Cloud Run-hosted ADK Agents:** `cloud-run-mcp`
- **React-only with local mocks:** Leave all MCP plugins disabled (`--list` shows none enabled).

---

### Step 6: Initialize `docs/PROGRESS.md`, Rewrite `AGENTS.md` & `README.md`, and Remove Harness-Only Files
1. **Create `docs/PROGRESS.md`:**
   - Read `_agents/skills/kickoff-new-project/resources/PROGRESS.template.md`.
   - Populate `{{PROJECT_NAME}}`, the initial milestone entry, the planned first feature spec (`docs/specs/<first-feature>/`), and any **Deferred Stack Additions** discussed in Step 1.
2. **Rewrite Root `AGENTS.md`:**
   - Read `_agents/skills/kickoff-new-project/resources/AGENTS_INITIALIZED.template.md`.
   - Replace all `{{...}}` placeholders with accurate project details, active directories, local run commands, verification commands, and enabled MCP plugins.
3. **Rewrite Root `README.md`:**
   - Replace the base starter-harness `README.md` with a concise project README documenting the new app's display name, overview, directory layout, local run commands, and verification commands.
4. **Delete Harness-Only Files & Empty `scratch/`:**
   - Once `AGENTS.md`, `README.md`, and `docs/PROGRESS.md` are written and verified, remove the harness-only blueprint, sandbox runner, and empty `scratch/` directory (`rm -f TEMPLATE_PLAN.md _agents/scripts/harness_sandbox.py && rmdir scratch 2>/dev/null || true`—never `rm -rf`).

---

## Completion Checklist & Next Step Handoff
Before concluding kickoff:
- [ ] All scaffolded apps/services pass their baseline analyzer and unit/widget test checks.
- [ ] `_agents/plugins.json` activates only the MCP plugins needed by the current stack.
- [ ] `docs/PROGRESS.md`, root `AGENTS.md`, and root `README.md` are populated with workspace-relative paths (zero machine-specific absolute paths or starter-harness boilerplate).
- [ ] `TEMPLATE_PLAN.md`, `_agents/scripts/harness_sandbox.py`, and empty `scratch/` are removed.

Present a concise summary of the initialized workspace and offer to:
1. Commit the baseline project scaffold on `main` (or `chore/init-workspace`) via `git-commit-workflow`,
2. Launch **`design-system-workbench` (Milestone 0)** whenever a Flutter or React client is active—brainstorming 10 switchable themes, building the core component catalog, and previewing them live at `/dev/design-system` before locking `docs/design-system.md`, and
3. Launch **`swarm-plan-spec`** to design the UX and data/API contract for the first MVP feature in `docs/specs/<feature>/`.
