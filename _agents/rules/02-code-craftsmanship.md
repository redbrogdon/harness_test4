---
trigger: always_on
---

# Code Craftsmanship, Readability & Documentation Mandates

Write code optimized for human comprehension first. To customize these universal standards across all projects, edit this single file (`_agents/rules/02-code-craftsmanship.md`).

## 1. Five Structural Readability Rules
1. **Guard Clauses & Early Returns:** Handle invalid inputs, loading/empty states, and error paths at the top of functions with early `return`/`continue`/`throw` rather than deeply nested `if`/`else` trees. Never use nested ternary expressions.
2. **Small, Single-Purpose Functions & UI Components:** Keep functions, methods, and UI `build()` / render bodies focused on one level of abstraction. Extract pure business/data helpers into well-named functions, and extract UI subtrees into dedicated sub-widgets/components (`StatelessWidget` classes in Flutter—never `Widget _build*()` helper methods; named function components in React) instead of nesting layout trees deeply.
3. **Intentional Type Visibility:** Declare explicit types on all public APIs, function signatures, return values, and class/state fields. Use local type inference (`final`, `const`, `:=`) only when the right-hand side makes the concrete type immediately obvious.
4. **Named Parameters for Clarity:** Use named parameters/options whenever a function, method, or constructor accepts **more than 2 parameters**, and **always** for boolean flags so call sites remain self-documenting.
5. **Zero Dead Weight:** Never leave commented-out code blocks, unused helpers, debug print statements, or bare `TODO` comments without context/owner.

## 2. Documentation & Commenting Standard
- **Mandatory Public API Documentation:** Every public class, widget, component, type, enum, and function must have an idiomatic doc comment (`///` Effective Dart, TSDoc `/** */`, Google-style Python docstrings, Go doc comments) stating what it represents/does and any important constraints or side effects.
- **Inline Comments Explain "Why", Never Obvious "What":** Do not write comments that merely restate the next line of code. Write inline comments to capture non-obvious domain invariants, edge-case workarounds, performance trade-offs, or security assumptions.
- **Preserve Valid Existing Documentation:** Maintain existing accurate docstrings and rationale comments when refactoring surrounding code; update docs immediately whenever behavior changes.

## 3. Two-Speed Linter & Formatter Discipline
- Always run the language formatter (`dart format`, `prettier`, `ruff format`, `gofmt`) using each ecosystem's official default line length (`80` in Dart & Prettier, `100` in Ruff) after editing files.
- Canonical linter/formatter configs ship from `_agents/skills/add-*/resources/` with **Balanced + Strict-Types** defaults: warnings remain non-blocking during exploratory local edits, and become **hard zero-warning gates** (`--fatal-warnings` / `--max-warnings=0`) at pre-merge (**Gate 3**) and CI.
