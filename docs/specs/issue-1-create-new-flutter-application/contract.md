# System & API Contract: `Todo App (Local-Only Flutter Client)`

- **Feature Slug:** `issue-1-create-new-flutter-application`
- **Status:** `Locked (Gate 2)`
- **Impacted Components:** `apps/todo_app/` *(new Flutter multi-platform client; Gate 1 workspace initialization of `AGENTS.md`, `README.md`, `docs/PROGRESS.md`, `_agents/plugins.json`, and removal of harness-only `TEMPLATE_PLAN.md` + `_agents/scripts/harness_sandbox.py`)*. `packages/`, `services/`, `agents/`, and `firebase/` are `N/A`.
- **Companion UX Spec:** [`ux.md`](./ux.md)
- **Companion Schema:** `N/A` *(strictly local-only Flutter client; zero-codegen immutable Dart 3.14+ domain models live directly in `apps/todo_app/lib/domain/models/`)*.

---

## 1. Architecture & Boundary Decision Record (ADR)

### 1.1 Gate 1 + Gate 2 Topology Proposal
This repository is currently in uninitialized starter-template mode (`AGENTS.md` contains harness kickoff instructions and zero application directories exist). Approving this specification locks both **Gate 1 (Workspace Topology)** and **Gate 2 (Feature Contract)**:
1. **Create Client App (`apps/todo_app/`):** Multi-platform Flutter 3.50+ / Dart 3.14+ client targeting Android, iOS, macOS, and Web (`flutter create --org com.example --project-name todo_app apps/todo_app`), display name `Todo`, with `android:allowBackup="false"` in `AndroidManifest.xml`.
2. **Initialize Workspace Metadata:** Enable `dart-mcp` in `_agents/plugins.json`; rewrite root `AGENTS.md`, `README.md`, and `docs/PROGRESS.md` for the active project; remove harness-only `TEMPLATE_PLAN.md` and `_agents/scripts/harness_sandbox.py`.
3. **Single-Package Dart Layout:** Because only one Dart/Flutter package (`apps/todo_app/`) is in scope, no root Dart Pub Workspace `pubspec.yaml` is required yet. If `packages/shared_models/` or a Dart Cloud Run service is introduced later, link packages via a root `workspace:` `pubspec.yaml` with zero path refactors.

### 1.2 Compute & Persistence Split
- **Local-Only On-Device Persistence (`apps/todo_app/`):** Issue #1 explicitly requests a simple local-only Flutter TODO tracker with no backend. All persistence runs on-device using `shared_preferences` (`SharedPreferencesAsync`) wrapped behind an abstract `LocalStorageService` interface and a `TodoRepository` single source of truth.
  - **Client Architecture:** Official Flutter layered **MVVM + Command** (`ChangeNotifier` / `ValueNotifier`, disposal-safe `Command0` / `Command1`, sealed `Result<T>` (`Ok<T> | Error<T>`), explicit constructor DI + `AppDependencies extends InheritedWidget`, `go_router`, standalone `package:material_ui/material_ui.dart`, zero `dart:io` imports, zero codegen packages such as `build_runner`/`freezed`/`json_serializable`, and zero third-party state-management frameworks).
  - **Future Migration Path:** Because ViewModels depend exclusively on `TodoRepository` (returning `Result<T>`) and `TodoRepository` depends on `LocalStorageService`, migrating to local SQLite (`drift`/`sqflite`) or adding optional Cloud Firestore sync later requires only swapping or decorating the data layer with zero ViewModel or UI rewrites.
- **Firebase Client Essentials (`firebase/`):** `N/A — Strictly Local-Only Architecture`. No Firebase Auth, App Check, Cloud Firestore, Cloud Storage, Hosting, Crashlytics, or Firebase AI Logic is provisioned or referenced.
- **Serverless Backend (`services/`):** `N/A — Strictly Local-Only Architecture`. No custom REST/SSE endpoints, third-party API secrets, webhooks, Cloud Tasks, or Cloud Scheduler jobs are needed.
- **AI Agent (`agents/`):** `N/A — Strictly Local-Only Architecture`. No multi-turn LLM orchestration, tool-calling loops, or Google ADK evaluation pipelines are in scope.

