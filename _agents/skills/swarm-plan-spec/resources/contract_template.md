# System & API Contract: `<Feature Name>`

- **Feature Slug:** `<feature-slug>`
- **Status:** `Draft | Locked (Gate 2)`
- **Impacted Components:** `apps/<client>/`, `packages/shared_models/`, `services/<service>/`, `agents/<agent>/`, `firebase/`
- **Companion UX Spec:** [`ux.md`](./ux.md)
- **Companion Schema:** `openapi.yaml` (if Python/Go/React) or `packages/shared_models/` (if Flutter + Dart Cloud Run)

---

## 1. Architecture & Boundary Decision Record (ADR)

- **Compute & Persistence Split:**
  - **Local-Only On-Device Persistence (`apps/<client>/`):** If no cloud backend is in scope, specify on-device storage (`shared_preferences` / versioned JSON / SQLite behind a `LocalStorageService` + repository interface), bounded storage footprint, and future migration path.
  - **Firebase Client Essentials:** Which Auth providers, App Check enforcement, Firestore collections, Storage buckets, or Firebase AI Logic calls are used directly from the client *(or `N/A` if local-only)*.
  - **Serverless Backend (`services/<name>/`):** Why custom Cloud Run compute is (or is not) needed (e.g., Secret Manager keys, privileged cross-user aggregation, webhooks, Cloud Tasks, Cloud Scheduler).
  - **AI Agent (`agents/<name>/`):** Why Google ADK (`agents-cli`) is (or is not) needed (e.g., multi-turn tool calling, `session.state`, `eval/` quality gates).
- **Local Development / Emulator Strategy:** Ports, environment variables (`USE_EMULATORS=true`, `FIREBASE_AUTH_EMULATOR_HOST`, local service port), seed data, or offline `Fake*` double assumptions.

---

## 2. Authentication, Authorization & Trust Boundary

- **Required Client Headers (HTTP / SSE):** *(Omit / mark `N/A` if strictly local-only.)*
  - `Authorization: Bearer <Firebase-ID-Token>`
  - `X-Firebase-AppCheck: <Firebase-App-Check-Token>`
- **Identity & Tenant Scoping:** How caller identity (`uid`, custom claims, org membership) is extracted and verified; explicit anti-IDOR ownership invariant (`caller.uid == resource.ownerId`).
- **On-Device Trust Boundary (When Local-Only / Offline-Cached):** Treat stored bytes (`shared_preferences`, `localStorage`, local files) as untrusted input—enforce raw serialized byte caps before `jsonDecode`, strict schema/field validation, non-destructive corruption recovery, and human-safe UI error copy (no raw stack traces or payloads).

---

## 3A. Cloud Firestore & Storage Schema (For `firebase-rules-specialist`)

*(Mark `N/A` and use Section 3B when the feature uses strictly local-only on-device persistence.)*

### 3A.1 Collection: `users/{userId}/<subcollection>/{docId}` (or top-level path)

| Field | Type | Required | Mutable on Update? | Validation & Size Bounds | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `ownerId` | `string` | Yes | **No (Immutable)** | `== request.auth.uid` | Owning Firebase Auth UID |
| `title` | `string` | Yes | Yes | `size() >= 1 && size() <= 120` | Human-readable item title |
| `status` | `string` | Yes | Yes | `in ['active', 'archived']` | Enumerated lifecycle state |
| `createdAt` | `timestamp` | Yes | **No (Immutable)** | `== request.time` on create | Creation server timestamp |
| `updatedAt` | `timestamp` | Yes | Yes | `== request.time` | Last modification server timestamp |

- **Granular Rules Matrix:**
  - `get`: `<e.g., request.auth != null && resource.data.ownerId == request.auth.uid>`
  - `list`: `<e.g., owner filter + request.query.limit != null && request.query.limit <= 50>`
  - `create`: `<keys().hasAll([...]) && keys().hasOnly([...]) + type/bound checks>`
  - `update`: `<diff(resource.data).affectedKeys().hasOnly(['title', 'status', 'updatedAt']) + immutability>`
  - `delete`: `<owner check or explicit false if soft-deleted>`
