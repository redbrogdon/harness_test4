# Agentic Workspace Harness Blueprint (`harness`)

> **Harness Meta-Document:** This file records the complete architecture and implementation plan for this base workspace harness repository. When this repository is cloned to create a new application, the `kickoff-new-project` skill automatically deletes `TEMPLATE_PLAN.md` once the new project workspace is initialized.

---

## 1. Vision & Core Principles

This repository is a **self-contained, zero-application-code agentic workspace harness**. It contains no pre-baked Flutter apps, React boilerplate, or backend stubs. Instead, it packages **Agent Profiles**, **Swarm Orchestration Workflows**, **Stack Creation Skills**, **Scoped Rules**, **Portable Permissions**, **Safety Hooks**, and **Toggleable MCP Plugins**.

When you clone this repo into a new directory and pitch an app idea, the agent:
1. Interviews you **just-in-time** and scaffolds *only* what you need right now (defaulting to local/emulator-first prototyping).
2. Places every component into clean, monorepo-ready subdirectories from day one so adding new clients, services, or AI agents later never requires moving files.
3. Activates only the MCP servers needed for your active stack while keeping all other stack skills and rules dormant for future expansion.
4. Gives you a full **13-persona Agent Graph** capable of running structured **Plan/Spec**, **Parallel Build/Verify**, and **Adversarial Audit** swarms.

---

## 2. Target Repository Layout

### 2.1 Base Harness Layout (Before Cloning / Initialization)

```text
harness/
├── TEMPLATE_PLAN.md                        # This blueprint (deleted on project kickoff)
├── README.md                               # Quickstart guide for cloning & prompting
├── AGENTS.md                               # Harness-mode root instructions (rewritten on kickoff)
├── .gitignore                              # Polyglot ignore rules + secret hygiene + .swarm/ + scratch/
├── scratch/                                # Gitignored local sandboxes for dogfooding & smoke tests
└── _agents/
    ├── plugins.json                        # Controls which MCP plugins are currently active
    ├── permissions.json                    # Declarative project-wide & per-agent permission matrix
    ├── hooks.json                          # PreToolUse permission/Gate 3-4 guard + PostToolUse Flutter craft guard
    ├── scripts/
    │   ├── pre_tool_guard.py               # Runtime permission & persona boundary policy engine
    │   ├── test_pre_tool_guard.py          # Automated unit test suite for permission & sandbox policies
    │   ├── post_tool_craft_guard.py        # Fast single-file PostToolUse Flutter craftsmanship & web-import guard
    │   ├── test_post_tool_craft_guard.py   # Automated unit test suite for PostToolUse craft guard
    │   └── harness_sandbox.py              # Local scratch/ sandbox cloner & stack smoke-test runner (removed on kickoff)
    ├── mcp_plugins/                        # Self-contained MCP bundles (selectively enabled via plugins.json)
    │   ├── dart-mcp/
    │   │   ├── plugin.json
    │   │   └── mcp_config.json             # dart mcp-server
    │   ├── firebase-mcp/
    │   │   ├── plugin.json
    │   │   └── mcp_config.json             # firebase-tools MCP
    │   └── cloud-run-mcp/
    │       ├── plugin.json
    │       └── mcp_config.json             # @google-cloud/cloud-run-mcp
    ├── rules/                              # Context-lean rules (always_on, glob, or model_decision)
    │   ├── 00-core-guardrails.md           # always_on: directory conventions, secret hygiene, emulator-first
    │   ├── 01-swarm-protocol.md            # model_decision: message envelopes, anti-drift contract rules
    │   ├── 02-code-craftsmanship.md        # always_on: readability, doc comments, naming, function structure
    │   ├── flutter-dart.md                 # glob: **/*.dart, **/pubspec.yaml
    │   ├── react-typescript.md             # glob: **/*.tsx, **/*.ts, **/package.json
    │   ├── firebase-security.md            # glob: **/*.rules, **/firebase.json
    │   ├── cloud-run-python.md             # glob: services/**/*.py, services/**/pyproject.toml
    │   ├── cloud-run-dart.md               # glob: services/**/*.dart, packages/**/*.dart
    │   ├── cloud-run-go.md                 # glob: services/**/*.go, services/**/go.mod
    │   └── gcp-adk-agents.md               # glob: agents/**/*.py, agents/**/*.yaml
    ├── agents/                             # 13 Personas (all mainAgent: true & subagent: true)
    │   ├── tech-lead-orchestrator.md
    │   ├── product-ux-designer.md
    │   ├── system-architect.md
    │   ├── flutter-builder.md
    │   ├── react-builder.md
    │   ├── backend-builder.md
    │   ├── adk-agent-builder.md
    │   ├── firebase-rules-specialist.md
    │   ├── qa-test-engineer.md
    │   ├── security-auditor.md
    │   ├── a11y-ux-reviewer.md
    │   ├── code-reviewer.md
    │   └── fast-scout.md
    └── skills/                             # Self-contained stack, swarm, and lifecycle runbooks
        ├── kickoff-new-project/            # Phased project initializer & stack selector
        ├── check-dev-env/                  # Verifies local CLIs & auth for chosen stack
        ├── swarm-plan-spec/                # Mode 1: Discovery -> UX + API Contract -> User Gate
        ├── swarm-build-loop/               # Mode 2: Parallel Build <-> Adversarial QA/Security Loop
        ├── swarm-audit/                    # Mode 3: Parallel read-only Security/A11y/Code/QA review
        ├── github-issue-factory/           # Async GitHub Issues & PR feedback -> isolated worktrees -> verified PRs
        ├── add-client-flutter/             # Scaffolds Flutter MVVM app in apps/<name>/ + enables dart-mcp
        ├── add-client-react/               # Scaffolds Vite SPA or Next.js app in apps/<name>/
        ├── add-backend-firebase/           # Wires Auth, Firestore, Storage, Hosting, Crashlytics, AI Logic, Emulators
        ├── add-backend-cloud-run/          # Scaffolds Python (FastAPI), Dart, or Go service in services/<name>/
        ├── add-backend-adk-agent/          # Scaffolds/evaluates/deploys ADK agent in agents/<name>/ via agents-cli
        ├── connect-cloud-env/              # Provisions single-project or dev+prod GCP/Firebase environments
        ├── run-local-stack/                # Runs emulators + local services + client together
        ├── add-cicd-github-actions/        # Generates keyless Workload Identity Federation CI/CD workflows
        ├── verify-codebase/                # Polyglot static analysis, rules tests, unit/widget/eval suite
        ├── git-commit-workflow/            # Standardized conventional commit workflow
        ├── image-asset-generator/          # Batch custom UI asset & icon generation + resizing
        ├── update-dependencies/            # Safe upgrades across pubspec, npm, uv, and go.mod
        ├── design-system-workbench/        # Zero-dependency 10-theme explorer & /dev/design-system catalog
        └── template-retro/                 # Captures project friction & harvests _agents/ diffs upstream
```

