# Design System & Component Catalog — {{PROJECT_NAME}}

- **Status:** `Locked (Approved via /dev/design-system Workbench)`
- **Selected Direction:** `{{WINNING_THEME_NAME}}` ({{WINNING_THEME_RATIONALE}})
- **Client Path:** `apps/{{APP_NAME}}/`
- **Dev Workbench Route:** `/dev/design-system` *(dev/debug builds only)*

> **Mandate for All Feature Builders & Reviewers:** Every screen in `apps/{{APP_NAME}}/` must consume semantic tokens from the theme layer and compose UI from the shared component catalog below. Never hardcode raw hex colors, arbitrary border radii, or duplicate primitive buttons/inputs/cards inside feature directories. When a genuinely reusable new primitive is needed, add it to the shared catalog and register it in `/dev/design-system` and this file.

---

## 1. Visual Identity & Structural Axes

- **Aesthetic Summary:** {{AESTHETIC_SUMMARY}}
- **Corner Geometry:** Small `{{RADIUS_SM}}` | Medium `{{RADIUS_MD}}` | Large `{{RADIUS_LG}}` | Pill `999px`
- **Depth & Borders:** `{{BORDER_WIDTH}}` stroke, elevation strategy: `{{ELEVATION_STYLE}}`
- **Spacing & Density:** Base unit `{{SPACE_UNIT}}` (`{{DENSITY_LABEL}}` multiplier)
- **Motion:** Fast `{{DURATION_FAST}}ms` | Standard `{{DURATION_NORMAL}}ms` (honors reduced-motion)

---

## 2. Semantic Color Tokens (WCAG 2.1 AA Verified)

| Semantic Role | Light Mode | Dark Mode | Usage |
| :--- | :--- | :--- | :--- |
| `background` / `surface` | `{{LIGHT_SURFACE}}` | `{{DARK_SURFACE}}` | Page canvas and primary cards |
| `surfaceContainer` | `{{LIGHT_SURFACE_ALT}}` | `{{DARK_SURFACE_ALT}}` | Secondary containers, filter bars, skeletons |
| `onSurface` (Primary Text) | `{{LIGHT_TEXT}}` | `{{DARK_TEXT}}` | Headings and body copy (`>= 4.5:1` contrast) |
| `onSurfaceVariant` (Muted) | `{{LIGHT_TEXT_MUTED}}` | `{{DARK_TEXT_MUTED}}` | Supporting metadata and helper labels (`>= 4.5:1`) |
| `primary` / `onPrimary` | `{{LIGHT_PRIMARY}}` / `{{LIGHT_ON_PRIMARY}}` | `{{DARK_PRIMARY}}` / `{{DARK_ON_PRIMARY}}` | Primary CTAs, active selection indicators |
| `secondary` | `{{LIGHT_SECONDARY}}` | `{{DARK_SECONDARY}}` | Tonal chips, secondary actions |
| `outline` | `{{LIGHT_OUTLINE}}` | `{{DARK_OUTLINE}}` | Card hairlines, input borders, dividers |
| `error` / `onError` | `{{LIGHT_ERROR}}` / `{{LIGHT_ON_ERROR}}` | `{{DARK_ERROR}}` / `{{DARK_ON_ERROR}}` | Validation errors, destructive confirmations |

---

## 3. Typography Hierarchy

| Role | Family | Size / Line Height | Weight / Tracking | Usage |
| :--- | :--- | :--- | :--- | :--- |
| `display` / `headline` | `{{HEADING_FONT}}` | `{{HEADLINE_SIZE}}` | `{{HEADLINE_WEIGHT}}` | Screen titles and hero metrics |
| `title` | `{{HEADING_FONT}}` | `{{TITLE_SIZE}}` | `600` | Card titles, dialog headers |
| `body` | `{{BODY_FONT}}` | `{{BODY_SIZE}}` | `400` | Primary reading copy and form inputs |
| `label` / `caption` | `{{BODY_FONT}}` | `{{LABEL_SIZE}}` | `500` | Buttons, badges, timestamps |

---

## 4. Reusable Component Catalog Inventory

Feature builders must import and compose these shared components rather than recreating ad-hoc equivalents:

| Category | Component / Widget | Path | Supported Variants & States |
| :--- | :--- | :--- | :--- |
| **Theme & Tokens** | `{{THEME_PROVIDER_OR_EXTENSION}}` | `{{THEME_PATH}}` | Light/Dark schemes, radii, spacing, motion |
| **Buttons** | `{{BUTTON_COMPONENT}}` | `{{UI_DIR}}/{{BUTTON_FILE}}` | `primary`, `secondary`, `outline`, `destructive`, `loading`, `disabled` |
| **Inputs** | `{{TEXT_FIELD_COMPONENT}}` | `{{UI_DIR}}/{{INPUT_FILE}}` | Label, helper text, inline error, prefix/suffix icons |
| **Cards & Surfaces** | `{{CARD_COMPONENT}}` | `{{UI_DIR}}/{{CARD_FILE}}` | Static container, interactive tap target, selected state |
| **Badges & Chips** | `{{BADGE_COMPONENT}}` | `{{UI_DIR}}/{{BADGE_FILE}}` | `neutral`, `success`, `warning`, `error`, filter chips |
| **Feedback States** | `{{STATE_COMPONENTS}}` | `{{UI_DIR}}/{{STATES_FILE}}` | Skeleton loader, Empty CTA card, Retryable Error banner, Offline banner |
| **Navigation Shell** | `{{NAV_SHELL_COMPONENT}}` | `{{UI_DIR}}/{{NAV_FILE}}` | Compact `<600px` bottom bar <-> `>=600px` rail/sidebar |

---

## 5. App Launcher Icon

- **Selected Concept:** `{{ICON_CONCEPT_NAME}}` ({{ICON_STYLE_SUMMARY}})
- **Adaptive / Maskable Backdrop:** `{{ICON_BG_HEX}}`
- **Exported Platform Targets:** *(Generated via `_agents/skills/image-asset-generator/scripts/process_images.py --preset flutter-launcher-icon` or web icon targets)*
  - Android: `apps/{{APP_NAME}}/android/app/src/main/res/mipmap-*/` + `mipmap-anydpi-v26/ic_launcher.xml`
  - iOS / macOS: `AppIcon.appiconset/`
  - Web: `favicon.png` & `icons/Icon-{192,512}.png` (+ maskable variants)