- **Composite Indexes (`firebase/firestore.indexes.json`):** List exact `(field, ASC/DESC)` tuples required by client/server queries.
- **Cloud Storage Paths (`firebase/storage.rules`):** Path template (`users/{userId}/uploads/{fileName}`), max bytes, and allowed `contentType` regex.

---

## 3B. On-Device Local Persistence Schema (When Local-Only / Offline-First)

*(Omit if all persistence lives in Cloud Firestore / Cloud Run.)*

- **Storage Key & Versioning:** `<e.g., feature_records_v1>` wrapping a top-level JSON envelope with `"schemaVersion": 1` (use yearly or bucketed shard keys such as `feature_history_YYYY_v1` for multi-year date-based logs rather than imposing tight `100`-day ceilings; default history retention to at least 1 year / `365` days).
- **Size & Count Caps (Internal Anti-DoS Safety Rails):** Maximum raw JSON size before `jsonDecode` (e.g., `2 MiB` per shard), max record count, and max string/list bounds per field. Treat storage caps and sharding as **internal engineering invariants**—do not surface noisy `"Local-Only Storage"` banners or internal limits in end-user UI unless explicitly requested.
- **Corruption & Concurrency Invariants:**
  - **Non-Destructive Corruption Recovery:** Malformed JSON or unsupported `schemaVersion` must return a typed `STORAGE_CORRUPTED` error without silently wiping or overwriting stored data; require explicit user confirmation before any destructive reset.
  - **Serialized Write Queue:** Chain mutating operations through a non-poisoning FIFO async queue so rapid concurrent taps never lose updates via read-modify-write races.
  - **Calendar / DST Safety (If Date-Based):** Represent local calendar days as canonical `YYYY-MM-DD` strings and perform date math via `DateTime.utc(y, m, d + delta)` rather than local `Duration(days: ...)` arithmetic; handle timezone travel / clock skew gracefully on read.

| Field | JSON Type | Required | Mutable on Update? | Validation & Bounds | On Violation |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `schemaVersion` | `int` | Yes | **No** | Must equal `1` | `STORAGE_CORRUPTED` |
| `id` | `string` | Yes | **No (Immutable)** | `^[a-zA-Z0-9_-]{1,64}$`, unique | `STORAGE_CORRUPTED` |
| `title` | `string` | Yes | Yes | Trimmed `1..80` chars | `VALIDATION_FAILED` |

---

## 4. HTTP / Streaming API Contract (`services/<name>/`)

*(Omit if feature uses client-direct Firebase SDKs exclusively; mirror in `openapi.yaml` or `packages/shared_models/` when active.)*

### `POST /v1/<resource>`
- **Auth:** Bearer Firebase ID Token + App Check required.
- **Request JSON:**
  ```json
  {
    "title": "string (1..120 chars)"
  }
  ```
- **Success Response (`201 Created`):**
  ```json
  {
    "id": "string",
    "ownerId": "string",
    "title": "string",
    "createdAt": "2026-01-01T00:00:00Z"
  }
  ```
- **Standard Error Envelope (`400 | 401 | 403 | 404 | 409 | 422 | 429 | 500`):**
  ```json
  {
    "error": {
      "code": "VALIDATION_FAILED",
      "message": "Human-safe summary",
      "details": {}
    }
  }
  ```

---

## 5. ADK Agent Contract (`agents/<name>/`)

*(Include only when an ADK agent is in scope.)*
- **Entrypoint & Invocation Mode:** Sync turn vs. SSE streaming events.
- **Typed Tool Signatures:** Function names, parameter types, authorization source (`ToolContext`), and structured dict return shapes (`{"status": "success" | "error", ...}`).
- **Session State Keys:** Explicit `user:*`, `app:*`, `temp:*`, and session-scoped keys read/written.
- **Required `eval/` Scenarios:** Happy-path trajectories, tool-selection checks, and adversarial refusal cases.

---

## 6. Anti-Drift Amendment Log

| Date | Author Agent | Summary of Change | Breaking? (Gate 2 Re-Approval) |
| :--- | :--- | :--- | :--- |
| `<YYYY-MM-DD>` | `system-architect` | Initial contract draft | N/A |
