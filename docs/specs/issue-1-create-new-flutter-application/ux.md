# UX Specification: `Todo App (Local-Only Flutter Client)`

- **Feature Slug:** `issue-1-create-new-flutter-application`
- **Status:** `Approved (Gate 2)`
- **Target Clients:** `apps/todo_app/` (`Flutter` — Android, iOS, macOS, Web; standalone `package:material_ui/material_ui.dart` + `go_router`)
- **Companion Contract:** [`contract.md`](./contract.md)

---

## 1. Problem Statement & User Stories

### Primary User Goal
Give everyday users a calm, fast, and tactile personal task list (`Todo`) that opens instantaneously, stores everything privately on-device with zero sign-in or backend setup, and makes capturing, completing, reviewing, and tidying tasks feel genuinely pleasant across phone, tablet, desktop, and web.

### User Stories & Acceptance Criteria

- **US-1 (View & Filter Tasks):** As a user, I want to view my tasks and filter them by `All`, `Active`, or `Completed` so that I can focus on what needs doing now or review what I have finished.
  - *Given* I open the app at `/` with saved tasks, *When* the initial local read completes, *Then* I see a concise header summary (e.g., `"3 tasks remaining"` or `"All caught up"`), a 3-way filter control (`All`, `Active`, `Completed`), and my tasks sorted deterministically with active tasks first (newest `createdAt` on top) followed by completed tasks (most recently `completedAt` on top, tie-broken by `id` ascending).
  - *Given* I select `Active` or `Completed`, *When* the filter changes, *Then* the list updates immediately, the URL query updates to `/?filter=active` or `/?filter=completed`, and an empty filter shows a tailored, encouraging empty state rather than a blank screen.

- **US-2 (Add a New Task):** As a user, I want to add a new task with a title and optional notes in seconds so that I never lose a thought.
  - *Given* I tap the primary `"New task"` action (or `"Add your first task"` in the empty state), *When* the Create Task modal opens, *Then* focus moves automatically to the Title input (`1..120` chars, single-line) with an optional multi-line Notes input (`0..2000` chars) below it.
  - *Given* I enter a valid title (and optional notes) and press `Enter` or tap `"Add task"`, *When* persistence succeeds, *Then* the modal closes safely, focus returns to the trigger button, and the new active task appears at the top of the list (if the `Completed` filter was active, the view switches to `All` or displays a `"Task added"` snackbar with a `"View"` action so the new task is never silently hidden).
  - *Given* I submit a blank/whitespace-only title or exceed `120` characters (or `2,000` characters in notes), *When* validation runs, *Then* the modal stays open and displays the inline field error `"Enter a title up to 120 characters."` or `"Notes must be 2,000 characters or fewer."` directly under the offending field without losing my typed text.

- **US-3 (Toggle Completion):** As a user, I want to check off or reopen a task with a single tactile tap so that finishing work feels rewarding and reversible.
  - *Given* an active task in the list or detail view, *When* I tap its `48x48dp` completion checkbox, *Then* `isCompleted` toggles immediately, the task displays a checked indicator, muted ink, and subtle strikethrough on the title (paired with a semantic screen-reader state change), `completedAt` is recorded, and the list re-sorts smoothly (instantly when reduced motion is enabled).
  - *Given* I am viewing the `Active` filter and check off a task, *When* the item moves out of the `Active` list, *Then* a non-blocking snackbar (`"Task completed"` with an `"Undo"` button) lets me reverse an accidental tap immediately.

- **US-4 (Inspect & Edit a Task):** As a user, I want to open any task to read its full notes, update its title or notes, or toggle its status so that tasks can evolve as details change.
  - *Given* I tap a task row (outside its checkbox and delete button), *When* navigation resolves to `/todos/:todoId`, *Then* I see the task's completion toggle, editable Title field, editable multi-line Notes field, local-time `Created` / `Updated` metadata (and `Completed` time when completed), a `"Save changes"` primary button (enabled when dirty), and a `"Delete task"` action.
  - *Given* I modify Title or Notes and tap `"Save changes"`, *When* `updateTodo` succeeds, *Then* the changes persist locally, the list view reflects the updated text immediately, and on Compact/Medium viewports navigation returns to `/` (on Expanded split view, the inspector remains open with a subtle `"Saved"` confirmation).
  - *Given* I have unsaved edits in `/todos/:todoId` and press Back or select another task, *When* navigation is requested, *Then* a confirmation dialog (`"Discard unsaved changes?"` with `"Keep editing"` and `"Discard"`) protects against accidental data loss.