### 2.2 Initialized Project Layout (Created Incrementally in Clones)

All components scaffold into dedicated subdirectories from day one so projects scale smoothly from a single local prototype to a multi-client, multi-service monorepo:

```text
my-cloned-app/
├── AGENTS.md                               # Rewritten with active stack, commands, and env map
├── apps/                                   # Client applications
│   ├── mobile/                             # e.g., Flutter multi-platform app
│   └── web/                                # e.g., React (Vite SPA or Next.js) app
├── packages/                               # Shared libraries (created when needed)
│   └── shared_models/                      # Pure-Dart DTOs/validators shared by Flutter + Dart Cloud Run
├── services/                               # Cloud Run serverless backends
│   └── api/                                # Python (FastAPI), Dart (shelf/dart_frog), or Go (chi/stdlib)
├── agents/                                 # Google ADK agents (Vertex AI Agent Engine or Cloud Run)
│   └── assistant/                          # Scaffolded & managed via agents-cli
├── firebase/                               # Firebase rules, indexes, and emulator seed configs
│   ├── firestore.rules                     # Default-deny rules
│   ├── storage.rules                       # Default-deny rules
│   └── firestore.indexes.json
├── docs/
│   ├── design-system.md                    # Locked UI design tokens & shared component catalog
│   └── specs/                              # Committed ADRs, UX specs, and OpenAPI / data contracts
│       └── <feature-slug>/
│           ├── ux.md
│           └── contract.md                 # (plus openapi.yaml when using Python/Go services)
└── .swarm/                                 # Gitignored live swarm state
    └── <run-id>/
        ├── board.json                      # Active DAG, directory locks, and subagent conversationIds
        └── findings.md                     # Aggregated QA/Security/Review verdicts
```

---

## 3. Supported Stack Matrix & Architectural Defaults

### 3.1 Clients

| Option | Default Stack, Architecture & Responsive Verification | Hosting / Distribution Target |
| :--- | :--- | :--- |
| **Flutter (Primary)** | Official Flutter layered **MVVM** (`ChangeNotifier`, `ValueNotifier`, disposal-safe `Command` pattern, `go_router`), Dart 3.14+ primary constructors & sealed classes, strict analysis, `--dart-define-from-file` configs, bundled **`pumpScreenMatrix` harness** (`320x568` compact portrait, `390x844` notched portrait, `844x390` landscape, `200%` text scale, `320px` soft-keyboard inset, tablet, desktop, light/dark, `iOS`/`android`/`macOS`), headless **`screenshot_harness.dart`** (`2x` DPR PNGs with SDK `Roboto` + `MaterialIcons` and real shadows), and `flutter build web` + `dart:io` import guards. | iOS / Android / Desktop + Firebase Hosting (Web) |
| **React — SPA (Default Web)** | **Vite + React + TypeScript** (strict mode), client-side routing, clean API/service hooks, Vitest + **Playwright real-browser responsive & orientation matrix** (Chromium + WebKit across `320x568` portrait, `844x390` landscape, tablet, desktop checking CSS overflow & runtime errors). | **Firebase Hosting** |
| **React — SSR / SEO** | **Next.js (App Router) + TypeScript**, Server Components + API boundaries, Vitest + **Playwright multi-viewport/orientation matrix**. | **Firebase App Hosting** or **Cloud Run** |

