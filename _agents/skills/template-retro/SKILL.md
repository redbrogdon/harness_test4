---
name: template-retro
description: Captures template friction notes and milestone retrospectives in cloned projects (docs/TEMPLATE_FEEDBACK.md), and harvests/backports generalized _agents/ rules, skills, linter configs, and agent improvements from a real project back into the base starter template.
---

# Template Retrospective & Upstream Harvester (`template-retro`)

Continuously evolves the starter template from real-world project experience without leaking project-specific domain code or hardcoded paths back into the base repository.

---

## Step 1: Detect Execution Mode

Check whether `TEMPLATE_PLAN.md` exists at the repository root:

- **`TEMPLATE_PLAN.md` is ABSENT -> Mode A (Project Capture & Retro):** You are inside an initialized application repository cloned from the starter template. Follow **Mode A** below.
- **`TEMPLATE_PLAN.md` is PRESENT -> Mode B (Upstream Harvest & Backport):** You are inside the base starter template repository itself. Follow **Mode B** below.

---

## Mode A: Capture Friction & Run Retros (Inside a Cloned Project)

Use Mode A either **in-flight** (when you or the user spot a sharp edge mid-feature) or **at the end of a milestone/project**.

### A1. Quick In-Flight Capture (< 30 Seconds)
When the user says *"note for the template: ..."* or you hit avoidable template friction during a build:
1. If `docs/TEMPLATE_FEEDBACK.md` does not exist yet, initialize it from `_agents/skills/template-retro/resources/TEMPLATE_FEEDBACK.template.md` (replacing `{{PROJECT_NAME}}` and `{{DATE}}`).
2. Append a concise row or entry under **In-Flight Friction Log** capturing:
   - **Area:** (`flutter`, `react`, `firebase`, `cloud-run`, `adk`, `swarm`, `craftsmanship`, `ci-cd`, or `dx`)
   - **Observed Friction:** Concrete symptom encountered during the project.
   - **Desired Template Behavior:** How future clones should work out of the box.
   - **Candidate `_agents/` Target:** Specific rule, skill, resource config, or agent file.
3. **Fix Locally When Helpful:** If tweaking a local file under `_agents/` (or using `/learn`) immediately improves the rest of the current project, make that edit directly in the project's `_agents/` folder too—Mode B's diff harvester will automatically detect and diff every local `_agents/` change later.
4. Immediately resume the user's active feature task without losing momentum.

### A2. End-of-Milestone / End-of-Project Retrospective
When the user asks to wrap up a milestone or gather notes for improving the starter template:
1. **Inspect Local `_agents/` Evolution:**
   Run `git log -p -- _agents/` and `git status --short -- _agents/` to see every rule, skill, script, or persona tweaked during the project.
2. **Scan Fixup & Verification History:**
   Run `git log --oneline -n 30` to spot repeated fixup patterns (e.g., analyzer config friction, emulator port/startup quirks, missing test helpers, or noisy review loops).
3. **Brief User Interview (3 Questions Max):**
   Ask concisely:
   - *Where did the workflow feel slow, repetitive, or overly ceremony-heavy?*
   - *Where did an agent misunderstand your coding style, UX bar, or stack conventions?*
   - *Which verification checks or human gates caught real bugs vs. felt noisy?*
4. **Write Synthesized Retro Summary:**
   Update `docs/TEMPLATE_FEEDBACK.md` under **Milestone Retro Summary** with prioritized, generalized upstream recommendations, then commit `docs/TEMPLATE_FEEDBACK.md` via `_agents/skills/git-commit-workflow/SKILL.md`.

---

## Mode B: Harvest & Backport Improvements (Inside Base Template Repo)

Use Mode B when you open the base starter repository and want to fold learnings from one or more real projects back into the template for all future clones.

### Step 1: Run the Harvester Script Against the Cloned Project
If the user provides a local path to their cloned project (ask for the path if not yet provided, or accept pasted notes directly if the repo lives elsewhere), run:

