# Agentic Workspace Harness (`harness`)

A **self-contained, zero-application-code workspace harness** for building modern client apps (**Flutter** or **React**) backed by **Firebase** and **Google Cloud Serverless / AI** (**Cloud Run** and **Vertex AI Agent Engine / ADK**).

Instead of shipping stale boilerplate code you have to rip out, `harness` ships a **13-persona Agent Graph**, **composable scaffolding skills**, **4-layer code craftsmanship enforcement**, **portable role permissions**, **on-demand MCP plugins**, and **hard human-in-the-loop safety gates**.

---

## SDK & Tooling Prerequisites

This harness tracks the **latest stable SDKs** and verifies only the tools needed for the stacks you activate (`_agents/skills/check-dev-env/SKILL.md`):

- **Flutter & Dart (for Flutter clients & Dart Cloud Run):** Latest stable **Flutter (`3.50+`, standalone `material_ui`)** and **Dart (`3.14+`, primary constructors & Dart Pub Workspaces)** — run `flutter upgrade` to stay current.
- **Other Optional Stacks (Installed Just-in-Time):** Node.js/npm (React & Firebase CLI), Python/`uv` (Cloud Run FastAPI & Google ADK via [`agents-cli`](https://google.github.io/agents-cli/guide/getting-started/)), Go `1.22+` (Go Cloud Run), and Java (Firebase Local Emulator Suite).

---

## Quick Start (Starting a New Project)

### Option A: Clone From GitHub (Recommended)
```bash
git clone https://github.com/redbrogdon/harness.git my-new-app
cd my-new-app
rm -rf .git && git init -b main
git add . && git commit -m "Initialize workspace from harness"
# Optional: attach your new remote when ready
# git remote add origin https://github.com/<your-org>/my-new-app.git
```

### Option B: Copy From Local `harness` Checkout
```bash
git clone /path/to/harness my-new-app
cd my-new-app
rm -rf .git && git init -b main
git add . && git commit -m "Initialize workspace from harness"
```

### First Prompt in Antigravity
Open the new folder and tell the agent what you want to build:
> *"I want to build a collaborative field-notes app. Let's start with a Flutter client using local Firebase emulators, and plan to add a Python Cloud Run API later."*

The agent will automatically run `kickoff-new-project` to:
1. Verify local CLI prerequisites (`check-dev-env`).
2. Scaffold only what you need right now into clean subdirectories (`apps/`, `firebase/`, etc.).
3. Enable only the active stack's MCP servers in `_agents/plugins.json`.
4. Create `docs/PROGRESS.md`, rewrite `AGENTS.md` and `README.md` for your new project, and remove `TEMPLATE_PLAN.md`, `_agents/scripts/harness_sandbox.py`, and empty `scratch/`.

---

## Composable Stack Menu ("How & When")

Add components on day one or months later via dedicated skills:

| Layer | Skill | Options Included |
| :--- | :--- | :--- |
| **UI Themes & Catalog** | `design-system-workbench` | Brainstorms **10 multi-axis themes** (with lightweight theme-matched launcher icon concepts), builds a reusable component catalog, mounts a zero-dependency `/dev/design-system` live switcher (Light/Dark, `200%` text scale, WCAG contrast badges), and exports cross-platform launcher icons via `image-asset-generator` before locking `docs/design-system.md`. |
| **Flutter Client** | `add-client-flutter` | Layered MVVM (`ChangeNotifier` / `ValueNotifier`, disposal-safe `Command` pattern, `go_router`), Flutter 3.50+ `material_ui`, Dart 3.14+ primary constructors, zero-codegen models, optional local-only persistence (`shared_preferences`), `Fake*` + `package:checks` `^0.4.0` tests, `screen_matrix_harness` + headless `screenshot_harness` (`2x` DPR PNGs), live `dart-mcp-server` loop, and `--dart-define-from-file` configs. |
| **React Client** | `add-client-react` | **Vite + React + TS SPA** (Firebase Hosting) or **Next.js App Router + TS** (Firebase App Hosting / Cloud Run). |
| **Firebase Layer** | `add-backend-firebase` | Auth, App Check, Firestore, Storage, Hosting / App Hosting, Crashlytics, Firebase AI Logic (`firebase_ai` / `firebase/ai`), Local Emulator Suite, and ready-to-run `@firebase/rules-unit-testing` + seed scripts. |
| **Cloud Run API** | `add-backend-cloud-run` | Ask-per-project **Dart (`shelf` / `dart_frog` + root Pub Workspace + `packages/shared_models`)**, **Python (`FastAPI` + `uv`)**, or **Go (`chi` / `net/http`)** + Bearer JWT/App Check auth, Secret Manager, Cloud Tasks & Scheduler. |
| **AI Agents (ADK)** | `add-backend-adk-agent` | Python **Google ADK** + `google-genai` via [`agents-cli`](https://google.github.io/agents-cli/guide/getting-started/)—scaffold, tool/state patterns, LLM-as-judge evals, Cloud Trace observability, deploy to **Vertex AI Agent Engine** or **Cloud Run**. |
| **Cloud Provisioning** | `connect-cloud-env` | Deferred cloud linking—choose a **Single GCP/Firebase Project** (prototypes) or **Separate `dev` + `prod` Projects** (production). |
| **Keyless CI/CD (Optional)** | `add-cicd-github-actions` | Optional GitHub Actions pipelines using **GCP Workload Identity Federation** (zero long-lived service-account JSON keys). |

---

## The 13-Persona Agent Graph & Swarm Modes

Every profile in `_agents/agents/` declares explicit least-privilege `tools:` frontmatter (validated against Antigravity's built-in tool registry and `_agents/permissions.json` by `verify_workspace.py`), defaults to `Model: "inherit"` (with optional `pro`/`flash` overrides when requested & supported), and is both selectable in the UI dropdown and spawnable in coordinated multi-agent swarms:

- **Planning & Design:** `tech-lead-orchestrator`, `product-ux-designer`, `system-architect`, `fast-scout`
- **Stack Builders:** `flutter-builder`, `react-builder`, `backend-builder`, `adk-agent-builder`, `firebase-rules-specialist`
- **Adversarial Gate:** `qa-test-engineer`, `security-auditor`, `a11y-ux-reviewer`, `code-reviewer`

### Swarm Workflows
- **`swarm-plan-spec`** — Runs discovery + proposer-first UX & API/schema contract alignment into `docs/specs/<feature>/` and **pauses for your sign-off**.
- **`swarm-build-loop`** — Routes small UI/copy/bug polish via a lightweight fast-path or spawns parallel Builders (using directory locks or `Workspace: "share"` git worktrees) and loops autonomously with QA, Security, A11y, and Code Review (preferring `run_workflow` `parallel(...)` for read-only review waves, plus optional Gate 3 headless screenshot preview) until green.
- **`swarm-audit`** — Runs a parallel read-only critique (via `run_workflow` `parallel(...)` or `invoke_subagent`) across Security, Accessibility, Code Craftsmanship, and Test Coverage.
- **`github-issue-factory`** — Polls trust-gated GitHub Issues and open PR review comments via `_agents/skills/github-issue-factory/scripts/issue_queue.py` (with optional GitHub App bot auth via `GITHUB_APP_ID`/`GITHUB_APP_CLIENT_ID` + PEM key), handles async Q&A and Two-Step Gate 2 spec approvals on GitHub, runs isolated per-issue worktrees, and opens strict-verified Pull Requests.

---

## Human Review Gates & Git Discipline

1. **Gate 1 (Stack & Cloud Topology):** Confirms directory and GCP/Firebase environment setup before provisioning.
2. **Gate 2 (Spec & Contract):** Requires sign-off on `docs/specs/<feature>/` before parallel Builders write feature code.
3. **Gate 3 (Pre-Merge Review):** Presents verification verdicts and branch diff on `feat/<slug>` before merging to `main`.
4. **Gate 4, Portable Permissions & Post-Edit Craft Guard (`_agents/permissions.json` + `_agents/hooks.json`):** Every clone automatically inherits project-wide inner-loop auto-approvals with scoped `permissionOverrides` (formatters, linters, tests, emulators, `_agents/` scripts, and unified safe read-only shell basics), secret-file hard blocks (`.env`, keys, credentials), `force_ask` guards on `git push` / deploys / `rm -rf` / data-wiping `flutter install`, **per-agent path, command, and git-commit boundaries** across all 13 personas (verified by `_agents/scripts/test_pre_tool_guard.py`), and a fast single-file `PostToolUse` Flutter craftsmanship guard (`_agents/scripts/post_tool_craft_guard.py`) that surfaces `_build*()`, nested ternaries, domain UI imports, stray hex colors, and Web-breaking imports immediately on edit.

**Git Commit Authority:** Reviewers and Scouts never commit. Builders commit only when isolated on `Workspace: "share"` sub-branches; `tech-lead-orchestrator` owns feature-branch integration using concise, capitalized parataxis commit messages (`git-commit-workflow`).

---

## Customizing Your Coding & Tooling Opinions

Opinions are centralized so you can adjust your taste in seconds:

| Opinion Area | Single Place to Edit |
| :--- | :--- |
| Project-wide & per-agent permissions | `_agents/permissions.json` |
| Readability & commenting manifesto | `_agents/rules/02-code-craftsmanship.md` |
| Language-specific idioms & doc-comment rules | `_agents/rules/{flutter-dart,react-typescript,cloud-run-*}.md` |
| Default linter & formatter configs for new apps | `_agents/skills/add-*/resources/` (`analysis_options.yaml`, `tsconfig.base.json`, `prettierrc.json`, `python_pyproject.toml`, `go_golangci.yml`) |
| Canonical Flutter vertical-slice style exemplar | `_agents/skills/add-client-flutter/references/golden_feature_slice.md` |
| Subjective code-review bar | `_agents/agents/code-reviewer.md` |

---

## Testing & Evolving the Harness (`scratch/` & `template-retro`)

### 1. Local `scratch/` Sandboxes & Automated Smoke Tests
Test changes to skills, rules, linters, or swarms inside gitignored `scratch/<name>/` sandboxes without touching the zero-code root:

```bash
# Automated smoke run: scaffolds Flutter MVVM + shared_models + Dart shelf Pub Workspace
# inside scratch/smoke/ and runs verify_workspace.py --mode strict end-to-end
python3 _agents/scripts/harness_sandbox.py smoke

# Opt-in additional stacks (--firebase, --react, --python, --go, or --all)
python3 _agents/scripts/harness_sandbox.py smoke --firebase --python --go

# Interactive dogfooding clone at scratch/notes-trial/ with its own local git history
python3 _agents/scripts/harness_sandbox.py init notes-trial

# Inspect active sandboxes, diff _agents/ edits back, or clean up without rm -rf
python3 _agents/scripts/harness_sandbox.py list
python3 _agents/scripts/harness_sandbox.py retro notes-trial --show-diffs
python3 _agents/scripts/harness_sandbox.py clean smoke notes-trial
```

### 2. Harvesting Improvements From Real Projects (`template-retro`)
Turn lessons from real cloned projects into permanent improvements for future clones using `_agents/skills/template-retro/SKILL.md`:

1. **While building a cloned project (Mode A):** Tell the agent *"Note for the harness: ..."* (or run a milestone retro) to log structured notes in `docs/TEMPLATE_FEEDBACK.md`—and optionally tweak local `_agents/` rules/skills immediately via `/learn`.
2. **Back in `harness` (Mode B):** Open this `harness` repo and tell the agent *"Run `template-retro` against `../my-new-app`"*. Its `harvest_template_diff.py` script diffs `<project>/_agents/` against `_agents/`, reads `docs/TEMPLATE_FEEDBACK.md`, flags any project-name or path leaks, and routes generalized improvements into the right rule, skill, linter config, or persona.

---

## License

Licensed under the **BSD 3-Clause License**. See [`LICENSE`](LICENSE) for details.