### 3.2 Firebase ("Client Essentials" Layer)

Firebase handles edge/client concerns—**never** heavy backend compute (no Cloud Functions v2 or Data Connect clutter unless explicitly custom-built):
* **Identity & Abuse Protection:** Firebase Authentication + **Firebase App Check**.
* **Client Persistence & Sync:** Cloud Firestore + Cloud Storage (backed by **Local Emulator Suite** during development and strict default-deny security rules).
* **Client-Side AI:** **Firebase AI Logic** for direct multimodal/structured Gemini calls that don't require server secrets or multi-step orchestration.
* **Observability & Hosting:** Firebase Crashlytics, Firebase Hosting (SPA/Flutter Web), and Firebase App Hosting (Next.js).

### 3.3 Serverless Backend Compute & AI

| Option | Supported Flavors | When the Architect Recommends It |
| :--- | :--- | :--- |
| **Cloud Run** | 1. **Python (`FastAPI` + `uv`)** — ideal for Gemini/AI SDKs & webhooks<br>2. **Dart (`shelf` / `dart_frog`)** — shares `packages/shared_models` directly with Flutter<br>3. **Go (`net/http` / `chi`)** — tiny images, ultra-fast cold starts | Custom REST/streaming APIs, third-party secrets (**Secret Manager**), async queues (**Cloud Tasks**), and cron jobs (**Cloud Scheduler**). |
| **Vertex AI Agent Engine / ADK** | **Python + Google ADK** via `agents-cli` (scaffold, local dev, eval datasets/LLM-as-judge, Cloud Trace/BigQuery observability, deploy to **Agent Engine** or **Cloud Run**). | Multi-turn stateful agents, tool-calling workflows, sub-agent orchestration, and evaluated AI pipelines. |

### 3.4 Default Client ↔ Backend Integration Glue

* **Authentication:** Clients sign in with **Firebase Auth** and send `Authorization: Bearer <Firebase-ID-Token>` + **App Check** headers; Cloud Run / Agent backends verify tokens via Firebase Admin SDK / Google JWKS middleware.
* **Typed Contracts:**
  * *Flutter + Dart Cloud Run:* Shared pure-Dart package in `packages/shared_models/`.
  * *Python or Go Cloud Run / React Client:* Authoritative **OpenAPI 3.1** spec (`docs/specs/<feature>/openapi.yaml` or FastAPI auto-exported schema) used to generate/validate typed client models.
* **Cloud Environments (`connect-cloud-env`):** Deferred until you're ready to leave local emulators. Prompts at setup time to choose either a **Single GCP/Firebase Project** (fast prototypes) or **Separate `dev` + `prod` Projects** (production apps).

---

## 4. The Agent Graph & Swarm Architecture

### 4.1 Roster of Agent Profiles

