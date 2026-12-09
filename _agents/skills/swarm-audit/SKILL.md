---
name: swarm-audit
description: >-
  Launches a parallel, strictly read-only adversarial audit swarm across the codebase or a
  branch/PR diff using security-auditor, a11y-ux-reviewer, code-reviewer, and
  qa-test-engineer (defaulting to Model: "inherit"), then deduplicates and ranks all
  BLOCKER, MAJOR, and MINOR findings into a single actionable report.
---

# Swarm Mode 3: Adversarial Read-Only Audit (`swarm-audit`)

This skill runs **four independent verification specialists in parallel** without modifying a single source file or git commit, producing a unified, deduplicated, severity-ranked health and risk report across Security, Accessibility/UX, Code Craftsmanship, and Test/QA Health.

## When to Use

- Auditing an existing branch, pull request diff (`main..HEAD`), or specific feature directory before merging or releasing.
- Running a comprehensive repository health check across `apps/*`, `packages/*`, `services/*`, `agents/*`, and `firebase/*`.
- Performing independent pre-deployment due diligence prior to running `connect-cloud-env` or production deploys.

---

## Step-by-Step Orchestration Procedure

### Step 1: Scope Reconnaissance (`fast-scout`)
1. Determine the user's requested audit scope:
   - **Diff Scope:** Specific branch/commit range (e.g., `git diff main...HEAD`) or feature directory (`docs/specs/<feature>/` + impacted code).
   - **Full-Workspace Scope:** All active directories under `apps/`, `packages/`, `services/`, `agents/`, `firebase/`, and `.github/workflows/`.
2. If the workspace layout is not already in context, spawn `fast-scout` (`Model: "inherit"`, optional `"flash"` override if requested & supported, `Workspace: "inherit"`) to return the exact inventory of active directories, test suites, and spec files.

### Step 2: Parallel Read-Only Specialist Launch (`run_workflow` or `invoke_subagent`)
Prefer **`run_workflow` (`parallel(...)`)** when available so all four strictly read-only auditors execute concurrently and return a single aggregated payload in one orchestrator wakeup (eliminating multi-wakeup placeholder turns). If `run_workflow` is unavailable in the active runtime, invoke all four concurrently via `invoke_subagent` with `Model: "inherit"`, `Workspace: "inherit"`, and explicit **READ-ONLY / ZERO-FILE-EDIT** instructions in their `[TASK_ASSIGNMENT]` prompts:

1. **`security-auditor` (`Model: "inherit"`, optional `"pro"` override if requested & supported):**
   - Audits `firebase/*.rules` (default-deny, `get`/`list`/`create`/`update`/`delete`, `hasOnly`, immutability, bounded `list`), HTTP JWT + App Check middleware, IDOR/ownership authorization, ADK `ToolContext` safety & prompt-injection boundaries, local-storage size/corruption bounds, Secret Manager / WIF CI hygiene, and secret leaks.
2. **`a11y-ux-reviewer` (`Model: "inherit"`):**
   - Audits WCAG 2.1 Level AA compliance across `apps/*` (`Semantics`/ARIA, inner `ExcludeSemantics` inside `InkWell.child`, `48x48dp`/`44x44px` touch targets, `4.5:1`/`3:1` contrast across light/dark modes, keyboard focus order & modal traps, `200%` text scaling reflow) and completeness of loading/empty/populated/error/offline UX states. *(Omit only if zero client UI exists in scope).*
3. **`code-reviewer` (`Model: "inherit"`):**
   - Audits `_agents/rules/02-code-craftsmanship.md` (guard clauses over nested `if`/`else`, zero nested ternaries, small single-purpose functions & shallow `build()`/render bodies, explicit public/field types, named parameters for >2 args/booleans, mandatory public API doc comments, "why"-focused inline comments, zero dead code, route-scoped modal safety) and MVVM/service layer boundaries + contract fidelity.
4. **`qa-test-engineer` (`Model: "inherit"`):**
   - Runs in **strict Audit Mode (zero file edits)**: executes non-mutating static analysis, format `--check`, and test/eval suites (via `_agents/skills/verify-codebase/SKILL.md` read-only checks) and audits test coverage gaps across empty/error/unauthorized/adversarial paths.

### Step 3: Silent Batching, Deduplication & Severity Synthesis
Wait silently until all active auditors in Step 2 complete—do **not** emit per-auditor one-line updates (`"1 of 4 done..."`) while siblings are still running. Once all four subagents report `[REVIEW_FINDINGS]` and `[GATE_VERDICT]`:
1. **Deduplicate Cross-Cutting Hits:** If two reviewers flag the same root cause (e.g., `security-auditor` and `code-reviewer` both flag an unvalidated `dynamic`/`any` request body at `services/api/src/routes/items.py:42`), merge them into a single finding retaining the **highest** severity and crediting both domains.
2. **Enforce Deterministic Severity Ranking:**
   - **`BLOCKER`:** Exploitable security vulnerability, data-loss/crash bug, failing test/compiler/analyzer error, broken contract between client and backend/rules, or inaccessible primary user flow.
   - **`MAJOR`:** Craftsmanship mandate violation (`02-code-craftsmanship.md`), WCAG AA contrast/target/focus failure, missing error/unauthorized test coverage, or strict-mode linter/formatter warning.
   - **`MINOR`:** Non-blocking defense-in-depth, naming, or polish improvement.
3. **Overall Audit Verdict:** Compute `PASS` **only** if zero `BLOCKER` and zero `MAJOR` findings exist across all four pillars; otherwise mark `FAIL (Action Required)`.

### Step 4: Deliver Actionable Audit Report
Format the synthesized output cleanly using `_agents/skills/swarm-audit/resources/audit_report_template.md` (either as a conversation artifact for extensive full-repo audits or inline for compact diff audits, plus saving `.swarm/<run-id>/findings.md` if part of an active swarm run). End by asking whether the user would like to dispatch `swarm-build-loop` builders to remediate the `BLOCKER` and `MAJOR` findings automatically.
