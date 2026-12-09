---
name: run-local-stack
description: Orchestrates launching and verifying local development stacks without port collisions (Firebase Emulators, Cloud Run on 8080, ADK on 8000, Flutter/React clients) and building/installing standalone or local-only mobile apps safely onto physical Android/iOS devices over USB.
---

# Run Local Stack (`run-local-stack`)

Use this skill to boot, wire, health-check, and tear down the active components of the workspace locally so you and QA agents can test end-to-end flows with **zero live cloud spend or port collisions**.

---

## 1. Canonical Local Port Map (Collision-Free)

Every component in this repository has a dedicated localhost port. **Never** run Firestore Emulator on `8080`—`8080` belongs exclusively to your local Cloud Run backend service!

| Component | Host & Port | Purpose / Notes |
| :--- | :--- | :--- |
| **React (Next.js Dev)** | `http://localhost:3000` | Next.js App Router local dev server (`apps/<web>/`). |
| **Firebase Emulator UI** | `http://127.0.0.1:4000` | Inspect Auth users, Firestore docs, Storage files, and rules logs. |
| **Firebase Hosting Emulator** | `http://127.0.0.1:5000` | Local static/SPA hosting preview. |
| **React (Vite Dev)** | `http://localhost:5173` | Vite + React SPA HMR dev server (`apps/<web>/`). |
| **ADK Local Agent Server** | `http://127.0.0.1:8000` | `adk web` UI or `adk api_server` (`agents/<agent>/`). |
| **Cloud Run Local Service** | `http://127.0.0.1:8080` | Python (`uvicorn`), Dart (`shelf`/`dart_frog`), or Go (`chi`) (`services/<api>/`). |
| **Firestore Emulator** | `127.0.0.1:8081` | **Intentionally `8081`** so it never collides with Cloud Run on `8080`! |
| **Firebase Auth Emulator** | `127.0.0.1:9099` | Local JWT minting & verification (`FIREBASE_AUTH_EMULATOR_HOST`). |
| **Cloud Storage Emulator** | `127.0.0.1:9199` | Local bucket uploads & `storage.rules` enforcement. |

---

## 2. Step-by-Step Launch Order

Inspect the workspace (`apps/`, `services/`, `agents/`, `firebase.json`) and start **only the components present in this project** in the order below using background tasks (`run_command` with appropriate `Cwd` and `WaitMsBeforeAsync`).

### Step 1: Start Firebase Local Emulator Suite (If `firebase.json` Exists)
Using `--project demo-app` runs 100% offline in Firebase's `demo-*` mode and persists local seed data across restarts inside `.emulator-data/` (gitignored):

```bash
npx -y firebase-tools@latest emulators:start \
  --project demo-app \
  --import=.emulator-data \
  --export-on-exit=.emulator-data
```
- **Readiness Check:** Confirm port `4000` (Emulator UI), `8081` (Firestore), and `9099` (Auth) are listening before starting dependent backend services.

### Step 2: Start Local Cloud Run Backend on `8080` (If `services/<name>/` Exists)
Always inject the Firebase Emulator host variables so the backend's Firebase Admin SDK verifies local emulator Auth tokens (`9099`) and reads/writes local Firestore (`8081`) automatically:

**Shared Environment Variables for All 3 Languages:**
```bash
export PORT=8080
export GCLOUD_PROJECT=demo-app
export GCP_PROJECT_ID=demo-app
export FIRESTORE_EMULATOR_HOST=127.0.0.1:8081
export FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
export FIREBASE_STORAGE_EMULATOR_HOST=127.0.0.1:9199
export USE_LOCAL_TASKS_DIRECT=true
```

- **Python (`FastAPI` + `uv`):**
  ```bash
  FIRESTORE_EMULATOR_HOST=127.0.0.1:8081 \
  FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  FIREBASE_STORAGE_EMULATOR_HOST=127.0.0.1:9199 \
  GCLOUD_PROJECT=demo-app \
  uv run --directory services/<service_name> uvicorn <pkg_name>.main:app --reload --host 127.0.0.1 --port 8080
  ```
- **Dart (`shelf` / `dart_frog`):**
  ```bash
  PORT=8080 \
  GCLOUD_PROJECT=demo-app \
  FIRESTORE_EMULATOR_HOST=127.0.0.1:8081 \
  FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  dart run services/<service_name>/bin/server.dart
  ```
- **Go (`net/http` + `chi`):**
  ```bash
  PORT=8080 \
  GCLOUD_PROJECT=demo-app \
  FIRESTORE_EMULATOR_HOST=127.0.0.1:8081 \
  FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  go -C services/<service_name> run ./cmd/server
  ```
