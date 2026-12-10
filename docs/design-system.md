# Design System & Component Catalog — Todo

- **Status:** `Locked (Approved via /dev/design-system Workbench & Issue #1)`
- **Selected Direction:** `Warm Sage Paper` (Preset `#01` — calm warm stone paper surfaces, deep botanical sage primary, warm terracotta secondary accent, `14px` corners, `1.0px` hairline borders, `1.0x` comfortable rhythm)
- **Client Path:** `apps/todo_app/`
- **Dev Workbench Route:** `/dev/design-system` *(debug builds only, guarded by `if (kDebugMode)`)*

> **Mandate for All Feature Builders & Reviewers:** Every screen in `apps/todo_app/` must consume semantic tokens from `Theme.of(context).colorScheme`, `Theme.of(context).textTheme`, and `AppDesignTokens.of(context)`, and compose UI from the shared component catalog below. Never hardcode raw hex colors, arbitrary border radii, or duplicate primitive buttons/inputs/cards inside feature directories.

---

## 1. Visual Identity & Structural Axes

- **Aesthetic Summary:** Calm tactile paper-and-ink Material 3 design pairing warm alabaster/stone surfaces in Light Mode (and warm charcoal in Dark Mode) with botanical sage primaries, terracotta secondary accents, and crisp `1.0px` hairline card framing.
- **Corner Geometry:** Small `8px` (`radiusSm`) | Medium `14px` (`radiusMd`) | Large `20px` (`radiusLg`) | Pill `999px` (`radiusPill`)
- **Depth & Borders:** `1.0px` hairline stroke (`outlineVariant` on cards, `outline` on interactive controls/inputs for `>= 3:1` WCAG 1.4.11 contrast), elevation strategy: flat tonal separation (`0.0dp` harsh drop shadows)
- **Spacing & Density:** Base scale `4 / 8 / 16 / 24 / 32dp` (`1.0x` comfortable multiplier)
- **Motion:** Fast `120ms` | Standard `200ms` | Gentle `260ms` (`Curves.easeOutCubic`; collapses to `Duration.zero` via `AppDesignTokens.resolveMotion` when `MediaQuery.disableAnimationsOf(context)` is `true`)

---

## 2. Semantic Color Tokens (WCAG 2.1 AA Verified)

| Semantic Role | Light Mode (`Warm Paper`) | Dark Mode (`Warm Charcoal`) | Usage |
| :--- | :--- | :--- | :--- |
| `surface` | `#F9F8F4` | `#141614` | Primary scaffold canvas |
| `surfaceContainerLowest` | `#FFFFFF` | `#1B1E1B` | Elevated task cards & modal sheets |
| `surfaceContainerLow` | `#F3F1EA` | `#1E221E` | Sidebar / rail & filter bar background |
| `surfaceContainer` | `#ECE9DF` | `#242924` | Skeleton placeholders & subtle inset containers |
| `surfaceContainerHigh` | `#E4E0D4` | `#2D332D` | Selected/hovered task surface |
| `onSurface` (Primary Text) | `#1C1E1B` | `#ECEBE5` | Headings and active task titles (`> 15:1` contrast) |
| `onSurfaceVariant` (Muted) | `#525750` | `#B9BEB6` | Notes previews, timestamps, completed task titles (`>= 7.0:1`) |
| `primary` / `onPrimary` | `#2E6651` / `#FFFFFF` | `#8FD4B6` / `#083324` | Primary CTAs, checked checkbox fill, active indicator (`>= 6.7:1`) |
| `primaryContainer` / `onPrimaryContainer` | `#D4EBDF` / `#0E3224` | `#194D3A` / `#D4EBDF` | Active filter pills, selected master-detail card tint |
| `secondary` / `onSecondary` | `#8C5338` / `#FFFFFF` | `#E8B197` / `#421F0E` | Subtle warm accent badges & celebration icons |
| `outline` | `#757A72` | `#8C9189` | Unchecked checkbox borders & resting input borders (`>= 3.5:1`) |
| `outlineVariant` | `#D6D2C7` | `#383D38` | `1.0dp` hairline card borders & subtle dividers |
| `error` / `onError` | `#B3261E` / `#FFFFFF` | `#F2B8B5` / `#601410` | Inline validation errors, destructive confirmations |
| `errorContainer` / `onErrorContainer` | `#F9DEDC` / `#410E0B` | `#8C1D18` / `#F9DEDC` | Error banners & recovery cards |