- **US-5 (Delete a Task with Undo):** As a user, I want to delete an unwanted task with an immediate Undo safety net so that tidying my list is fast and stress-free.
  - *Given* any task row or `/todos/:todoId`, *When* I tap the accessible `"Delete"` action, *Then* `deleteTodo` removes the task immediately, navigates back to `/` if triggered from the detail route, and shows a snackbar `"Task deleted"` with an `"Undo"` action button.
  - *Given* the `"Task deleted"` snackbar is visible, *When* I tap `"Undo"`, *Then* `restoreTodos` re-inserts the exact snapshot (preserving original `id`, timestamps, and completion state) in its original sorted position.

- **US-6 (Clear Completed Tasks):** As a user, I want to clear all completed tasks at once after a quick confirmation so that my list stays tidy over time.
  - *Given* at least one completed task exists (`completedCount > 0`), *When* I tap `"Clear completed"`, *Then* a confirmation dialog (`"Clear N completed tasks?"` with `"Cancel"` and `"Clear"`) appears with focus trapped inside the dialog.
  - *Given* I confirm `"Clear"`, *When* `clearCompleted` succeeds, *Then* all completed tasks are removed, focus restores safely, and a snackbar `"N completed tasks cleared"` with `"Undo"` allows restoring the entire batch via `restoreTodos`.

- **US-7 (Non-Destructive Recovery on Corrupted Storage):** As a user, if local storage data ever becomes unreadable, I want a calm, clear recovery path that never wipes my data without my explicit consent.
  - *Given* `fetchTodos()` returns `STORAGE_CORRUPTED`, *When* `/` or `/todos/:todoId` renders, *Then* the app displays a calm recovery state with `"Your saved tasks could not be read. Retry or reset local data to start fresh."`, a primary `"Retry"` button, and a secondary `"Reset local data"` button.
  - *Given* I tap `"Reset local data"`, *When* the confirmation dialog appears and I explicitly confirm `"Reset data"`, *Then* `resetCorruptedStorage()` quarantines the unreadable payload safely and initializes a clean empty list.

---

## 2. Information Architecture & Routing

| Screen / View | Route Path / Deep Link | Auth Guard | Entry Triggers | Back / Exit Behavior |
| :--- | :--- | :--- | :--- | :--- |
| `TodoListScreen` | `/` (optional `?filter=all\|active\|completed`; invalid values normalize safely to `all`) | `Public` *(strictly local-only, no auth)* | App launch, `"Back to tasks"` recovery CTA, filter selection | Root screen; system back exits app on mobile. |
| `CreateTodoModal` | Modal overlay on `/` *(scrollable bottom sheet on `<600px`; centered scrollable dialog on `>=600px`)* | `Public` | `"New task"` FAB / rail button, Empty-state `"Add your first task"` CTA | Dismiss via `Cancel`, `Escape`, scrim tap, or system back using route-scoped safe-pop helper; restores focus to trigger element. Prompts `"Discard draft?"` only if title or notes has unsaved text. |
| `TodoDetailScreen` | `/todos/:todoId` *(validates `:todoId` via `TodoValidator.isValidId`; rejects reserved segments `new`, `create`, `edit`, `dev`)* | `Public` | Tapping any task row, browser/OS deep link | Compact/Medium (`<840px`): pops to `/` (preserving `?filter=` if navigated from list, or `go('/')` if entered via deep link). Expanded (`>=840px`): displays right-hand detail inspector beside the list; close action returns to `/`. Prompts `"Discard unsaved changes?"` if form is dirty. |
| `NotFoundScreen` | Unknown paths (`GoRouter.errorBuilder`) or invalid/missing `/todos/:todoId` | `Public` | Malformed URL, reserved segment, or deep link to a deleted task ID | `"Back to tasks"` primary button navigates cleanly to `/`. |