### 1.3 Local Development & Verification Strategy
- **Zero Emulators / External Ports Required:** The application runs 100% offline with zero network calls.
- **Runtime Configuration:** Launch locally from `apps/todo_app/` via `flutter run --dart-define-from-file=config/dev.json` (`APP_ENV=dev`, `APP_DISPLAY_NAME=Todo`, committed template at `config/dev.example.json`).
- **Deterministic Test Doubles (`package:checks` `^0.4.0`):**
  - Unit and repository tests inject an in-memory `FakeLocalStorageService` capable of seeding raw JSON strings (valid, corrupted, oversized, unsupported schema version) and simulating platform I/O failures.
  - ViewModel and widget tests inject either `LocalTodoRepository(storage: FakeLocalStorageService())` or `FakeTodoRepository` (zero `mockito`).
  - Multi-viewport layout & accessibility verification runs via `pumpScreenMatrix(...)` across phone portrait (`320x568`, `390x844`), phone landscape (`844x390`), `200%` text scaling, open soft keyboard (`viewInsetsBottom: 320`), tablet (`768x1024`, `1024x768`), desktop (`1440x900`), light/dark themes, and `iOS`/`android`/`macOS` platforms, plus `flutter build web --no-pub` to mechanically verify zero `dart:io` imports.

---

## 2. Authentication, Authorization & Trust Boundary

