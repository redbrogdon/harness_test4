## Summary
- {{CONCISE_SUMMARY_BULLETS}}

Closes #{{ISSUE_NUMBER}}

## Specifications & Artifacts
- **UX Spec:** `{{SPEC_DIR}}/ux.md` *(or `N/A — Small Polish fast-path`)*
- **System / Data Contract:** `{{SPEC_DIR}}/contract.md` *(or `N/A — Small Polish fast-path`)*

## Verification Verdict Matrix (`verify_workspace.py --mode strict`)

| Gate | Specialist | Verdict | BLOCKER | MAJOR | MINOR | Notes |
| :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **QA & Strict Checks** | `qa-test-engineer` | **{{QA_VERDICT}}** | 0 | 0 | {{QA_MINOR}} | {{QA_NOTES}} |
| **Security** | `security-auditor` | **{{SEC_VERDICT}}** | 0 | 0 | {{SEC_MINOR}} | {{SEC_NOTES}} |
| **Accessibility & UX** | `a11y-ux-reviewer` | **{{A11Y_VERDICT}}** | 0 | 0 | {{A11Y_MINOR}} | {{A11Y_NOTES}} |
| **Code Craftsmanship** | `code-reviewer` | **{{CR_VERDICT}}** | 0 | 0 | {{CR_MINOR}} | {{CR_NOTES}} |

## Notes for Human Reviewer (Gate 3)
- {{OPTIONAL_FOLLOWUPS_OR_SCREENSHOT_NOTES}}
- Reply inline or request changes on this PR and the next `github-issue-factory` pass will address your feedback automatically.
