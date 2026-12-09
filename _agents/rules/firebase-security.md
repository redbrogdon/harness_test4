---
trigger: glob
globs: "**/*.rules,**/firebase.json,**/firestore.indexes.json,**/.firebaserc*"
---

# Firebase Client Essentials & Security Rules

## 1. Architectural Scope of Firebase
Use Firebase strictly for **client essentials**: Authentication, App Check, Cloud Firestore, Cloud Storage, Hosting / App Hosting, Crashlytics, and client-side Firebase AI Logic. Route custom server compute, secrets, webhooks, and complex orchestration to **Cloud Run** (`services/*`) or **Vertex AI Agent Engine** (`agents/*`).

## 2. Security Rules Hardening (`firestore.rules` & `storage.rules`)
- **Delegate Authoring:** Whenever creating or modifying `firestore.rules` or `storage.rules`, delegate to `firebase-rules-specialist` (and verify with `security-auditor` before deployment).
- **Default-Deny Baseline:** Always maintain a catch-all `match /{document=**} { allow read, write: if false; }` at the root. Never ship time-bombed or `if true` rules, even for prototypes—use the **Firebase Local Emulator Suite** locally instead.
- **Granular Operations & Schema Validation:** Split `read` into `get`/`list` (enforcing bounded `request.query.limit` on `list`) and `write` into `create`/`update`/`delete`. Validate field whitelist (`request.resource.data.keys().hasOnly(...)`), data types, string/list size bounds, and immutable ownership fields (`resource.data.ownerId == request.resource.data.ownerId` on `update`).

## 3. Emulator-First & App Check
- Keep Emulator ports configured in `firebase.json` (Auth, Firestore, Storage, Hosting, UI) and wire client apps to connect automatically when `USE_EMULATORS=true`.
- Enable **Firebase App Check** (Play Integrity / DeviceCheck / App Attest / reCAPTCHA Enterprise; debug provider locally) for Firestore, Storage, Firebase AI Logic, and custom Cloud Run endpoints.
