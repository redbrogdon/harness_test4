---
name: design-system-workbench
description: Brainstorms 10 distinct multi-axis UI themes, builds a zero-dependency reusable component catalog, and mounts a live interactive /dev/design-system workbench (with 10-theme switcher, light/dark toggle, 100%-200% text scaling, viewport simulator, and WCAG contrast badges) so the user can view, remix, and lock the app's look and feel before feature swarms build screens.
---

# Design System & 10-Theme Component Workbench (`design-system-workbench`)

Establishes an application's visual identity and reusable UI primitive catalog **before** parallel feature builders construct screens—using a **zero-dependency, in-app `/dev/design-system` workbench** where the user can interactively flip through **10 distinct candidate themes**, toggle Light/Dark modes and UX states, drag text scaling up to `200%`, and lock a winning (or remixed) design system into `docs/design-system.md`.

---

## When to Run This Skill

- **Recommended Milestone 0 (Right After `kickoff-new-project`):** Whenever a new Flutter (`apps/<name>/`) or React (`apps/<name>/`) client is scaffolded, run this skill before `swarm-build-loop` builds feature screens.
- **Visual Refresh / Rebrand:** Whenever the user wants to explore new visual themes or audit/expand the shared component catalog in an existing app.

---

## Stage 1: Vibe Interview & 10-Theme Matrix (`product-ux-designer`)

1. **Brief Vibe Discovery (2–3 Questions Max via `ask_question`; Skip-Friendly):**
   - **Emotional Tone & Reference Feel:** (e.g., calm/editorial, crisp productivity, warm tactile journal, bold athletic, clinical/high-trust, playful consumer).
   - **Information Density & Primary Surface Mode:** Compact data-dense vs. airy editorial; Light-first, Dark-first, or equal parity.
   - **Visual Exploration Mode:** Ask if the user wants to jump **straight into the live interactive 10-theme `/dev/design-system` code workbench** (fastest, recommended) or *also* generate static concept mockups first (if requested, invoke `generate_image` in **2 safe batches of 5**—never 10 image generations in a single burst).
   - *(If the user skips or selects defaults, proceed immediately with the full 10-archetype spread below, tailoring preset names and the Section 7 Domain Hero Slice directly from the kickoff pitch.)*

