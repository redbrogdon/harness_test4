# Swarm Audit Report: `<Target Scope / Branch>`

- **Audit Date:** `<YYYY-MM-DD>`
- **Target Scope:** `<e.g., feat/habit-streaks (main..HEAD) | Full Workspace>`
- **Overall Gate Verdict:** `PASS | FAIL (Action Required)`

---

## 1. Executive Pillar Summary

| Audit Pillar | Specialist Agent | Verdict | `BLOCKER` | `MAJOR` | `MINOR` | Key Takeaway |
| :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **Security & Rules** | `security-auditor` (`pro`) | `PASS \| FAIL` | 0 | 0 | 0 | `<1-line summary>` |
| **Accessibility & UX** | `a11y-ux-reviewer` | `PASS \| FAIL \| N/A` | 0 | 0 | 0 | `<1-line summary>` |
| **Code Craftsmanship** | `code-reviewer` | `PASS \| FAIL` | 0 | 0 | 0 | `<1-line summary>` |
| **QA & Verification** | `qa-test-engineer` | `PASS \| FAIL` | 0 | 0 | 0 | `<1-line summary>` |

---

## 2. Automated Verification Matrix (`verify-codebase`)

| Component Path | Formatter Check | Static Analysis (Zero-Warning) | Test / Eval Suite |
| :--- | :---: | :---: | :---: |
| `<e.g., apps/mobile/>` | `PASS \| FAIL` | `PASS \| FAIL` | `<N/N passed>` |
| `<e.g., services/api/>` | `PASS \| FAIL` | `PASS \| FAIL` | `<N/N passed>` |
| `<e.g., firebase/>` | `N/A` | `PASS \| FAIL` | `<N/N rules tests passed>` |

---

## 3. Deduplicated Findings (Ranked by Severity)

### `BLOCKER` Findings (Must Fix Immediately)
*(Write "None." if zero blockers were found.)*

- **`[BLK-01]` `<Concise Title>`** — *Domain:* `Security | A11y/UX | Craftsmanship | QA` | *Owner:* `<target-builder>`
  - **Location:** `<relative/path/to/file:line>`
  - **Impact / Exploit / Failure:** `<Why this fails or can be exploited>`
  - **Remediation:** `<Concrete fix & test to add>`

### `MAJOR` Findings (Blocks Gate 3 Merge)
*(Write "None." if zero major issues were found.)*

- **`[MAJ-01]` `<Concise Title>`** — *Domain:* `Security | A11y/UX | Craftsmanship | QA` | *Owner:* `<target-builder>`
  - **Location:** `<relative/path/to/file:line>`
  - **Rule / Standard Violated:** `<e.g., 02-code-craftsmanship.md #4 Named Parameters | WCAG 1.4.3 Contrast>`
  - **Remediation:** `<Concrete fix>`

### `MINOR` Findings (Non-Blocking Polish)
*(Write "None." if zero minor suggestions were found.)*

- **`[MIN-01]` `<Concise Title>`** (`<relative/path/to/file:line>`): `<Brief suggestion>`

---

## 4. Recommended Remediation Plan

1. `<Parallel builder assignment 1 (e.g., firebase-rules-specialist -> BLK-01)>`
2. `<Parallel builder assignment 2 (e.g., flutter-builder -> MAJ-01, MAJ-02)>`
3. Re-run `verify-codebase` and targeted reviewers to confirm `PASS`.