```bash
python3 _agents/skills/template-retro/scripts/harvest_template_diff.py \
  --project <path-to-cloned-project> \
  --show-diffs
```

Note: If `<path-to-cloned-project>` lies outside the current workspace, request narrow `read_file` permission on that project directory if prompted.

The script automatically:
- Extracts `<project>/docs/TEMPLATE_FEEDBACK.md` (if present).
- Compares `<project>/_agents/` against this template's `_agents/` (`ADDED`, `MODIFIED`, `REMOVED`), ignoring expected per-project files like `_agents/plugins.json`, `__pycache__/`, and `.DS_Store`.
- Flags lines in added/modified `_agents/` files that potentially leak the source project's name or machine-specific absolute paths (`/Users/...`, `/home/...`).

### Step 2: Route Each Improvement to the 4-Layer Enforcement Pyramid
Always push lessons to the **most deterministic layer** available rather than piling prose onto global prompts:

| Priority | Layer | Target Location | When to Route Here |
| :--- | :--- | :--- | :--- |
| **1 (Strongest)** | **Tooling, Harnesses & Hooks** | `_agents/skills/add-*/resources/`, `_agents/skills/verify-codebase/scripts/verify_workspace.py`, `_agents/scripts/pre_tool_guard.py` | Anything a linter rule, compiler flag, responsive test harness, or safety hook can enforce mechanically with zero LLM guesswork. |
| **2** | **Scoped Guardrail Rules** | `_agents/rules/02-code-craftsmanship.md` (universal) or `_agents/rules/<stack>.md` (glob-scoped) | Code structure, documentation, security, or framework idioms that builders must follow while authoring files. Keep stack-specific rules glob-scoped so unrelated stacks pay zero token cost. |
| **3** | **Composable Skills & Scripts** | `_agents/skills/<skill>/{SKILL.md,scripts/,resources/}` | Scaffolding templates, CLI flags, port mappings, emulator wiring, or swarm coordination steps. |
| **4** | **Agent Personas** | `_agents/agents/<persona>.md` | Subagent role boundaries, `model` tier tuning (`flash` / `inherit` / `pro`), or adversarial reviewer checklists (`code-reviewer`, `security-auditor`, `a11y-ux-reviewer`, `qa-test-engineer`). |

### Step 3: Generalize & Strip Project Leakage
Before writing any file in the base template, verify:
- **Zero Domain Nouns:** Replace app-specific models, collection names, or product terms (e.g., `HabitStreak`, `my-habit-app`) with generic placeholders (`<feature>`, `<app-name>`) or universal patterns.
- **Zero Machine Paths:** Never include `/Users/...` or `/home/...` paths; use workspace-relative paths everywhere.
- **Zero Application Code:** Never copy `apps/`, `services/`, `agents/`, `packages/`, or `firebase/` directories into the base repository. Reusable starter snippets belong strictly inside `_agents/skills/add-*/resources/`.

### Step 4: Confirm the Upstream Plan with the User
Present a concise **Upstream Triage Table** before applying structural changes:
- **Source Finding / Diff**
- **Target Template File(s) & Layer**
- **Generalized Change Summary**
- **Disposition:** `Upstream` vs. `Skip (Project-Specific)`

Wait for user sign-off if any proposed change alters human gates, swaps default stack behavior, or removes existing rules/skills.

### Step 5: Apply, Update Docs, Verify & Commit
1. Apply the approved generalized edits across `_agents/`.
2. If you added/renamed a skill, rule, MCP plugin, or agent persona, update `TEMPLATE_PLAN.md` and `README.md` so architecture docs stay 100% synchronized.
3. Run strict verification:
   ```bash
   python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict
   ```
   And smoke-test `harvest_template_diff.py --project .` to verify clean syntax and zero self-diff regressions.
4. Commit locally on `main` (or a dedicated branch if requested) following `_agents/skills/git-commit-workflow/SKILL.md`. Never run `git push` without explicit Gate 4 confirmation.