Every profile in `_agents/agents/` declares **`mainAgent: true`**, **`subagent: true`**, and an explicit least-privilege **`tools:`** list (validated against Antigravity's built-in tool registry and `_agents/permissions.json` by `verify_workspace.py`), meaning you can select any specialist directly in the UI dropdown for 1-on-1 work *or* let an Orchestrator spawn them in coordinated swarms. All invocations default to `Model: "inherit"` (optional `pro`/`flash` overrides apply only when explicitly requested and supported by the host runtime).

| Agent Profile | Default Model (Optional Override) | Primary Role & Write Scope |
| :--- | :--- | :--- |
| `tech-lead-orchestrator` | `inherit` *(opt: `pro`)* | Decomposes goals into a DAG, manages `.swarm/` state, locks contracts, assigns workspaces/locks, merges branches, gates releases. |
| `product-ux-designer` | `inherit` | Defines user stories, screen flows, empty/loading/error states, design tokens, and UX specs (`docs/specs/<feature>/ux.md`). |
| `system-architect` | `inherit` *(opt: `pro`)* | Designs local-only or Firestore schemas, cloud topology, ADRs, and authoritative API/data contracts (`docs/specs/<feature>/contract.md`). |
| `flutter-builder` | `inherit` | Implements Flutter UI, ViewModels, Repositories, and widget/unit tests inside `apps/<flutter-app>/` (and `packages/`). |
| `react-builder` | `inherit` | Implements Vite React or Next.js features, hooks, and component tests inside `apps/<react-app>/`. |
| `backend-builder` | `inherit` | Implements Python (FastAPI), Dart, or Go Cloud Run services, auth middleware, Secret Manager/Tasks config, and API tests in `services/*`. |
| `adk-agent-builder` | `inherit` | Implements ADK agents, tools, callbacks, and eval suites in `agents/*` using `agents-cli` conventions. |
| `firebase-rules-specialist` | `inherit` *(opt: `pro`)* | Authors, refactors, and unit-tests default-deny `firestore.rules` and `storage.rules` in `firebase/`. |
| `qa-test-engineer` | `inherit` | Builds integration/e2e/eval tests, runs `verify-codebase`, reproduces bugs, and issues pass/fail gate verdicts. |
| `security-auditor` | `inherit` *(opt: `pro`)* | Read-only red-team audit of Firestore/Storage rules, local persistence bounds, JWT/App Check middleware, IAM, secrets, and OWASP risks. |
| `a11y-ux-reviewer` | `inherit` | Read-only audit of WCAG accessibility, semantics, contrast, screen-reader labels, and responsive layouts (Flutter & React). |
| `code-reviewer` | `inherit` | Read-only review of MVVM/layer boundaries, modal-pop safety, idiomatic Dart/TS/Python/Go, error handling, and contract fidelity. |
| `fast-scout` | `inherit` *(opt: `flash`)* | High-speed read-only explorer for codebase mapping, dependency lookups, log triage, and documentation digests. |

### 4.2 Hybrid Orchestration Topology

```mermaid
flowchart TD
    User(["User"]) <--> Orch["tech-lead-orchestrator (pro)"]

    subgraph Phase1 ["Phase 1: Discovery & Contract Lock"]
        Scout["fast-scout (flash)"] --> UX["product-ux-designer"]
        Scout --> Arch["system-architect (pro)"]
        UX <-->|"send_message"| Arch
        UX --> Spec["docs/specs/feature/ux.md"]
        Arch --> Contract["docs/specs/feature/contract.md"]
    end

    Orch --> Phase1
    Phase1 -->|"User Approval Gate (Plan & Spec Mode)"| Orch

    subgraph Phase2 ["Phase 2: Parallel Build Swarm"]
        FB["flutter-builder / react-builder"] <-->|"Peer Query / Handoff"| BB["backend-builder / adk-agent-builder"]
        Rules["firebase-rules-specialist (pro)"]
    end

    Orch --> Phase2
    Contract -.->|"Read Locked Contract"| Phase2

    subgraph Phase3 ["Phase 3: Adversarial Verification Gate"]
        QA["qa-test-engineer"]
        Sec["security-auditor (pro)"]
        A11y["a11y-ux-reviewer"]
        CR["code-reviewer"]
    end

    Phase2 -->|"BUILD_READY"| Phase3
    Phase3 -->|"GATE_VERDICT (Fix Loop or Green)"| Orch
    Phase3 -.->|"Direct Repro / Fix Findings"| Phase2
```

### 4.3 Communication, State & Anti-Drift Protocol

1. **Dual-Layer State:**
   * **Durable Repo Truth (`docs/specs/<feature>/`):** Committed UX designs, Firestore schemas, and API contracts (`contract.md` / `openapi.yaml` / `packages/shared_models/`).
   * **Ephemeral Run State (`.swarm/<run-id>/board.json`):** Gitignored blackboard tracking active subagent `conversationId`s, task statuses, directory ownership locks, and isolated workspace branches.
2. **Structured `send_message` Envelopes:**
   Agents communicate via `send_message` using deterministic headers so recipients wake up reactively with full context:
   * `[TASK_ASSIGNMENT]` — Dispatched by Orchestrator with scope, owned paths, contract links, and peer `conversationId`s.
   * `[PEER_QUERY]` / `[PEER_RESPONSE]` — Direct builder-to-builder coordination (e.g., `flutter-builder` <-> `backend-builder` clarifying an error code or pagination cursor).
   * `[CONTRACT_AMENDMENT]` — **Anti-Drift Rule:** Builders may *never* silently diverge from `docs/specs/<feature>/contract.*` in private messages. Any agreed change must update the contract file and send `[CONTRACT_AMENDMENT]` to `tech-lead-orchestrator` (and active peer builders/QA).
   * `[BUILD_READY]` — Sent when a builder's local static analysis and unit tests pass.
   * `[REVIEW_FINDINGS]` / `[GATE_VERDICT]` — Severity-tagged (`BLOCKER`, `MAJOR`, `MINOR`) verdicts from QA, Security, A11y, and Code Review.

### 4.4 Hybrid Workspace Isolation Rules

* **Cross-Directory Parallelism (`Workspace: "inherit"`):** When builders operate in disjoint top-level trees (e.g., `apps/mobile/`, `services/api/`, `firebase/`), they run in the main workspace under strict path-ownership locks recorded in `.swarm/<run-id>/board.json` after shared contracts (`packages/shared_models/` or `openapi.yaml`) are locked.
* **Same-App Parallelism (`Workspace: "share"`):** When multiple builders modify the *same* application tree concurrently (e.g., two `flutter-builder` agents implementing separate feature modules inside `apps/mobile/`), the Orchestrator spawns them with `Workspace: "share"` (git-shared worktree isolation) and merges each branch only after its local analyzer + test suite passes.

### 4.5 Explicit Swarm Modes (Skills)

1. **`swarm-plan-spec`:** Spawns `fast-scout` + `product-ux-designer` + `system-architect` with a shared seed brief and proposer-first peer alignment, writes `docs/specs/<feature>/ux.md` and `contract.md`, and **pauses for your review and approval**.
2. **`swarm-build-loop`:** Uses the **Change-Size Routing Table** (`01-swarm-protocol.md`) to fast-path small UI/copy/bug polish tweaks or drive full approved specs through parallel Builders + **Builders ↔ QA / Security / A11y / Code Reviewer** (preferring `run_workflow` `parallel(...)` for read-only review waves, with optional Gate 3 headless screenshot preview) until zero `BLOCKER`/`MAJOR` issues remain and `verify-codebase` is green. Pauses at Gate 3 before merging to `main`.
3. **`swarm-audit`:** Launches `security-auditor`, `a11y-ux-reviewer`, `code-reviewer`, and `qa-test-engineer` in parallel read-only mode (preferring `run_workflow` `parallel(...)` for single-wakeup aggregation) across the codebase or PR diff and synthesizes a deduplicated, severity-ranked report.
4. **`github-issue-factory`:** Runs an asynchronous Issue-to-PR loop via `_agents/skills/github-issue-factory/scripts/issue_queue.py` (supporting GitHub App bot tokens via `GITHUB_APP_ID`/`GITHUB_APP_CLIENT_ID` + PEM key or local `gh` fallback), enforcing a Python prompt-injection trust firewall, Two-Step Gate 2 (`agent:spec-review` -> `/approve` / `agent:approved`), isolated per-issue `Workspace: "share"` worktrees, and PR review-comment iteration.

### 4.6 Human-in-the-Loop Review Gates

Human review is enforced via two complementary mechanisms—**Workflow Gates** (where the Orchestrator halts and asks for sign-off) and **Hard Technical Gates** (`_agents/hooks.json` returning `"decision": "force_ask"` before shell execution):

1. **Gate 1 — Stack & Cloud Topology Gate *(Workflow Gate)*:** Before scaffolding a new client/service or provisioning cloud projects (`kickoff-new-project`, `connect-cloud-env`).
2. **Gate 2 — Spec & API Contract Gate *(Workflow Gate)*:** End of Phase 1 (`swarm-plan-spec`) before Builders write feature code, and on any breaking `[CONTRACT_AMENDMENT]` mid-build.
3. **Gate 3 — Branch & Merge Review Gate *(Workflow Gate)*:** End of Phase 3 (`swarm-build-loop`) once QA, Security, A11y, and Code Review pass on `feat/<slug>`, presenting a summary + `git log` / diff before merging into `main`.
4. **Gate 4 — External / Destructive Execution Gate *(Hard `hooks.json` Gate)*:** Blocks `git push`, `gh pr merge`, `firebase deploy`, `gcloud run deploy`, `agents-cli deploy`, IAM/secret mutations, data-wiping Android `flutter install`, and destructive commands (`git reset --hard`, `rm -rf`) until explicitly approved in the UI.

### 4.7 Git Branching, Commit Authority & Progress Tracking

To prevent `.git/index.lock` collisions and half-baked commits during parallel swarm execution:
* **Zero Commit Authority:** `fast-scout`, `security-auditor`, `a11y-ux-reviewer`, `code-reviewer`, and `qa-test-engineer` never run `git commit`, `git merge`, or `git push`.
* **Builder Commit Authority (Isolated Sub-Branches Only):** Builders (`flutter-builder`, `react-builder`, `backend-builder`, `adk-agent-builder`, `firebase-rules-specialist`) may commit **only** when running in an isolated `Workspace: "share"` worktree branch (e.g., `swarm/<feature>/flutter`, `swarm/<feature>/api`) after local formatting, static analysis, and unit tests pass. When running in `Workspace: "inherit"`, Builders leave verified file changes for the Orchestrator to stage by explicit path.
* **Orchestrator Integration Authority:** `tech-lead-orchestrator` owns `feat/<feature>`, stages explicit paths (`git add apps/mobile/...`, never blind `git add .`), writes atomic, concise capitalized parataxis commits (`< 60` chars) via `git-commit-workflow`, merges passing builder sub-branches, and awaits Gate 3 approval before merging to `main`.
* **Three-Tier Progress Record:**
  1. **Git Log:** Clean branch topology and atomic capitalized parataxis commits (`< 60` chars) capturing each unit of work cleanly.
  2. **Committed Specs (`docs/specs/<feature>/`):** Permanent record of UX flows, schemas, and contracts.
  3. **Milestone Ledger (`docs/PROGRESS.md`):** Lightweight committed checklist tracking completed features, active branches, and upcoming roadmap items across sessions (while noisy live swarm state remains gitignored in `.swarm/`).

---

## 5. Dynamic MCP Management, Guardrails & Craftsmanship Opinions

### 5.1 On-Demand MCP Activation (`_agents/plugins.json`)

In the uninitialized base template, `_agents/plugins.json` starts with no MCP servers enabled so fresh clones have zero idle background server overhead:

```json
{
  "entries": [
    {
      "path": "_agents/mcp_plugins",
      "include_only": ["^$"]
    }
  ]
}
```

As stack skills execute (`kickoff-new-project`, `add-client-flutter`, `add-backend-firebase`, `add-backend-cloud-run`), they add `"dart-mcp"`, `"firebase-mcp"`, and/or `"cloud-run-mcp"` to `include_only`.

### 5.2 Lifecycle Safety Gates (`_agents/hooks.json`)

A `PreToolUse` hook script (`_agents/scripts/pre_tool_guard.py`) inspects `run_command` and file tool invocations against `_agents/permissions.json`—emitting scoped temporary `permissionOverrides` for auto-allowed inner-loop commands and shared safe read-only shell primitives, hard-blocking `.env`/key/credential reads, and returning `"decision": "force_ask"` whenever a command attempts to:
* Push or merge upstream (`git push`, `gh pr merge`).
* Deploy or mutate live cloud state (`firebase deploy`, `gcloud run deploy`, `agents-cli deploy`, `agents-cli publish`).
* Delete or IAM-modify cloud projects/resources (`gcloud projects delete`, `gcloud iam`, `gcloud secrets`, `firebase projects:delete`).
* Run destructive filesystem/git/device operations (`rm -rf`, `git push --force`, `git reset --hard`, `git branch -D`, or Android data-wiping `flutter install`).

A companion `PostToolUse` hook (`_agents/scripts/post_tool_craft_guard.py`) runs single-file deterministic checks (~10ms) immediately after edits to `apps/*/lib/**/*.dart`, surfacing `Widget _build*()` helpers, nested ternaries, `lib/domain/` UI imports, cross-feature `lib/ui/` leaks, deprecated `package:flutter/material.dart`, stray `Color(0x...)` literals, or unguarded Web-breaking `dart:io`/`html`/`ffi` imports in-turn before `verify-codebase` or Phase 3 review.

### 5.3 Enforcing Code Craftsmanship, Documentation & Tooling Opinions (4-Layer Pyramid)

Because prose instructions alone can drift over long sessions, non-architectural opinions (readability, comment style, analyzer strictness, formatting) are enforced across **four reinforcing layers**:

1. **Layer 1 — Craftsmanship & Language Rules (`_agents/rules/`):**
   * `02-code-craftsmanship.md` (`always_on`) mandates five core readability habits across every language:
     1. **Guard clauses & early returns** over deeply nested `if`/`else` blocks.
     2. **Small, single-purpose functions and `build()` methods** (extract named sub-widgets/components and helpers instead of deep nesting).
     3. **Explicit types on public APIs and state fields**, allowing local inference (`final` / `const` / `:=`) only when the right-hand side makes the type obvious.
     4. **Named parameters** whenever a function or constructor takes more than 2 parameters (and always for boolean flags).
     5. **Zero dead code**, commented-out code blocks, or context-free `TODO`s.
   * **Documentation & Commenting Standard:**
     * Mandatory doc comments (`///` Effective Dart, TSDoc `/** */`, Google-style Python docstrings, Go doc comments) on all public classes, functions, widgets, and APIs.
     * Inline comments explain **non-obvious "why" decisions, invariants, and trade-offs**—never restating obvious "what" mechanics.
   * Language glob rules (`flutter-dart.md`, `react-typescript.md`, `cloud-run-python.md`, `cloud-run-go.md`) encode idiomatic syntax and doc-comment grammar per stack.
2. **Layer 2 — Canonical Linter & Formatter Templates (`_agents/skills/add-*/resources/`):**
   * Zero app code in the base repo, *but* every scaffolding skill copies canonical config files directly into newly created projects using a **Balanced + Strict-Types** posture (official framework defaults + strict type-checking + doc/readability warnings):
     * **Flutter/Dart:** `add-client-flutter/resources/analysis_options.yaml` and `add-backend-cloud-run/resources/dart_analysis_options.yaml` (`flutter_lints` / `lints` + `strict-casts`, `strict-inference`, `strict-raw-types` + `public_member_api_docs` + default 80-col `dart format`).
     * **React/TS:** `add-client-react/resources/tsconfig.base.json` (`strict: true`, `noUncheckedIndexedAccess: true`), `eslint.config.mjs`, `prettierrc.json` (default 80-col `printWidth`).
     * **Python:** `add-backend-cloud-run/resources/python_pyproject.toml` (`ruff` format 100-col + standard `ruff` lints + pydocstyle `D` on public members + strict `pyright`).
     * **Go:** `add-backend-cloud-run/resources/go_golangci.yml` (`gofmt`/`goimports`, `revive` exported doc checks, `errcheck`, `govet`).
3. **Layer 3 — Two-Speed Mechanical Verification (`verify-codebase` & CI):**
   * During local iteration, warnings surface cleanly without blocking exploratory edits; at **pre-merge (`Gate 3`) and CI**, format checks (`--set-exit-if-changed` / `--check`), warnings-as-errors (`dart analyze --fatal-warnings`, `eslint --max-warnings=0`, `ruff check`), deterministic Flutter craftsmanship & locked-spec hygiene checks (`flutter-craft` for `_build*()`, nested ternaries, domain UI imports, cross-feature `lib/ui/` leaks, circular `lib/` imports, deprecated `flutter/material.dart`, stray `Color(0x...)`; `specs-hygiene` for locked-spec `TBD`s), deprecated AI SDK / retired model checks (`ai-sdk-freshness`), Dart Pub Workspace checks, and harness self-tests (`_agents/scripts/test_pre_tool_guard.py`, `_agents/scripts/test_post_tool_craft_guard.py`, `_agents/skills/verify-codebase/scripts/test_verify_workspace.py`, `_agents/skills/github-issue-factory/scripts/test_issue_queue.py`, `_agents/skills/image-asset-generator/scripts/test_process_images.py`, and agent `tools:` registry/policy validation) act as hard gates.
4. **Layer 4 — Adversarial `code-reviewer` Rubric (`_agents/agents/code-reviewer.md`):**
   * Evaluates subjective readability that static analyzers cannot catch (cognitive complexity, `Widget _build*()` helper methods instead of `StatelessWidget` classes, unsolicited DI/codegen/mock libraries, legacy `expect()` instead of `package:checks`, shallow "what" comments vs. meaningful "why" comments) and blocks Phase 3 sign-off with `MAJOR` findings when violated.

#### Customizing Your Opinions Later (Single-Source Edit Map)

All craftsmanship defaults are centralized so you can evolve your preferences without hunting through skills:

| What You Want to Change | Single Place to Edit |
| :--- | :--- |
| Cross-language readability & commenting philosophy | `_agents/rules/02-code-craftsmanship.md` |
| Language-specific idioms (e.g., Dart 3.13+ primary constructors, `package:checks`) | `_agents/rules/{flutter-dart,react-typescript,cloud-run-*}.md` |
| Analyzer rules, line width, quote style, formatter flags | `_agents/skills/add-*/resources/` (`analysis_options.yaml`, `prettierrc.json`, `python_pyproject.toml`, `go_golangci.yml`) |
| Canonical Flutter vertical-slice style exemplar | `_agents/skills/add-client-flutter/references/golden_feature_slice.md` |
| Subjective code-review bar & severity thresholds | `_agents/agents/code-reviewer.md` |

---

## 6. Implementation Roadmap (Building Out `harness`)

To turn this empty repository into the complete, ready-to-clone workspace harness, we built it in **6 phases**:

- [x] **Phase 1 — Core Foundation & Guardrails**
  - Create `.gitignore`, `README.md`, harness-mode `AGENTS.md`, `_agents/plugins.json`, and `_agents/hooks.json` (+ Python `PreToolUse` guard script).
  - Create `_agents/mcp_plugins/` (`dart-mcp`, `firebase-mcp`, `cloud-run-mcp`).
  - Write core & stack-scoped `_agents/rules/*.md` files.
- [x] **Phase 2 — The 13 Agent Graph Profiles & Swarm Skills**
  - Author all 13 profiles in `_agents/agents/*.md` (`mainAgent: true`, `subagent: true`, role boundaries, communication protocol).
  - Author `01-swarm-protocol.md` rule and the 3 swarm orchestration skills (`swarm-plan-spec`, `swarm-build-loop`, `swarm-audit`).
- [x] **Phase 3 — Kickoff & Client Scaffolding Skills**
  - Author `kickoff-new-project` (just-in-time interview, stack selection, `AGENTS.md` generator, MCP toggle, `TEMPLATE_PLAN.md` cleanup) and `check-dev-env`.
  - Author `add-client-flutter` (MVVM + built-in `ChangeNotifier`/`ValueNotifier` + `Command` + `go_router` + strict `analysis_options.yaml` + emulator wiring).
  - Author `add-client-react` (Vite + React + TS SPA and Next.js App Router + TS options).
- [x] **Phase 4 — Firebase, Cloud Run & ADK Backend Skills**
  - Author `add-backend-firebase` (Auth, App Check, Firestore, Storage, Hosting/App Hosting, Crashlytics, Firebase AI Logic, Emulators, default-deny rules).
  - Author `add-backend-cloud-run` (ask-per-project Python/FastAPI, Dart/`shelf`/`dart_frog` + `packages/shared_models`, and Go/`chi` templates + Firebase JWT/App Check verification + Secret Manager/Tasks/Scheduler).
  - Author `add-backend-adk-agent` (self-contained ADK scaffold, code patterns, eval, observability, and Agent Engine / Cloud Run deploy guides).
  - Author `connect-cloud-env` (single-project vs. `dev`+`prod` setup) and `run-local-stack`.
- [x] **Phase 5 — Cross-Cutting Engineering Skills & Final Validation**
  - Bundle self-contained `verify-codebase`, `git-commit-workflow`, `add-cicd-github-actions` (keyless Workload Identity Federation), `image-asset-generator`, and `update-dependencies`.
  - Validate every YAML frontmatter block, JSON config, hook script executable bit, and internal `file://` / relative reference across `_agents/`.
- [x] **Phase 6 — Post-Baseline Enhancements & Craftsmanship Calibration**
  - Multi-device, orientation, soft-keyboard, and platform UI verification matrices (`screen_matrix_harness.dart`, Playwright `responsive_matrix.spec.ts`, Web/Wasm `dart:io` guard).
  - Harness feedback loop & upstream `_agents/` diff harvester (`template-retro`).
  - Portable project-wide and per-agent permission policy (`_agents/permissions.json` enforced via `_agents/hooks.json` + `_agents/scripts/pre_tool_guard.py` + `_agents/scripts/test_pre_tool_guard.py`).
  - Upfront 10-theme UI exploration & zero-dependency `/dev/design-system` component catalog workflow (`design-system-workbench`).
  - Flutter/Dart & platform polish: `_buildFoo()` ban, Dart 3.13+ primary constructors, zero-codegen serialization, `Fake*` + `package:checks`, Dart Pub Workspaces, live `dart-mcp-server` loop, Golden Feature Slice exemplar, `@firebase/rules-unit-testing` + emulator seed kit, deprecated AI SDK / retired model scanner, and automated harness self-verification.
  - Gitignored `scratch/` sandbox manager & polyglot stack smoke-test runner (`_agents/scripts/harness_sandbox.py`: `init`, `smoke`, `list`, `retro`, `clean`).

---

## 7. Future Roadmap & Deferred Tooling Explorations

Intentional architectural trade-offs where we chose a zero-overhead starting point now and deferred heavier ecosystem options for future evaluation:

- [ ] **Component Catalog & Visual Sandbox Tooling (Deferred — Currently Zero-Dependency):**
  - **Current Decision:** Ship `design-system-workbench` with **zero third-party gallery dependencies**—using an in-app, dev-only `/dev/design-system` route built on pure Flutter (`ThemeExtension<AppDesignTokens>`) and pure React + CSS custom properties (`var(--ds-*)`) with **10 switchable candidate themes** across color, typography, corner geometry, border/shadow depth, spacing density, and motion. This avoids `build_runner` codegen lag, extra npm/pub dependency churn, and separate dev-server ports in fresh prototypes.
  - **Explore Later:**
    - **Flutter:** Evaluate **`Widgetbook`** (isolated knob-driven component sandboxes, addons, cloud review hosting) and Flutter's native **`flutter/widget_previews.dart` (`@Preview()`)** IDE preview canvas as optional upgrades for larger design systems.
    - **React:** Evaluate **`Storybook`** or lightweight **`Ladle`** (isolated component stories, interaction tests, a11y addon panels) when apps outgrow the single-route `/dev/design-system` workbench.
    - **Visual Regression & Golden Diffs:** Optional automated screenshot / golden-file diffing across the catalog in CI once a project locks `docs/design-system.md`.
    - **Design-Token Sync:** Optional import/export bridges between `docs/design-system.md` tokens, W3C Design Tokens JSON, Figma Variables, and Stitch MCP mockups.
- [ ] **Google Cloud Build CI/CD (`cloudbuild.yaml`):**
  - **Current Decision:** Ship keyless GitHub Actions CI/CD (`add-cicd-github-actions`) as the default optional CI/CD skill.
  - **Explore Later:** Add a `cloudbuild.yaml` / Google Cloud Build skill running `verify_workspace.py --mode strict` + keyless Cloud Run / Firebase deployments for projects hosted outside GitHub.