### Routing & Navigation Invariants
- **Horizontal Feature Isolation:** Route builders inject semantic callbacks (`onSelectTodo`, `onFilterChanged`, `onBackToList`) into screens so UI widgets never import or call `context.go(...)` directly.
- **Parameterized State Synchronization:** `TodoDetailScreen` is keyed with `ValueKey<String>(todoId)` and reloads its form state in `didUpdateWidget` whenever `:todoId` changes (essential for Expanded master-detail switching and browser forward/back).
- **Safe Modal Popping:** All modal sheets and confirmation dialogs dismiss via a route-scoped safe-pop helper (`final route = ModalRoute.of(context); if (route == null || !route.isCurrent || route.isFirst) return; Navigator.of(context).pop(result);`) to prevent double-pop crashes on rapid taps.
- **Zero Debug Clutter in Release:** No authentication routes, onboarding walls, or `"Local-Only Storage"` banners appear anywhere in the navigation flow.

---

## 3. Exhaustive Screen State Matrix

Every screen and interactive region implements all five states explicitly. **Local-Only Invariant:** Because this application operates 100% on-device with zero network calls, **offline is the native happy path**—never show `"Offline"` warnings, `"Local-Only Storage"` banners, byte meters, or internal record-cap counters during normal use. The **Offline / Degraded** column therefore governs local persistence I/O failures, capacity ceilings, and storage corruption.