- **Required Client Headers (HTTP / SSE):** `N/A — Strictly Local-Only Architecture` (no outbound network requests).
- **Identity & Tenant Scoping:** `N/A — Single-User Local Device Scope` (all todos are scoped to the local app sandbox on the user's device; no authentication or cross-user IDOR boundary exists).
- **On-Device Trust Boundary (Untrusted Local Storage & Route Input):**
  1. **Pre-Decode & Pre-Encode Size Guards:** Treat every string read from `SharedPreferencesAsync` (or Web `localStorage`/IndexedDB) as untrusted input. Enforce `raw.length > maxEnvelopeBytes` *before* calling `utf8.encode(raw)`, and verify exact UTF-8 byte length `<= 2_097_152` bytes (`2 MiB`) *before* calling `jsonDecode(raw)`. Enforce the same `2 MiB` ceiling before writing.
  2. **Strict JSON Key Whitelists & Prototype Hygiene:** Reject any decoded JSON object containing unexpected keys or dangerous keys (`__proto__`, `constructor`, `prototype`). Enforce explicit runtime type checks and bounds on every field inside `fromJson`; catch `FormatException`, `TypeError`, and unexpected `Object` failures as typed `TodoErrorCode.storageCorrupted`.
  3. **Non-Destructive Corruption Recovery & Bounded Quarantine:** Never silently wipe corrupted storage on startup. Require explicit user confirmation to reset, preserve the corrupted payload under a sanitized quarantine key (`todo_items_v1_corrupt_<epochMs>`), and prune quarantine keys to at most `3` retained snapshots.
  4. **Android Auto Backup Disabled:** Set `android:allowBackup="false"` in `apps/todo_app/android/app/src/main/AndroidManifest.xml` so local-only user notes are never silently uploaded to cloud backup.
  5. **Parameterized Route & Modal Safety:** Validate `:todoId` path parameters and `?filter=` query parameters strictly at the `GoRouter` boundary (rejecting reserved segments `new`, `create`, `edit`, `dev`, dot segments, and malformed IDs). Key parameterized detail screens with `ValueKey<String>(todoId)` and update state in `didUpdateWidget`. Close all modal bottom sheets and dialogs via a route-scoped safe-pop helper (`final route = ModalRoute.of(context); if (route == null || !route.isCurrent || route.isFirst) return; Navigator.of(context).pop(result);`).
  6. **Human-Safe Error Surface:** Never expose raw exception messages, stack traces, storage keys, or raw JSON payloads in end-user UI copy; map all failures through `TodoErrorCode` (Section 3B.6).

---

## 3A. Cloud Firestore & Storage Schema (For `firebase-rules-specialist`)

`N/A — Strictly Local-Only Architecture.` Per Section 1 ADR, Issue #1 uses on-device persistence exclusively (see Section 3B). No `firebase/firestore.rules`, `firebase/storage.rules`, or `firebase/firestore.indexes.json` files are created.

---

## 3B. On-Device Local Persistence Schema & Client Contract (`apps/todo_app/`)

### 3B.1 Storage Keys & Versioned JSON Envelope
- **Primary Storage Key:** `todo_items_v1`
- **Quarantine Backup Keys (On Explicit Reset After Corruption):** `todo_items_v1_corrupt_<epochMs>` (key segments strictly matching `^[a-zA-Z0-9_-]{1,64}$`; max `3` quarantine backups retained, oldest pruned on subsequent resets).
- **Empty / First-Run Behavior:** If `readString('todo_items_v1')` returns `null`, treat the store as an empty v1 collection (`<TodoItem>[]`) without writing until the first mutation.
- **Canonical JSON Envelope (`schemaVersion: 1`):**
  ```json
  {
    "schemaVersion": 1,
    "items": [
      {
        "id": "todo_0196a1b2c3d4_8f3a1b2c9d0e4f5a",
        "title": "Buy groceries",
        "notes": "Milk, eggs, and sourdough bread",
        "isCompleted": false,
        "createdAt": "2026-12-10T14:30:00.000Z",
        "updatedAt": "2026-12-10T14:30:00.000Z",
        "completedAt": null
      }
    ]
  }
  ```
- **Allowed Envelope Keys (Strict Whitelist):** `{'schemaVersion', 'items'}`.
- **Allowed `TodoItem` Keys (Strict Whitelist):** `{'id', 'title', 'notes', 'isCompleted', 'createdAt', 'updatedAt', 'completedAt'}`.

### 3B.2 Internal Anti-DoS Safety Rails
- **Max Serialized Envelope Size:** `2_097_152` UTF-8 bytes (`2 MiB`), verified before `utf8.encode` (`raw.length > 2_097_152`) and on exact encoded UTF-8 byte count (`utf8.encode(raw).length > 2_097_152`) on both read and write.
- **Max Item Count:** `1_000` items. Creating or restoring items beyond `1_000` returns `TodoErrorCode.storageLimitReached`. Updating, toggling, deleting, and clearing completed items remain permitted even at capacity.
- **UI Presentation Invariant:** Keep storage caps and key formats strictly internal engineering safeguards—do **not** display `"Local-Only Storage"` banners, byte meters, or item-quota counters during normal operation; surface an actionable error only if a limit is actually reached.

### 3B.3 Entity Schema & Validation Bounds (`TodoItem`)

| Field | JSON Type | Required | Mutable on Update? | Validation & Bounds | On Violation |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `schemaVersion` *(envelope)* | `int` | Yes | **No** | Exact integer `1` (reject `double`/`String`/`bool`) | `STORAGE_CORRUPTED` |
| `items` *(envelope)* | `array` | Yes | Yes | JSON array of `0..1000` valid `TodoItem` objects with unique `id` values | `STORAGE_CORRUPTED` (on read) / `STORAGE_LIMIT_REACHED` (on create/restore) |
| `id` | `string` | Yes | **No (Immutable)** | `^[a-zA-Z0-9_-]{1,64}$`; must not be a reserved segment (`new`, `create`, `edit`, `dev`); unique across `items` | `STORAGE_CORRUPTED` (on read) / `VALIDATION_FAILED` (on caller input) |
| `title` | `string` | Yes | Yes | On input: collapse pasted `\r`/`\n`/`\t` to single spaces and `.trim()`, then require `1..120` UTF-16 code units and reject remaining ASCII control chars (`0x00–0x1F`, `0x7F`). On read (`fromJson`): require trimmed `1..120` code units with zero ASCII control chars (`0x00–0x1F`, `0x7F`). | `VALIDATION_FAILED` (on input) / `STORAGE_CORRUPTED` (on read) |
| `notes` | `string` | Yes *(defaults to `""` on create)* | Yes | Normalized via `.trim()`; `0..2000` UTF-16 code units; `\n` allowed; reject NUL (`\u0000`) and non-newline/tab control chars | `VALIDATION_FAILED` (on input) / `STORAGE_CORRUPTED` (on read) |
| `isCompleted` | `bool` | Yes | Yes | Strict JSON boolean (`true` or `false`) | `STORAGE_CORRUPTED` |
| `createdAt` | `string` | Yes | **No (Immutable)** | ISO-8601 UTC timestamp (`DateTime.tryParse` succeeds and ends with `Z` / explicit UTC offset, normalized `.toUtc()`) | `STORAGE_CORRUPTED` |
| `updatedAt` | `string` | Yes | Yes *(auto-updated to UTC now on create/edit/toggle)* | ISO-8601 UTC timestamp (clock-skew tolerant on read: do not reject if `updatedAt < createdAt` due to device clock adjustment) | `STORAGE_CORRUPTED` |
| `completedAt` | `string \| null` | Yes *(nullable value)* | Yes *(set to UTC now when `isCompleted` transitions `false -> true`; set to `null` when `true -> false`)* | Must be valid ISO-8601 UTC string when `isCompleted == true`; must be `null` when `isCompleted == false` | `STORAGE_CORRUPTED` |

- **ID Generation Strategy:** Generated client-side with `dart:math` `Random.secure()` (Web-safe, zero external UUID dependency): `todo_<12-char-utc-ms-hex>_<16-char-random-hex>` (34 chars total, guaranteed valid against `^[a-zA-Z0-9_-]{1,64}$` and collision-free against reserved route segments).

### 3B.4 Deterministic Filter, Sort Order & Concurrency Contract
- **Filters (`TodoFilter` enum):**
  - `all` (query value: `all`, default) — all items.
  - `active` (query value: `active`) — items where `!item.isCompleted`.
  - `completed` (query value: `completed`) — items where `item.isCompleted`.
- **Deterministic Sort Order (`TodoItem.compareDisplayOrder`):**
  1. **Active before Completed:** `isCompleted == false` sorts before `isCompleted == true`.
  2. **Within Active:** `createdAt` descending (newest created task appears at the top immediately after adding).
  3. **Within Completed:** `completedAt` descending (most recently completed task at the top of completed items, falling back to `updatedAt` descending).
  4. **Deterministic Tie-Breaker:** `id` ascending (lexicographic) so ordering is 100% stable even when two items share an identical millisecond timestamp.
- **Non-Poisoning Serialized Write Queue:**
  - `LocalTodoRepository` chains every mutating call (`createTodo`, `updateTodo`, `toggleTodo`, `deleteTodo`, `restoreTodos`, `clearCompleted`, `resetCorruptedStorage`) through a single FIFO `Future<void>` queue.
  - Advancing the queue tail MUST catch `on Object` (never only `on Exception`) so any unexpected runtime `Error` in one call completes cleanly and never poisons subsequent queued writes.
- **Undo Support (`restoreTodos`):**
  - `deleteTodo(id)` returns `Ok<TodoItem>` containing the removed snapshot; `clearCompleted()` returns `Ok<List<TodoItem>>` containing all removed completed items.
  - `restoreTodos(items)` re-inserts the exact `TodoItem` snapshots preserving original `id`, `createdAt`, `updatedAt`, `completedAt`, and `isCompleted` (ignoring any item whose `id` already exists for idempotency, and enforcing the `1,000`-item / `2 MiB` safety caps).

### 3B.5 Dart Data-Layer Interfaces & Routes (`apps/todo_app/lib/`)

#### Service Interface (`lib/data/services/local_storage_service.dart`)
```dart
/// Low-level asynchronous key-value string storage abstraction.
abstract interface class LocalStorageService {
  /// Reads the raw string stored at [key], or `null` if absent.
  Future<String?> readString(String key);

  /// Persists [value] at [key].
  Future<void> writeString(String key, String value);

  /// Removes the entry at [key] if present.
  Future<void> remove(String key);

  /// Returns all stored keys visible to this storage namespace.
  Future<Set<String>> getKeys();
}
```
Implementations:
- `SharedPrefsLocalStorageService` (wraps `SharedPreferencesAsync` with `allowList` or prefix filtering; zero `dart:io`).
- `FakeLocalStorageService` (in-memory `Map<String, String>` with configurable failure hooks for deterministic tests).

#### Repository Interface (`lib/data/repositories/todo_repository.dart`)
```dart
/// Single source of truth for reading and mutating local [TodoItem] records.
abstract interface class TodoRepository {
  /// Loads and sorts all stored todos, returning [TodoErrorCode.storageCorrupted]
  /// without mutating storage if persisted bytes fail validation.
  Future<Result<List<TodoItem>>> fetchTodos();

  /// Fetches a single todo by [id], or [TodoErrorCode.notFound] if absent.
  Future<Result<TodoItem>> getTodoById(String id);

  /// Validates and persists a new incomplete todo.
  Future<Result<TodoItem>> createTodo({
    required String title,
    String notes = '',
  });

  /// Updates [title] and [notes] on an existing todo, refreshing `updatedAt`.
  Future<Result<TodoItem>> updateTodo({
    required String id,
    required String title,
    required String notes,
  });

  /// Toggles `isCompleted` on [id], setting or clearing `completedAt`.
  Future<Result<TodoItem>> toggleTodo(String id);

  /// Deletes [id] and returns the removed snapshot for Undo support.
  Future<Result<TodoItem>> deleteTodo(String id);

  /// Re-inserts previously deleted snapshots (idempotent by `id`) for Undo.
  Future<Result<List<TodoItem>>> restoreTodos(List<TodoItem> items);

  /// Deletes all completed todos and returns the removed snapshots for Undo.
  Future<Result<List<TodoItem>>> clearCompleted();

  /// Quarantines any unreadable raw payload (up to 3 retained backups) and
  /// initializes an empty v1 store after explicit user confirmation.
  Future<Result<void>> resetCorruptedStorage();
}
```

#### Declarative Routing Contract (`lib/routing/routes.dart` & `app_router.dart`)
- `/` (`Routes.todos`): Primary Todo list screen. Accepts optional query parameter `?filter=all|active|completed` (missing or unrecognized values normalize safely to `TodoFilter.all`). On Expanded viewports (`>=840px`), renders the master list with the calm no-selection inspector placeholder.
- `/todos/:todoId` (`Routes.todoDetail(String id, {TodoFilter? filter})`): Deep-linkable Todo detail/edit route. Validates `:todoId` via `TodoValidator.isValidId(id)` (rejecting reserved segments `new`, `create`, `edit`, `dev`, dot segments, and invalid characters). On Compact/Medium (`<840px`), renders as a pushed detail screen; on Expanded (`>=840px`), renders as the right-hand inspector pane in the master-detail workspace. Keyed with `ValueKey<String>(todoId)` with `didUpdateWidget` form synchronization; missing or invalid IDs render the Not-Found state (`"This task could not be found. It may have been deleted."`) with a `"Back to tasks"` CTA to `/`. Preserves active `?filter=` query parameter when navigating between `/` and `/todos/:todoId`.
- Create flow (`CreateTodoModal`): Modal overlay launched from `/` (`showModalBottomSheet` on `<600px`, centered `Dialog` on `>=600px`) dismissed strictly via the route-scoped safe-pop helper.
- Unknown paths (`GoRouter.errorBuilder`): Friendly Not-Found recovery view routing back to `/`.
- Horizontal feature isolation: Routing builders inject semantic navigation callbacks (`onSelectTodo`, `onFilterChanged`, `onBackToList`) into screens so widgets never call `context.go(...)` directly.

### 3B.6 Typed Error Envelope & UI Copy Contract (`lib/domain/models/todo_error.dart`)

`TodoException implements Exception` carries `TodoErrorCode code` and `String userMessage` (plus optional internal diagnostic `String? debugDetail` that is **never** rendered in UI widgets).

| `TodoErrorCode` (Wire / Enum Name) | Trigger Condition | Recoverable? | Canonical Human-Safe UI Copy |
| :--- | :--- | :--- | :--- |
| `VALIDATION_FAILED` (`TodoErrorCode.validationFailed`) | Empty/whitespace-only title, title `> 120` chars, control chars in title, notes `> 2000` chars, or malformed ID input | Yes (inline field error) | Title: `"Enter a title up to 120 characters."` / Notes: `"Notes must be 2,000 characters or fewer."` |
| `NOT_FOUND` (`TodoErrorCode.notFound`) | Target `id` does not exist on get/update/toggle/delete or invalid `/todos/:todoId` deep link | Yes (refresh / navigate back) | `"This task could not be found. It may have been deleted."` |
| `STORAGE_LIMIT_REACHED` (`TodoErrorCode.storageLimitReached`) | `createTodo` or `restoreTodos` would exceed `1,000` items or `2 MiB` serialized envelope size | Yes (delete or clear completed tasks) | `"Task limit reached. Delete or clear completed tasks to add more."` |
| `STORAGE_CORRUPTED` (`TodoErrorCode.storageCorrupted`) | Persisted bytes exceed `2 MiB`, invalid JSON, `schemaVersion != 1`, unknown/forbidden keys, invalid field types/bounds, or duplicate IDs | Yes (retry or explicit user-confirmed reset) | `"Your saved tasks could not be read. Retry or reset local data to start fresh."` |
| `STORAGE_IO_ERROR` (`TodoErrorCode.storageIoError`) | Underlying `SharedPreferencesAsync` platform exception or unexpected I/O error | Yes (retry action) | `"Could not save changes on this device. Please try again."` |

---

## 4. HTTP / Streaming API Contract (`services/<name>/`)

`N/A — Strictly Local-Only Architecture.` No Cloud Run services or HTTP/SSE endpoints are in scope for Issue #1 (see Section 1 ADR).

---

## 5. ADK Agent Contract (`agents/<name>/`)

`N/A — Strictly Local-Only Architecture.` No Google ADK agents or Vertex AI Agent Engine runtimes are in scope for Issue #1 (see Section 1 ADR).

---

## 6. Anti-Drift Amendment Log

| Date | Author Agent | Summary of Change | Breaking? (Gate 2 Re-Approval) |
| :--- | :--- | :--- | :--- |
| `2026-12-10` | `system-architect` | Initial Gate 1 + Gate 2 local-only Flutter TODO contract draft | N/A |
