# UX Specification: `<Feature Name>`

- **Feature Slug:** `<feature-slug>`
- **Status:** `Draft | Approved (Gate 2)`
- **Target Clients:** `apps/<client-name>/` (`Flutter | React Vite SPA | Next.js App Router`)
- **Companion Contract:** [`contract.md`](./contract.md)

---

## 1. Problem Statement & User Stories

### Primary User Goal
Concise 2-3 sentence summary of who this feature serves and the core outcome they want to accomplish.

### User Stories & Acceptance Criteria
- **US-1:** As a `<persona>`, I want to `<action>` so that `<outcome>`.
  - *Given* `<precondition>`, *When* `<user action>`, *Then* `<observable UI & state result>`.
- **US-2:** As a `<persona>`, I want to `<action>` so that `<outcome>`.
  - *Given* `<precondition>`, *When* `<user action>`, *Then* `<observable UI & state result>`.

---

## 2. Information Architecture & Routing

| Screen / View | Route Path / Deep Link | Auth Guard | Entry Triggers | Back / Exit Behavior |
| :--- | :--- | :--- | :--- | :--- |
| `<ScreenName>` | `/<path>/:id` | `Authenticated | Public` | `<Nav item / CTA>` | `<Pop to /parent or fallback>` |

---

## 3. Exhaustive Screen State Matrix

Every screen and interactive region must implement all five states explicitly:

| Screen / Component | Initial / Loading | Empty / First-Run | Populated (Happy Path) | Validation / API Error | Offline / Degraded |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `<ScreenName>` | Skeleton cards / non-blocking progress indicator | Illustration/icon + concise copy + primary CTA button | Paginated list / optimistic update behavior | Inline field message or retryable error banner mapped to `contract.md` error codes | Cached data indicator + queued/disabled mutation notice |

---

## 4. Responsive Layout & Breakpoints

- **Compact (`< 600px` — Mobile Portrait):** Single-column scroll layout, bottom navigation / bottom sheet modals, thumb-friendly primary actions.
- **Medium (`600px – 839px` — Tablet / Foldable):** Constrained reading width (`max-width: 720px`) or 2-column grid, `NavigationRail` / collapsible drawer.
- **Expanded (`>= 840px` — Desktop / Wide Web):** Persistent navigation rail/sidebar, master-detail split or multi-pane workspace, centered modal dialogs.

---

## 5. Design Tokens & Theme Parity (Light & Dark)

- **Color Roles:** Reference semantic Material 3 `ColorScheme` roles (`surface`, `surfaceContainerHigh`, `primary`, `onPrimary`, `error`, `errorContainer`) or semantic CSS custom properties (`--color-surface`, `--color-primary`, `--color-danger`)—never hardcoded hex literals in components.
- **Typography & Hierarchy:** Page title, section header, body copy, and supporting caption roles.
- **Motion & Feedback:** Subtle state transitions honoring system reduced-motion settings (`MediaQuery.disableAnimationsOf(context)` / `prefers-reduced-motion`).

---

## 6. Accessibility Checklist (WCAG 2.1 Level AA)

- **Semantics & Landmarks:** Explicit `Semantics` / ARIA labels for every icon-only button, status badge, and custom control; decorative graphics excluded from assistive trees.
- **Keyboard & Focus Order:** Deterministic Tab sequence; modal dialogs trap focus while open and restore focus to the trigger element when dismissed.
- **Touch Target Minimums:** Minimum `48x48dp` (Flutter) / `44x44px` (Web) hit areas with safe inter-control spacing.
- **Contrast & Non-Color Cues:** `>= 4.5:1` normal text contrast and `>= 3:1` UI component contrast in both light and dark modes; errors/statuses pair color with icons and text.
- **Text Scaling Reflow:** Zero clipped text or `RenderFlex` / horizontal overflow up to `200%` text scaling (`320px` minimum viewport width).

---

## 7. Open Product Questions (For Gate 2 Review)

- [ ] `<List any product trade-offs requiring explicit user sign-off, or "None — ready for Gate 2 approval.">`