| Screen / Component | Initial / Loading | Empty / First-Run | Populated (Happy Path) | Validation / Storage Error | Offline / Degraded |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `TodoListScreen` (`/`) | Calm skeleton placeholder list (4 rounded shimmer/tonal card placeholders matching task row height) while `fetchTodos()` resolves; filter controls disabled until loaded; zero full-screen blocking spinners on subsequent refreshes. | **First-Run (`total == 0`):** Centered warm checklist icon, heading `"Plan your day with ease"`, concise subtitle `"Capture tasks as they come to mind and check them off at your own pace."`, and primary CTA `"Add your first task"`.<br>**Empty Filter (`total > 0`, filtered `== 0`):** For `Active`: check-circle icon + `"All caught up"` + `"Show all tasks"` / `"New task"`. For `Completed`: `"No completed tasks yet"` + `"View active tasks"`. | Scrollable list of task cards showing leading `48x48dp` checkbox, single-line or 2-line wrapped title, optional 1-line truncated notes preview (ellipsis), and trailing `48x48dp` delete icon button. Header shows active-count summary (`"N tasks remaining"` / `"1 task remaining"` / `"All caught up"`). When `completedCount > 0`, displays a subtle `"Clear completed"` action. Single-tap toggle updates smoothly; delete & clear-completed trigger non-blocking Undo `SnackBar`. | **`STORAGE_LIMIT_REACHED`:** Dismissible warning banner/snackbar with `"Task limit reached. Delete or clear completed tasks to add more."`<br>**`STORAGE_IO_ERROR` (on mutation):** Non-blocking error snackbar `"Could not save changes on this device. Please try again."` keeping existing list state intact. | **Offline:** Native happy path (zero warning banners; full CRUD works identically offline).<br>**Degraded (`STORAGE_CORRUPTED`):** Full-view calm recovery card displaying `"Your saved tasks could not be read. Retry or reset local data to start fresh."` with primary `"Retry"` and secondary `"Reset local data"` (requires explicit confirmation dialog).<br>**Degraded (`STORAGE_IO_ERROR` on load):** Retryable error card with `"Could not save changes on this device. Please try again."` and `"Retry"` CTA. |
| `CreateTodoModal` (Sheet / Dialog) | Opens immediately with zero loading delay; auto-focuses Title field. While submitting (`createTodo` in flight), primary `"Add task"` button shows inline `16dp` progress indicator and inputs lock to prevent double-submit. | Blank Title field (`"What needs to be done?"`) and optional blank Notes field (`"Add details or notes (optional)"`). Soft character count helper appears only when approaching limits (`>= 100/120` on title or `>= 1800/2000` on notes) to keep the form visually calm. | User enters title (pasted newlines/tabs automatically collapsed to spaces on input) and optional multi-line notes; submits via `Enter` from Title or `"Add task"` button; modal closes cleanly and new task appears at top of active items. | **`VALIDATION_FAILED`:** Inline error beneath Title (`"Enter a title up to 120 characters."`) or Notes (`"Notes must be 2,000 characters or fewer."`) with error icon + `Semantics` live announcement; typed input preserved.<br>**`STORAGE_LIMIT_REACHED`:** Inline error banner inside modal (`"Task limit reached. Delete or clear completed tasks to add more."`). | **Offline:** Native happy path.<br>**Degraded (`STORAGE_IO_ERROR`):** Inline retryable error banner inside modal (`"Could not save changes on this device. Please try again."`) keeping user's draft text intact so they can tap `"Add task"` again without retyping. |
| `TodoDetailScreen` (`/todos/:todoId`) | Skeleton card matching title field, notes block, and metadata row while `getTodoById(todoId)` resolves. On `"Save changes"` in flight, Save button shows inline progress indicator and disables duplicate taps. | **Expanded (`>=840px`) No Selection State (`/`):** Calm right-pane placeholder showing subtle document icon + `"Select a task to view or edit details"`.<br>If task exists with empty notes, Notes field shows placeholder `"Add notes..."`. | Displays completion toggle pill/row (`Active` / `Completed` with local completion timestamp), editable Title field, editable multi-line Notes field, local `Created` and `Updated` timestamps, primary `"Save changes"` button (enabled only when dirty), and destructive `"Delete task"` button. | **`VALIDATION_FAILED`:** Inline error under Title (`"Enter a title up to 120 characters."`) or Notes (`"Notes must be 2,000 characters or fewer."`), preserving unsaved edits.<br>**`NOT_FOUND`:** Renders calm Not-Found state (`"This task could not be found. It may have been deleted."`) with `"Back to tasks"` CTA. | **Offline:** Native happy path.<br>**Degraded (`STORAGE_CORRUPTED`):** Renders calm non-destructive recovery state (`"Your saved tasks could not be read. Retry or reset local data to start fresh."`) with `"Retry"` and `"Back to tasks"` / confirmation-gated `"Reset local data"`.<br>**Degraded (`STORAGE_IO_ERROR`):** Inline retryable error banner preserving unsaved edits so user can retry saving. |
| Confirmation Dialogs (`ClearCompleted`, `ResetStorage`, `DiscardChanges`) | N/A (instant local presentation). While destructive action is executing, confirm button shows inline spinner and blocks duplicate submission. | N/A (invoked only when relevant items or unsaved changes exist). | Concise title, plain-language consequence summary, `"Cancel"` (or `"Keep editing"`) secondary button, and explicit action button (`"Clear"`, `"Reset data"`, or `"Discard"`). | If `clearCompleted` or `resetCorruptedStorage` returns `STORAGE_IO_ERROR`, dialog closes or surfaces inline error banner `"Could not save changes on this device. Please try again."` with Retry. | **Offline:** Native happy path.<br>**Degraded:** Errors never silently swallow user intent; user is informed clearly and can retry. |
| `NotFoundScreen` (Unknown Route / Invalid ID) | N/A (renders synchronously on route mismatch). | Centered compass/task icon, heading `"Task not found"`, canonical copy `"This task could not be found. It may have been deleted."`, and primary `"Back to tasks"` button routing to `/`. | N/A | N/A | Works identically offline with zero network assumptions. |

### Canonical Error Copy Alignment (`contract.md` Section 3B.6)
All UI surfaces map `TodoException.code` strictly to the contract's human-safe messages—never rendering raw exceptions, stack traces, storage keys, or raw JSON:
- `VALIDATION_FAILED`: `"Enter a title up to 120 characters."` / `"Notes must be 2,000 characters or fewer."`
- `NOT_FOUND`: `"This task could not be found. It may have been deleted."`
- `STORAGE_LIMIT_REACHED`: `"Task limit reached. Delete or clear completed tasks to add more."`
- `STORAGE_CORRUPTED`: `"Your saved tasks could not be read. Retry or reset local data to start fresh."`
- `STORAGE_IO_ERROR`: `"Could not save changes on this device. Please try again."`

---

## 4. Responsive Layout & Breakpoints

Layouts adapt fluidly across all supported targets (Android, iOS, macOS, Web) and are verified mechanically via `pumpScreenMatrix(...)` across `320x568`, `390x844`, `844x390` (landscape with `viewInsetsBottom: 320` soft keyboard), `768x1024`, `1024x768`, and `1440x900` at up to `200%` text scaling:

- **Compact (`< 600px` — Mobile Portrait & Narrow Split-Screen):**
  - Single-column scrollable layout (`CustomScrollView` / `ListView`) with `16dp` horizontal screen padding and `SafeArea` insets.
  - Top `AppBar` with `"Todo"` title and active-count subtitle; full-width 3-segment filter control (`All`, `Active`, `Completed`) placed inside the scrollable header area so phone landscape (`844x390`) and `200%` text scaling never pin oversized chrome over the viewport.
  - Primary `"New task"` `FloatingActionButton.extended` (collapsing cleanly to an icon-only FAB with tooltip `"New task"` at narrow widths `< 360px` or `>= 150%` text scale to prevent crowding) anchored bottom-end with bottom list padding (`88dp`) so the last task row is never obscured.
  - **Create:** Scrollable `showModalBottomSheet(isScrollControlled: true)` respecting `MediaQuery.viewInsetsOf(context).bottom` so inputs and the `"Add task"` button stay visible above the soft keyboard.
  - **Detail / Edit:** Pushed full-screen `/todos/:todoId` view with standard leading Back button and scrollable form body.

- **Medium (`600px – 839px` — Tablet Portrait / Foldable / Narrow Desktop):**
  - Compact `NavigationRail` (`80dp` width) on the leading edge providing `All`, `Active`, and `Completed` destinations (with accessible tooltips and labels) plus a leading `"New task"` FAB in the rail header.
  - Main task list constrained to a comfortable reading column (`max-width: 680px`, centered with `24dp` horizontal gutters).
  - **Create:** Centered scrollable `Dialog` (`max-width: 520px`) with generous padding (`24dp`).
  - **Detail / Edit:** Pushed `/todos/:todoId` view constrained to `max-width: 680px`, centered inside the workspace next to the rail (or full-width sheet with clear Back header).

- **Expanded (`>= 840px` — Desktop / Wide Web / Tablet Landscape):**
  - Persistent extended `NavigationRail` / sidebar (`220px–240px` width) displaying app title `"Todo"`, prominent `"New task"` `FilledButton.icon`, and `All`, `Active`, and `Completed` navigation destinations with live count badges.
  - **Master-Detail Split Workspace:**
    - **Left Master Pane** (`flex: 5`, min `340px`, max `520px`): Active-count summary, `"Clear completed"` action when applicable, and scrollable task list with clear selected-row highlight (`secondaryContainer` / `primaryContainer` tint + leading accent indicator) matching the active `:todoId`.
    - **Right Detail / Edit Pane** (`flex: 6`, constrained inner form `max-width: 640px`): Renders `TodoDetailScreen` bound directly to `/todos/:todoId` (or the calm `"Select a task to view or edit details"` placeholder when on `/`).
  - **Create:** Centered scrollable `Dialog` (`max-width: 520px`), with `Escape` to dismiss and focus restored to `"New task"`.

---

## 5. Design Tokens & Theme Parity (Light & Dark)

### Visual Direction: **"Warm Sage Paper"**
A calm, tactile Material 3 aesthetic pairing warm stone/paper surfaces with deep botanical sage primaries, gentle terracotta secondary accents, hairline card dividers, and generous breathing room. Every feature widget consumes **exclusively** `Theme.of(context).colorScheme`, `Theme.of(context).textTheme`, and `AppDesignTokens.of(context)` (`ThemeExtension<AppDesignTokens>`)—zero hardcoded hex literals inside screens or widgets.

### Semantic Color Roles (WCAG 2.1 AA Verified in Both Modes)

