---
name: add-backend-firebase
description: Scaffolds and configures Firebase Client Essentials (Authentication, App Check, Cloud Firestore, Cloud Storage, Hosting / App Hosting, Crashlytics, and Firebase AI Logic) using an emulator-first workflow and hardened default-deny security rules.
---

# Add Backend — Firebase Client Essentials (`add-backend-firebase`)

Use this skill whenever an application needs client-facing authentication, abuse protection, real-time document sync, user file uploads, web hosting, crash reporting, or direct client-side Gemini inference.

## 1. Architectural Scope ("Client Essentials Only")

Keep Firebase focused strictly on **edge and client essentials**:
- **Identity & Abuse Protection:** Firebase Authentication + **Firebase App Check**.
- **Client Persistence & Sync:** Cloud Firestore + Cloud Storage (backed by hardened default-deny security rules).
- **Client-Side AI:** **Firebase AI Logic** (`firebase_ai` / `firebase/ai`) for direct multimodal or structured Gemini calls that do not require server-held secrets.
- **Distribution & Telemetry:** Firebase Hosting (SPA / Flutter Web), Firebase App Hosting (Next.js SSR), and Firebase Crashlytics.

> **When NOT to use Firebase:** Never add Cloud Functions or heavy server-side business logic here. Route custom REST/streaming APIs, third-party secrets, webhooks, background queues, and multi-agent AI workflows to `add-backend-cloud-run` (`services/<name>/`) or `add-backend-adk-agent` (`agents/<name>/`).

---

## 2. Step-by-Step Execution Runbook

### Step 1: Enable `firebase-mcp` Plugin
Activate the workspace Firebase MCP plugin so Firebase CLI and schema tools become available:

```bash
python3 _agents/skills/kickoff-new-project/scripts/configure_plugins.py --enable firebase-mcp
```

*(If `configure_plugins.py` is not yet present, add `"firebase-mcp"` to `include_only` in `_agents/plugins.json`, replacing `"^$"`.)*

### Step 2: Scaffold `firebase/` & Root `firebase.json` (Emulator-First)
Copy the canonical baseline configuration, rules test suite, and seed files from `_agents/skills/add-backend-firebase/resources/` into the workspace:

1. Copy `resources/firebase.json` -> `firebase.json` (at repository root).
   - Adjust `hosting.public` to match your active web client build output (e.g., `apps/web/dist` for Vite React or `apps/mobile/build/web` for Flutter Web), or remove the `hosting` block if building a mobile-only app.
2. Copy `resources/firestore.rules` -> `firebase/firestore.rules`.
3. Copy `resources/storage.rules` -> `firebase/storage.rules`.
4. Copy `resources/firestore.indexes.json` -> `firebase/firestore.indexes.json`.
5. Copy the ready-to-run rules test & emulator seed kit:
   - `resources/firebase_package.json` -> `firebase/package.json`
   - `resources/firestore.rules.test.mjs` -> `firebase/tests/firestore.rules.test.mjs`
   - `resources/seed_emulator.mjs` -> `firebase/seed/seed_emulator.mjs`
   - Run `npm --prefix firebase install` when ready to execute rules unit tests or seed local emulators.
6. If `.firebaserc` does not yet exist, copy `resources/firebaserc.example` -> `.firebaserc`.
   - Note that `.firebaserc` defaults to `"demo-app"`. In Firebase CLI, any `demo-*` project ID runs the **Local Emulator Suite 100% offline** without needing a live GCP project until the user runs `connect-cloud-env`.