2. **Design 10 Genuinely Distinct Candidate Themes (Never Mere Hue Swaps):**
   Every theme in the 10-theme lineup must vary **six structural design axes** simultaneously so the user is judging real design philosophies rather than 10 shades of the same template:

   | Axis | What Must Vary Across the 10 Presets |
   | :--- | :--- |
   | **1. Color & Surface Architecture** | Distinct Light **and** Dark palettes—varying canvas warmth (warm parchment, cool mist, crisp white, slate, OLED ink) and semantic accents (`primary`, `secondary`, `surface`, `error`), all meeting **WCAG 2.1 AA (`>= 4.5:1` text, `>= 3:1` UI)**. |
   | **2. Typography Character** | Distinct heading/body hierarchy, font-family stacks, weight contrast (`500` vs `700`/`800`), and letter-spacing/tracking (`-0.03em` tight editorial vs. `0` humanist vs. tabular numeric accents). |
   | **3. Corner & Shape Geometry** | Span from `0px–2px` architectural/Swiss sharp -> `6px–8px` crisp technical -> `12px–14px` modern balanced -> `20px–999px` soft organic / pill controls. |
   | **4. Depth, Borders & Elevation** | Span from flat `1px` hairline borders (`0` shadow) -> subtle tonal surface steps -> crisp `1.5px` high-contrast strokes -> soft elevated shadows. |
   | **5. Spacing & Density Multiplier** | Span across `compact` (`0.85x`), `comfortable` (`1.0x`), and `airy` (`1.15x–1.2x`) padding/gap rhythms. |
   | **6. Motion Timing & Curve** | Span from brisk `120ms` crisp ease-out -> balanced `200ms` standard curve -> expressive `280ms` gentle deceleration (always respecting system reduced-motion). |

   **Recommended 10-Archetype Starting Spread (Tailor Names & Palettes to the App's Domain):**
   1. *Crisp Editorial* (warm paper canvas, high-contrast ink, tight serif/sans hierarchy, `4px` corners, hairline borders)
   2. *Nordic Calm* (cool mist surfaces, muted sage/slate accents, airy `1.15x` spacing, `14px` corners, tonal depth)
   3. *Precision Linear* (neutral zinc surfaces, cobalt/indigo accent, compact `0.88x` density, `6px` corners, `1px` crisp borders)
   4. *Warm Terracotta* (sandstone light / espresso dark, clay & amber accents, comfortable spacing, `16px` organic radii)
   5. *Botanical Studio* (soft cream / deep forest surfaces, emerald & moss tokens, balanced `12px` radii, soft elevation)
   6. *High-Contrast Brutalist* (pure monochrome + electric signal accent, `0px` corners, `2px` structural borders, bold headings)
   7. *Playful Tactile* (bright friendly primaries, pill `999px` buttons & `20px` cards, generous touch padding, lively motion)
   8. *Clinical Clarity* (ice-white / deep navy surfaces, trustworthy teal/cyan accents, ultra-legible humanist proportions, `8px` radii)
   9. *Midnight Obsidian* (OLED-friendly deep charcoal/black + luminous violet/cyan accents, crisp low-glare dark parity, `10px` radii)
   10. *Solar Minimalist* (warm alabaster / graphite surfaces, monochrome text with single golden/ochre focal action, airy layout)

---

## Stage 2: Zero-Dependency Token Engine & Core Component Catalog

Delegate implementation to `flutter-builder` or `react-builder` using **zero external gallery packages** (pure Flutter SDK or pure React + CSS custom properties):

### Option A: Flutter Client (`apps/<app_name>/`)
1. Start from `_agents/skills/design-system-workbench/resources/flutter_design_workbench.dart`:
   - Place `AppDesignTokens` (`ThemeExtension<AppDesignTokens>`) and the 10 `DesignThemePreset` definitions in `lib/ui/core/themes/` (`design_tokens.dart`, `theme_presets.dart`, `app_theme.dart`).
   - Build reusable, documented, accessible core widgets in `lib/ui/core/ui/` reading exclusively from `Theme.of(context).colorScheme`, `Theme.of(context).textTheme`, and `AppDesignTokens.of(context)`.
   - Place the interactive workbench screen in `lib/ui/core/workbench/design_system_workbench_screen.dart` and register `/dev/design-system` inside `lib/routing/app_router.dart` **strictly guarded by `if (kDebugMode)`** (plus a debug-only icon button in the home app bar so the user can jump in with one tap).

### Option B: React Client (`apps/<app_name>/`)
1. Start from `_agents/skills/design-system-workbench/resources/react_design_workbench.tsx`:
   - Place `DesignThemePreset` types, CSS custom property mappers, and the 10 presets in `src/shared/theme/` (`tokens.ts`, `themePresets.ts`, `theme.css`).
   - Build reusable, accessible primitive components in `src/shared/ui/` consuming semantic CSS variables (`var(--ds-surface)`, `var(--ds-primary)`, `var(--ds-radius-md)`, `var(--ds-space-unit)`)—never hardcoded hex values.
   - Mount `/dev/design-system` **strictly behind development guards** (`import.meta.env.DEV` in Vite; `process.env.NODE_ENV === 'development'` returning `notFound()` in production for Next.js).

### Mandatory 7-Section Component Catalog in the Workbench
Every `/dev/design-system` workbench must render these seven interactive sections so the user can judge all 10 themes comprehensively:
1. **Palette, Typography & Launcher Icon Concepts:** Semantic color swatches displaying **live WCAG contrast ratios** (`>= 4.5:1 AA` pass/fail badges), Display/Headline/Title/Body/Label/Caption specimens, and **2 lightweight theme-matched launcher icon concepts** composed directly in Flutter/React code using the active preset's colors, corner geometry, and borders (zero image-API burst during 10-theme brainstorming).
2. **Buttons & Actions:** Primary, Secondary, Outline/Tonal, Ghost, Destructive, and `48x48dp` / `44x44px` Icon Buttons (honoring the active `Idle` / `Loading` / `Disabled` workbench state).
3. **Inputs & Selection Controls:** Labeled Text Input (showing helper copy and inline error state when toggled), Search/Filter bar, Switch, Checkbox, and Segmented Control / Filter Chips.
4. **Surfaces, Cards & Badges:** Elevated/Bordered Card, Interactive Tappable Card, Status Badges (`Success`, `Warning`, `Error`, `Neutral`), and Key-Value / List Item rows.
5. **All 5 UX Feedback States:** Loading Skeleton shimmer/placeholder, Empty-State CTA Card, Retryable Error Banner, Offline/Cached Indicator Banner, and a live Modal Dialog / Bottom Sheet trigger button.
6. **Adaptive Navigation Preview:** Compact mobile bottom bar vs. medium/expanded navigation rail/sidebar preview.
7. **Domain Hero Slice (App-Specific Preview):** One realistic miniature widget/card tailored to the user's actual app (e.g., a *Daily Habit Streak Card* for a habit app, or a *Field Note Entry Card* for a notes app) so the user evaluates all 10 themes against their real product context!

---

## Stage 3: Live Review, Launcher Icon Candidates & Human Sign-Off Gate

1. **Verify Baseline Quality First:**
   - Run formatter, static analyzer (`flutter analyze` / `tsc --noEmit` + `eslint`), and unit/widget/component checks (`pumpScreenMatrix` / Playwright) so all 10 themes have zero `RenderFlex` overflows, zero horizontal scrollbars, and passing WCAG AA contrast ratios before presenting to the user.
2. **Launch Locally & Present to User:**
   - Start the local client (or provide the exact single command + clickable localhost URL to `/dev/design-system`) and walk the user through the **Workbench Inspector Bar**:
     - **Theme Dropdown + `< Prev` / `Next >` Stepper:** Cycle effortlessly across all **10 candidate themes** (`1/10` .. `10/10`).
     - **Light / Dark Mode Toggle:** Verify parity in both brightness modes.
     - **State Matrix Toggle:** Flip every catalog component between `Idle`, `Loading`, `Disabled`, `Error`, and `Offline`.
     - **Text Scale Slider (`100%` -> `200%`):** Test accessibility reflow live.
     - **Viewport Frame (`390px` / `768px` / `Full`) & Platform Toggle (`iOS` / `Android` / `macOS`).**
3. **HARD STOP — Theme Sign-Off & Launcher Icon Selection:**
   - Ask the user to pick a winning theme (`#1`–`#10`) **or request a remix** (e.g., *"Use #5 Botanical's palette with #3 Precision's `6px` corners and compact spacing"*), and note which launcher icon direction(s) resonated.
   - Iterate via hot-reload / HMR until the user explicitly approves the theme and component catalog.
   - **Generate & Select Raster App Launcher Icon (Recommended Before Locking M0):** Using the locked (or top 1–2 shortlisted) theme palette and icon direction, invoke `generate_image` in a single safe batch of **2–4 square (`1:1`) candidates** (prompting the central emblem to stay inside the inner `65%` safe zone on a clean uniform outer backdrop). Present the candidates to the user to pick a winner (or skip/defer if they prefer keeping default icons for now).

---

## Stage 4: Lock Winner, Export Launcher Icons, Document `docs/design-system.md` & Commit

Once the user approves:
1. **Set Default App Theme:** Promote the approved (or remixed) preset as the application's default `ThemeData` / root CSS theme variables. Keep `/dev/design-system` intact behind its `kDebugMode` / `DEV` guard so new shared components added in future milestones can be previewed in the same workbench (you may either retain all 10 presets in the dev-only workbench file or trim to the locked winner per user preference).
2. **Apply Cross-Platform App Launcher Icons (When Selected in Stage 3):**
   - **Flutter:** Export Android legacy + adaptive v26 icons/XML, opaque RGB iOS `AppIcon.appiconset`, macOS HIG squircles, and Web favicon/maskable icons in one verified pass via `_agents/skills/image-asset-generator/SKILL.md`:
     ```bash
     uv run _agents/skills/image-asset-generator/scripts/process_images.py \
       --preset flutter-launcher-icon \
       --input "/absolute/path/to/winning_icon.png" \
       --app-dir "apps/<app_name>"
     ```
   - **React:** Export favicon and PWA icon sizes (`32x32`, `192x192`, `512x512`) into `apps/<app_name>/public/` via `process_images.py --target ...`.
3. **Write `docs/design-system.md`:** Populate `docs/design-system.md` from `_agents/skills/design-system-workbench/resources/DESIGN_SYSTEM.template.md` documenting:
   - Locked semantic color tokens (Light & Dark), typography scale, corner radii, border/elevation strategy, spacing rhythm, motion tokens, and chosen launcher icon concept/paths.
   - Complete **Reusable Component Inventory** (exact file paths and public APIs in `lib/ui/core/ui/` or `src/shared/ui/`) so all downstream `swarm-plan-spec` and `swarm-build-loop` agents reuse catalog primitives instead of inventing ad-hoc styles.
4. **Update Ledger & Commit:** Record completion of the Design System milestone in `docs/PROGRESS.md` and commit cleanly via `_agents/skills/git-commit-workflow/SKILL.md`.