| Semantic Role (`ColorScheme`) | Light Mode (`Warm Paper`) | Dark Mode (`Warm Charcoal`) | Usage & Contrast Guarantee |
| :--- | :--- | :--- | :--- |
| `surface` | `#F9F8F4` | `#141614` | Primary scaffold canvas |
| `surfaceContainerLowest` | `#FFFFFF` | `#1B1E1B` | Elevated task cards & modal sheets |
| `surfaceContainerLow` | `#F3F1EA` | `#1E221E` | Sidebar / rail & filter bar background |
| `surfaceContainer` | `#ECE9DF` | `#242924` | Skeleton placeholders & subtle inset containers |
| `surfaceContainerHigh` | `#E4E0D4` | `#2D332D` | Selected/hovered task surface |
| `onSurface` | `#1C1E1B` | `#ECEBE5` | Primary headings & active task titles (`> 14:1` contrast) |
| `onSurfaceVariant` | `#525750` | `#B9BEB6` | Notes previews, timestamps, completed task titles (`>= 7.0:1` contrast) |
| `primary` | `#2E6651` | `#8FD4B6` | Primary CTA, checked checkbox fill, active indicator |
| `onPrimary` | `#FFFFFF` | `#083324` | Label/icon on `primary` (`>= 6.7:1` Light / `>= 10.8:1` Dark) |
| `primaryContainer` | `#D4EBDF` | `#194D3A` | Active filter pill, selected master-detail card tint |
| `onPrimaryContainer` | `#0E3224` | `#D4EBDF` | Text/icon on `primaryContainer` (`>= 9.2:1`) |
| `secondary` | `#8C5338` | `#E8B197` | Subtle warm accent (e.g., celebration icons, highlight chips) |
| `onSecondary` | `#FFFFFF` | `#421F0E` | Text/icon on `secondary` (`>= 5.9:1`) |
| `outline` | `#757A72` | `#8C9189` | Unchecked checkbox borders & focused outlines (`>= 3.5:1` UI contrast) |
| `outlineVariant` | `#D6D2C7` | `#383D38` | `1dp` hairline card borders & subtle dividers |
| `error` | `#B3261E` | `#F2B8B5` | Inline validation text, destructive actions |
| `onError` | `#FFFFFF` | `#601410` | Text/icon on `error` (`>= 5.8:1`) |
| `errorContainer` | `#F9DEDC` | `#8C1D18` | Error banner background |
| `onErrorContainer` | `#410E0B` | `#F9DEDC` | Error banner text & icon (`>= 8.0:1`) |

### `AppDesignTokens` (`ThemeExtension<AppDesignTokens>`)
- **Spacing Scale:** `spaceXs = 4`, `spaceSm = 8`, `spaceMd = 16`, `spaceLg = 24`, `spaceXl = 32` (comfortable `1.0x` rhythm; `12dp` vertical gap between task cards).
- **Corner Geometry:** `radiusSm = 8` (checkboxes, chips), `radiusMd = 14` (task cards, text inputs), `radiusLg = 20` (dialogs, bottom sheets), `radiusPill = 999` (segmented filter pills & status badges).
- **Elevation & Depth:** Tonal surface separation (`surfaceContainerLowest` cards over `surface` canvas) paired with a crisp `1.0dp` `outlineVariant` hairline border and `0` harsh drop shadows, giving a clean paper-and-ink feel in both Light and Dark modes.

### Typography & Hierarchy (`TextTheme`)
- **App / Page Title (`headlineSmall`, `w600`):** `"Todo"`, `"Task details"`.
- **Section / Empty-State Heading (`titleMedium`, `w600`):** Empty-state titles, dialog headings, task detail header.
- **Task Title (`bodyLarge`, `w500`):** Active task titles (`onSurface`); completed task titles use `onSurfaceVariant` + `TextDecoration.lineThrough` (paired with checked icon and semantic state).
- **Notes Preview & Body (`bodyMedium`, `w400`):** Single-line ellipsis preview in list cards (`maxLines: 1` at `100%` scale, wrapping safely up to `2` lines without clipping); full multi-line body in detail/edit view.
- **Controls & Badges (`labelLarge`, `w600`):** Buttons, filter segments, count badges (using tabular figures where numeric counts appear).
- **Supporting Metadata (`bodySmall`, `w400`):** Active-count subtitle, character-limit counter (only when approaching max), local `Created` / `Updated` / `Completed` timestamps.

### Motion & Feedback
- **Standard Durations:** `motionFast = 120ms` (hover/press state, checkbox check), `motionStandard = 200ms` (filter list transitions, completion styling), `motionGentle = 260ms` (modal bottom sheet / dialog enter-exit) using `Curves.easeOutCubic`.
- **Reduced Motion Compliance:** Every animated widget (`AnimatedContainer`, `AnimatedOpacity`, `AnimatedSwitcher`, `AnimatedCrossFade`) reads `MediaQuery.disableAnimationsOf(context)` and collapses durations to `Duration.zero` when reduced motion is enabled.