---

## 3. Typography Hierarchy

| Role | Family | Weight / Tracking | Usage |
| :--- | :--- | :--- | :--- |
| `headlineSmall` | System / Roboto | `w600` / `-0.02em` | Screen titles (`"Todo"`, `"Task details"`) |
| `titleMedium` | System / Roboto | `w600` / `-0.01em` | Empty-state headings, dialog titles, section headers |
| `bodyLarge` | System / Roboto | `w500` / `0` | Task row titles (with `TextDecoration.lineThrough` when completed) |
| `bodyMedium` | System / Roboto | `w400` / `0` | Notes previews, full task notes, form inputs |
| `labelLarge` | System / Roboto | `w600` / `0.01em` | Buttons, filter pills, count badges |
| `bodySmall` | System / Roboto | `w400` / `0` | Active-count subtitle, soft character counters, local timestamps |

---

## 4. Reusable Component Catalog Inventory

Feature builders must import and compose these shared components rather than recreating ad-hoc equivalents:

| Category | Component / Widget | Path | Supported Variants & States |
| :--- | :--- | :--- | :--- |
| **Theme & Tokens** | `AppDesignTokens`, `AppTheme`, `DesignThemePreset` | `apps/todo_app/lib/ui/core/themes/` | `Warm Sage Paper` default Light/Dark schemes, radii, spacing, motion, WCAG contrast helpers |
| **Buttons** | `AppButton` | `apps/todo_app/lib/ui/core/ui/app_button.dart` | `primary`, `secondary`, `outline`, `destructive`, `isLoading`, disabled, `>= 48x48dp` targets |
| **Cards & Surfaces** | `AppCard` | `apps/todo_app/lib/ui/core/ui/app_card.dart` | Static container, interactive tap target (`Semantics` outside `InkWell`), selected highlight |
| **Inputs** | `AppTextField` | `apps/todo_app/lib/ui/core/ui/app_text_field.dart` | Label, hint, helper text, inline error, `outline` resting borders (`>= 3:1`) |
| **Badges & Chips** | `AppStatusBadge` | `apps/todo_app/lib/ui/core/ui/app_status_badge.dart` | `neutral`, `primary`, `accent`, `success`, `error` |
| **Modal Safety** | `canOpenModalFrom`, `popOwnModalRoute` | `apps/todo_app/lib/utils/modal_safety.dart` | Route-scoped safe-pop guards preventing root GoRouter double-pop races |
| **Workbench** | `DesignSystemWorkbenchScreen` | `apps/todo_app/lib/ui/core/workbench/design_system_workbench_screen.dart` | Debug-only `/dev/design-system` 10-theme & 7-section interactive catalog |

---

## 5. App Launcher Icon

- **Selected Concept:** `Stacked Ritual` (Three minimalist warm-paper horizontal checklist rows — completed botanical sage checkmark, active terracotta ring, and pending sage outline — centered in the inner `62%` safe zone on a uniform `#D4EBDF` sage-mint backdrop)
- **Adaptive / Maskable Backdrop:** `#D4EBDF` (sampled median corner RGB via `process_images.py --preset flutter-launcher-icon`)
- **Exported Platform Targets:**
  - Android: `apps/todo_app/android/app/src/main/res/mipmap-*/ic_launcher*.png` + `mipmap-anydpi-v26/ic_launcher.xml`
  - iOS: `apps/todo_app/ios/Runner/Assets.xcassets/AppIcon.appiconset/` (15 opaque RGB PNGs)
  - macOS: `apps/todo_app/macos/Runner/Assets.xcassets/AppIcon.appiconset/` (7 HIG squircle PNGs)
  - Web: `apps/todo_app/web/favicon.png` & `apps/todo_app/web/icons/Icon-{192,512}.png` (+ maskable variants)