> **CRITICAL PORT CONVENTION (`8081` vs `8080`):**
> `resources/firebase.json` intentionally binds the **Cloud Firestore Emulator to port `8081`** (instead of Firebase's default `8080`). Port `8080` is reserved across this repository for local **Cloud Run** services (`services/*`) and local **App Hosting** backends so the entire stack runs concurrently via `run-local-stack` with zero port collisions:
> - Emulator UI: `127.0.0.1:4000`
> - Hosting Emulator: `127.0.0.1:5000`
> - **Firestore Emulator: `127.0.0.1:8081`** *(intentional — avoids Cloud Run on `8080`)*
> - Auth Emulator: `127.0.0.1:9099`
> - Storage Emulator: `127.0.0.1:9199`

### Step 3: Delegate Custom Security Rules (`firebase-rules-specialist`)
`resources/firestore.rules` and `resources/storage.rules` ship with a **strict default-deny** baseline (`allow read, write: if false;`) plus audited helper functions.

Whenever you add domain collections or storage buckets:
1. **Delegate rules authoring** to the workspace `firebase-rules-specialist` subagent (passing your `docs/specs/<feature>/contract.md` schema). Inside `harness` workspaces, prefer `firebase-rules-specialist` over overlapping global plugin subagents (such as `firestore-rules-author`) so `_agents/permissions.json` path scopes and `.swarm/` envelopes stay aligned.
2. If you are executing *as* `firebase-rules-specialist` (or subagents are unavailable), follow [references/security_rules_guide.md](references/security_rules_guide.md) strictly:
   - Never use `allow read, write: if request.auth != null;` or time-bombed rules.
   - Split `read` into `get` and `list` (enforcing `request.query.limit <= 50` on `list`).
   - Split `write` into `create`, `update`, and `delete`, enforcing `hasOnly` field allowlists, type/length checks, and immutable `ownerId` on `update`.
   - Expand `firebase/tests/firestore.rules.test.mjs` using `@firebase/rules-unit-testing` and audit with `security-auditor`.

---

## 3. Client SDK Wiring (Emulator-First + Cloud-Ready)

Wire only the Firebase packages your app actually uses, and connect them automatically to the Local Emulator Suite during local development.

### 3A. Flutter Client (`apps/<app-name>/`)

1. **Install Required Packages** (inside `apps/<app-name>/`):
   ```bash
   flutter pub add firebase_core firebase_auth cloud_firestore firebase_storage firebase_app_check
   # Optional client essentials as needed (always use firebase_ai, NEVER deprecated firebase_vertexai):
   flutter pub add firebase_crashlytics firebase_ai
   ```

2. **Local Emulator Bootstrap (Web-Safe — Zero `dart:io` Imports):**
   - Use `--dart-define-from-file=config/dev.json` containing `"USE_EMULATORS": true` and `"FIREBASE_PROJECT_ID": "demo-app"`.
   - Use `defaultTargetPlatform` from `package:flutter/foundation.dart` (never `dart:io`'s `Platform.isAndroid`) so Flutter Web builds compile cleanly:

   ```dart
   import 'package:cloud_firestore/cloud_firestore.dart';
   import 'package:firebase_auth/firebase_auth.dart';
   import 'package:firebase_core/firebase_core.dart';
   import 'package:firebase_storage/firebase_storage.dart';
   import 'package:flutter/foundation.dart';

   /// Initializes Firebase and routes traffic to local emulators when enabled.
   Future<void> initializeFirebase({required bool useEmulators}) async {
     if (useEmulators && Firebase.apps.isEmpty) {
       await Firebase.initializeApp(
         options: const FirebaseOptions(
           apiKey: 'demo-api-key',
           appId: '1:000000000000:web:demoappid',
           messagingSenderId: '000000000000',
           projectId: 'demo-app',
           storageBucket: 'demo-app.appspot.com',
         ),
       );
     } else {
       // Once connected via `connect-cloud-env`, pass DefaultFirebaseOptions.currentPlatform.
       await Firebase.initializeApp();
     }

     if (!useEmulators) {
       return;
     }

     final String host =
         (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
             ? '10.0.2.2'
             : '127.0.0.1';
     await FirebaseAuth.instance.useAuthEmulator(host, 9099);
     FirebaseFirestore.instance.useFirestoreEmulator(host, 8081);
     await FirebaseStorage.instance.useStorageEmulator(host, 9199);
   }
   ```

3. **Crashlytics Wiring (Mobile/Desktop Targets):**
   ```dart
   if (!kIsWeb && !useEmulators) {
     FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
     PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
       FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
       return true;
     };
   }
   ```

4. **Live Cloud Configuration:** When ready for a real Firebase project, run the `connect-cloud-env` skill to execute `flutterfire configure` (per flavor if `dev` + `prod`).

### 3B. React Client (`apps/<app-name>/` — Vite SPA or Next.js)

1. **Install Firebase Modular Web SDK:**
   ```bash
   npm install firebase
   ```

2. **Initialize Firebase & Connect Local Emulators (`src/lib/firebase.ts`):**
   ```ts
   import { getApps, initializeApp, type FirebaseApp } from 'firebase/app';
   import { connectAuthEmulator, getAuth } from 'firebase/auth';
   import { connectFirestoreEmulator, getFirestore } from 'firebase/firestore';
   import { connectStorageEmulator, getStorage } from 'firebase/storage';

   const firebaseConfig = {
     apiKey: import.meta.env.VITE_FIREBASE_API_KEY ?? 'demo-api-key',
     authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN ?? 'demo-app.firebaseapp.com',
     projectId: import.meta.env.VITE_FIREBASE_PROJECT_ID ?? 'demo-app',
     storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET ?? 'demo-app.appspot.com',
     appId: import.meta.env.VITE_FIREBASE_APP_ID ?? '1:000000000000:web:demo',
   };

   /** Singleton Firebase client instance configured for emulator-first development. */
   export const firebaseApp: FirebaseApp =
     getApps()[0] ?? initializeApp(firebaseConfig);

   export const auth = getAuth(firebaseApp);
   export const db = getFirestore(firebaseApp);
   export const storage = getStorage(firebaseApp);

   const useEmulators = import.meta.env.VITE_USE_EMULATORS === 'true';

   // Guard against duplicate connections during Vite HMR reloads.
   const globalEmulators = globalThis as unknown as { __FIREBASE_EMULATORS_CONNECTED__?: boolean };
   if (useEmulators && !globalEmulators.__FIREBASE_EMULATORS_CONNECTED__) {
     connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
     connectFirestoreEmulator(db, '127.0.0.1', 8081);
     connectStorageEmulator(storage, '127.0.0.1', 9199);
     globalEmulators.__FIREBASE_EMULATORS_CONNECTED__ = true;
   }
   ```
   *(For Next.js App Router, replace `import.meta.env.VITE_*` with `process.env.NEXT_PUBLIC_*`.)*

---

## 4. App Check, Firebase AI Logic & Hosting Setup

- **App Check & Firebase AI Logic:** Read [references/ai_logic_and_app_check.md](references/ai_logic_and_app_check.md) whenever enabling client-side Gemini (`firebase_ai` / `firebase/ai` with active `gemini-2.5-*` models—never deprecated `firebase_vertexai`, `firebase/vertexai`, or retired `gemini-1.x` models) or preparing App Check attestation (debug tokens locally + CI, Play Integrity / App Attest / reCAPTCHA Enterprise in production).
  - **Mandatory AI Logic Provisioning Note:** When connecting to a live Firebase project, `flutterfire configure` alone does **not** enable Firebase AI Logic—you must also run `npx firebase-tools@latest init ailogic`.
- **Hosting vs. App Hosting:**
  - **Vite SPA / Flutter Web:** Use classic **Firebase Hosting** (`hosting` block in `firebase.json` with SPA rewrite `** -> /index.html`).
  - **Next.js SSR:** Create `apps/<web-app>/apphosting.yaml` (`runConfig` CPU/memory/concurrency) and deploy via **Firebase App Hosting** once connected via `connect-cloud-env`.

---

## 5. Verification, Seeding & Human Gates

1. Start the emulators via `run-local-stack` (`npx firebase-tools@latest emulators:start --project demo-app`) and confirm Firestore (`8081`), Auth (`9099`), Storage (`9199`), and UI (`4000`) boot cleanly.
2. Seed deterministic local demo users & documents while emulators are running:
   ```bash
   npm --prefix firebase run seed
   ```
3. Run the bundled `@firebase/rules-unit-testing` suite self-contained against the Firestore Emulator (`8081`):
   ```bash
   npx firebase-tools@latest emulators:exec --project demo-app --only firestore "npm --prefix firebase test"
   ```
4. Update `AGENTS.md` and `docs/PROGRESS.md` with the Firebase emulator endpoints and active security rules paths.
5. **Gate 4 Reminder:** Never run `firebase deploy` without explicit human confirmation in the UI.