---

## 6. Accessibility Checklist (WCAG 2.1 Level AA)

- **Semantics & Landmarks:**
  - Every task row exposes a clear, predictable accessibility tree:
    1. Checkbox `Semantics`: `"Mark '<title>' as complete"` (or `"Mark '<title>' as active"` when already completed) with `checked: item.isCompleted`.
    2. Task body `Semantics`: `"<title>. <Completed|Active>. <notes preview if present>. Open details"` (`button: true`).
    3. Delete button `Semantics`: `"Delete '<title>'"` (`button: true`, tooltip `"Delete task"`).
  - Page titles use `Semantics(header: true)`. Decorative empty-state and placeholder icons are wrapped in `ExcludeSemantics`.
  - Dynamic feedback (filter changes, task added/deleted, validation errors, and Undo confirmations) uses `SemanticsService.announce` / live-region semantics where appropriate so screen-reader users receive immediate confirmation without losing focus.
- **Keyboard & Focus Order:**
  - Deterministic top-to-bottom, leading-to-trailing Tab sequence: Header / Navigation Rail (`New task`, `All`, `Active`, `Completed`) -> `"Clear completed"` (when visible) -> Task rows (Checkbox -> Task body -> Delete button) -> FAB (on Compact).
  - Inside `CreateTodoModal`, Title auto-focuses on open; pressing `Enter` on Title submits immediately; `Tab` moves to Notes -> `Cancel` -> `Add task`; `Escape` dismisses cleanly.
  - All modal dialogs and bottom sheets trap keyboard/screen-reader focus while open and restore focus to the triggering control when dismissed.
  - Visible high-contrast focus rings (`>= 3:1` contrast against adjacent surfaces) on all interactive controls for Web and macOS keyboard users.
- **Touch Target Minimums:**
  - Every interactive element (checkboxes, task delete icon buttons, filter segments, `"Clear completed"`, `"New task"`, modal close/action buttons) enforces at least `48x48dp` hit area (`44x44px` minimum on Web) with `>= 8dp` visual separation between adjacent controls (`checkbox` vs. `row tap` vs. `delete button`).
- **Contrast & Non-Color Cues:**
  - Normal text maintains `>= 4.5:1` contrast and UI components/borders maintain `>= 3:1` contrast in both Light and Dark themes.
  - Completed state never relies on color alone: it combines a filled checkmark icon, `TextDecoration.lineThrough`, and `"Completed"` semantic status.
  - Validation and storage errors pair an explicit error icon (`Icons.error_outline`) with plain-language text copy.
- **Text Scaling Reflow (`100%` – `200%`):**
  - Zero `RenderFlex` overflow or clipped text from `320px` width up to `1440px` at `200%` `TextScaler`:
    - Filter controls wrap or switch to horizontally scrollable/compact labels without clipping text.
    - Action bars (`"Cancel"` / `"Add task"`, `"Save changes"` / `"Delete task"`, header summary + `"Clear completed"`) use `Wrap` or adaptive column fallback when horizontal space is constrained.
    - Modal sheets and dialogs wrap form content in `SingleChildScrollView` so `200%` text scaling + open soft keyboard (`viewInsetsBottom: 320`) remains 100% scrollable and usable.

---

## 7. Open Product Questions (For Gate 2 Review)

- [ ] **Gate 1 + Gate 2 Topology & Identity:** Confirm initializing the workspace with `apps/todo_app/` (Flutter multi-platform targeting Android, iOS, macOS, Web, display name `Todo`, strictly local-only persistence, zero backend/Firebase components) and cleaning up starter harness files (`TEMPLATE_PLAN.md`, `_agents/scripts/harness_sandbox.py`).
- [ ] **Visual Theme Approach:** Approve building V1 directly with the **"Warm Sage Paper"** Light & Dark Material 3 theme specified in Section 5, or would you like to first explore the interactive 10-theme `/dev/design-system` workbench (`design-system-workbench`) before locking the final palette?
- [ ] **V1 Scope Boundaries:** Confirm keeping V1 delightfully focused on core TODO tracking (title, optional notes, complete/reopen, filter `All`/`Active`/`Completed`, edit detail view, delete with Undo, clear completed with confirmation & Undo) and deferring search, due dates, reminders, and priority tags to a follow-up issue.