- **Readiness Check:** Verify `curl -fsS http://127.0.0.1:8080/healthz` returns `{"status":"ok",...}`.

### Step 3: Start Local ADK Agent Server on `8000` (If `agents/<name>/` Exists)
```bash
FIRESTORE_EMULATOR_HOST=127.0.0.1:8081 \
FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
uv run --directory agents/<agent_name> adk api_server \
  --port 8000 \
  --allow_origins=http://localhost:5173,http://localhost:3000
```
*(Or run `adk web --port 8000` when interactively debugging prompts and tool trajectories in the browser.)*

### Step 4: Start Client Application (`apps/<app_name>/`)

#### 4A. Flutter Client (`--dart-define-from-file=config/dev.json`)
Ensure `apps/<app_name>/config/dev.json` points to the local ports:
```json
{
  "APP_ENV": "dev",
  "USE_EMULATORS": true,
  "FIREBASE_PROJECT_ID": "demo-app",
  "API_BASE_URL": "http://127.0.0.1:8080",
  "AGENT_BASE_URL": "http://127.0.0.1:8000"
}
```
> **Android Emulator Loopback Note:** Inside an Android Emulator, `127.0.0.1` refers to the Android guest VM itself. Ensure your Flutter config/repository layer rewrites `127.0.0.1` -> `10.0.2.2` when `!kIsWeb && defaultTargetPlatform == TargetPlatform.android` (never import `dart:io`'s `Platform.isAndroid` in `lib/`, so Flutter Web builds stay green). iOS Simulator, macOS Desktop, and Chrome Web all use `127.0.0.1` directly.

Launch Flutter from `apps/<app_name>/`:
```bash
flutter run --dart-define-from-file=config/dev.json
```

#### 4B. React Client (Vite SPA or Next.js)
Ensure `apps/<app_name>/.env.development` sets:
```dotenv
VITE_USE_EMULATORS=true
VITE_FIREBASE_PROJECT_ID=demo-app
VITE_API_BASE_URL=http://127.0.0.1:8080
VITE_AGENT_BASE_URL=http://127.0.0.1:8000
```
*(Use `NEXT_PUBLIC_*` prefixes for Next.js.)*

Launch the dev server from `apps/<app_name>/`:
```bash
npm run dev
```

---

## 3. Physical Device Build & Install (Android / iOS)

For local-only or standalone mobile testing on a real phone over USB:

1. **Discover Connected Devices:**
   ```bash
   flutter devices
   adb devices -l   # Note the device serial (<device-id>); confirm RSA prompt on phone if 'unauthorized'
   ```
2. **Build & Upgrade Standalone Android Release APK In-Place (Preserves App Data):**
   > **NEVER use `flutter install` to update an existing app on a physical Android device:** `flutter install` uninstalls the previous build first and **wipes all on-device `SharedPreferences` / SQLite user data** (and is guarded by `force_ask` in `_agents/permissions.json`).

   Run from `apps/<app_name>/` (pass `--dart-define-from-file=config/dev.json` or `config/prod.json` as appropriate):
   ```bash
   flutter build apk --release --dart-define-from-file=config/dev.json
   adb -s <device-id> install -r build/app/outputs/flutter-apk/app-release.apk
   ```
   *(Note: `flutter devices`, `adb devices`, and `flutter build apk` are auto-allowed locally; `adb -s <device-id> install -r` intentionally prompts for confirmation before installing onto your physical device.)*
3. **Run Release Build on Physical iOS Device:**
   ```bash
   flutter run --release -d <ios-device-id> --dart-define-from-file=config/dev.json
   ```

---

## 4. Troubleshooting & Clean Shutdown

- **"Port already in use" (`EADDRINUSE`):**
  Check existing background tasks via `manage_task` (`list`) before spawning duplicate servers, or inspect active listeners (`lsof -iTCP -sTCP:LISTEN -P -n`).
- **Firestore Writes Hanging or Hitting Live Cloud:**
  Verify `FIRESTORE_EMULATOR_HOST=127.0.0.1:8081` (not `8080`!) is exported in the backend process environment and `connectFirestoreEmulator(db, '127.0.0.1', 8081)` / `useFirestoreEmulator(host, 8081)` ran before any Firestore read/write on the client.
- **`401 Unauthorized` Between Client and Local Cloud Run:**
  Confirm both client (`connectAuthEmulator` on `9099`) and Cloud Run (`FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099` and matching `projectId: "demo-app"`) point at the same Auth Emulator project ID.
- **Clean Shutdown:**
  Stop background tasks gracefully (`manage_task` `kill` / `SIGINT`) so the Firebase Emulator Suite exports `.emulator-data/` cleanly on exit.
