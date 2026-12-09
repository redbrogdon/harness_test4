---
name: git-commit-workflow
description: >-
  Standardized workflow for verifying swarm commit authority, inspecting staged
  and untracked changes, staging explicit paths safely, and committing with
  concise, capitalized parataxis messages under 60 characters.
---

# Git Commit Workflow

Maintain a clean, atomic git history across single-agent sessions and parallel multi-agent swarms by enforcing commit authority boundaries, explicit path staging, and crisp parataxis commit messages.

---

## Step 1: Swarm Commit Authority Check

Before running any staging or commit command, verify that your active persona and workspace mode grant commit authority (`_agents/rules/01-swarm-protocol.md`):

| Active Persona / Mode | Commit Authority | Required Action |
| :--- | :--- | :--- |
| **Reviewers, Scouts & QA** (`fast-scout`, `security-auditor`, `a11y-ux-reviewer`, `code-reviewer`, `qa-test-engineer`) | **ZERO** | **STOP immediately.** Never run `git add`, `git commit`, `git merge`, or `git push`. Report findings via `[REVIEW_FINDINGS]` or `[GATE_VERDICT]`. |
| **Builders in `Workspace: "inherit"`** (`flutter-builder`, `react-builder`, `backend-builder`, `adk-agent-builder`, `firebase-rules-specialist`) | **NONE** (shared index) | **Do NOT commit.** Leave verified file edits unstaged inside your owned directory paths and report `[BUILD_READY]` so `tech-lead-orchestrator` can stage explicit paths without `.git/index.lock` races. |
| **Builders in `Workspace: "share"`** | **Isolated sub-branch ONLY** (e.g., `swarm/<feature>/flutter`) | Permitted **only after** local formatting, static analysis, and unit tests pass (`verify_workspace.py --mode local --only <owned-path>`). Stage only your owned paths. |
| **`tech-lead-orchestrator` / Solo Main Agent** | **Full branch integration** (`feat/<slug>`, `main`) | Stages explicit component paths, commits atomic units, updates `docs/PROGRESS.md`, and **halts at Gate 3** for user sign-off before merging into `main` (and **Gate 4** before `git push`). |

---

## Step 2: Examine Changes & Warn on Unexpected Files

1. **Inspect Working Tree:**
   - Run `git status` to list modified, staged, deleted, and untracked files.
   - Run `git diff` and `git diff --staged` to review every line entering the commit.
2. **Inspect Untracked Files:**
   - Use `view_file` on new untracked files to verify their contents before staging.
   - Confirm zero secrets or ephemeral artifacts are staged (never commit `.env`, `*-firebase-adminsdk-*.json`, service-account keys, or `.swarm/` files).
3. **Warn on Out-of-Scope Files:**
   - If you detect untracked or unstaged files outside the intended commit scope, **proactively warn the user (or Orchestrator)** and confirm how they should be handled before committing.

---

## Step 3: Draft the Commit Message (Parataxis Standard)

Draft a single-line summary following these exact rules:

1. **Under 60 Characters:** Keep the entire commit message strictly **under 60 characters** (`<= 59` chars).
2. **Capitalize First Word:** **Always capitalize the first word** of the message (e.g., `Add ...`, `Refine ...`, `Fix ...`, `Tighten ...`, `Cleanup: ...`).
3. **Use Parataxis:** Write short, pithy clauses separated by commas or semicolons—never full prose sentences, trailing periods, or filler words.
4. **Single-Line Default:** Do **not** include multi-paragraph bodies or verbose descriptions unless the user explicitly asks for an extended commit body.

### Good Examples (`< 60` chars, capitalized, parataxis)
- `Add auth repository, wire emulator login` (40 chars)
- `Refine workout UI, live timer, update prompts` (45 chars)
- `Lock session contract, scaffold FastAPI service` (47 chars)
- `Tighten Firestore rules, add ownership tests` (44 chars)
- `Cleanup: remove unused imports and dead helpers` (47 chars)

### Anti-Patterns (Avoid)
- `feat(authentication): added the firebase auth repository and wired it up to local emulator` *(too long, lowercase start, prose filler)*
- `fixed bug.` *(lowercase start, vague, trailing period)*

---

## Step 4: Stage Explicit Paths & Commit

1. **Prefer Explicit Path Staging:**
   - In multi-component workspaces (`apps/*`, `packages/*`, `services/*`, `agents/*`, `firebase/`, `docs/`), stage explicit paths rather than blind `git add .`:
     ```bash
     git add apps/mobile/lib/auth services/api/app/routers/auth.py
     ```
   - Use `git add <owned-dir>` only after confirming `git status` shows zero unintended files under `<owned-dir>`.
2. **Execute Commit:**
   ```bash
   git commit -m "Add auth repository, wire emulator login"
   ```
3. **Branch & Remote Discipline:**
   - Do **not** switch or create git branches inside this workflow unless explicitly instructed by the user or Orchestrator.
   - Do **not** run `git push` unless explicitly requested (Gate 4 safety hook applies).
   - Other than staging and committing, do not modify codebase files during this step.

---

## Step 5: Summarize

Provide a brief, bulleted summary reporting:
- Commit short SHA, active branch, and exact commit message.
- Concise list of committed paths/changes (plus a note on any intentionally left-unstaged files).
