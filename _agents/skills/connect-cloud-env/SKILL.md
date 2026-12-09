---
name: connect-cloud-env
description: Interactive Gate 1 runbook for connecting a local emulator-first workspace to live Google Cloud and Firebase projects (Single Project vs. Separate dev + prod Projects), enabling required GCP APIs, linking .firebaserc, and generating Flutter or React client environment configs.
---

# Connect Cloud Environment (`connect-cloud-env`)

By default, projects in this workspace start **local-emulator-first** (`demo-app`) with zero cloud dependencies. Invoke this skill when the user is ready to connect to live **Google Cloud (GCP)** and **Firebase** environments for real-device testing, staging, CI/CD, or production launch.

---

## Step 1: Gate 1 Topology Interview *(Mandatory Human Checkpoint)*

Before running any `gcloud` or `firebase` mutation commands, present **Gate 1** (`ask_question` or concise prompt) to lock the cloud environment topology:

1. **Project Topology Choice:**
   - **Option A — Single GCP/Firebase Project (Recommended for Fast Prototypes & Internal Tools):**
     One project (`<project-id>`) mapped to `"default"` in `.firebaserc`. Fastest setup; local emulators remain your isolated dev sandbox.
   - **Option B — Separate `dev` + `prod` GCP/Firebase Projects (Recommended for Production Apps):**
     Two isolated projects (`<app-dev-id>` and `<app-prod-id>`) mapped to `"dev"` and `"prod"` aliases in `.firebaserc`, isolating staging data, quotas, Secret Manager values, and IAM blast radius.
2. **Project IDs & Primary Region:**
   - Ask whether existing GCP/Firebase project ID(s) already exist or should be created, and confirm the default serverless region (default: `us-central1`).

> **STOP AND WAIT** for explicit Gate 1 confirmation from the user before proceeding to Step 2.

---

## Step 2: Verify Local CLI Authentication

Check active identities without mutating remote resources:

```bash
gcloud auth list
npx -y firebase-tools@latest login:list
npx -y firebase-tools@latest projects:list
```
- If unauthenticated, guide the user through `gcloud auth login`, `gcloud auth application-default login`, and `npx -y firebase-tools@latest login` (`--no-localhost` if on a remote shell).

---

## Step 3: Link `.firebaserc` & Enable Required GCP APIs *(Gate 4 Protected)*

### 3.1 Write `.firebaserc` Aliases
- **Option A (Single Project):**
  ```json
  {
    "projects": {
      "default": "<project-id>"
    }
  }
  ```
- **Option B (`dev` + `prod` Projects):**
  ```json
  {
    "projects": {
      "default": "<dev-project-id>",
      "dev": "<dev-project-id>",
      "prod": "<prod-project-id>"
    }
  }
  ```

### 3.2 Enable GCP APIs (`scripts/enable_gcp_apis.sh`)
Run the bundled helper script for each connected project (`<project-id>`, or both `<dev-project-id>` and `<prod-project-id>`). Note that mutating live GCP project services requires **Gate 4** confirmation:

```bash
# Preview the exact gcloud command first if desired:
bash _agents/skills/connect-cloud-env/scripts/enable_gcp_apis.sh --project "<project-id>" --dry-run

# Enable Firebase, Firestore, Cloud Run, Cloud Build, Artifact Registry,
# Secret Manager, Cloud Tasks, Cloud Scheduler, and Vertex AI APIs:
bash _agents/skills/connect-cloud-env/scripts/enable_gcp_apis.sh --project "<project-id>"
```

### 3.3 Provision Firestore Database & Optional Firebase AI Logic
1. Ensure a Cloud Firestore `(default)` database exists in the chosen region:
   ```bash
   npx -y firebase-tools@latest firestore:databases:list --project "<project-id>"
   ```
   *(If none exists yet, create it in Native mode via `gcloud firestore databases create --location=<region> --project=<project-id>`.)*
2. **If the app uses client-side Firebase AI Logic (`firebase_ai` / `firebase/ai`):**
   `flutterfire configure` does **not** enable AI Logic—always run:
   ```bash
   npx -y firebase-tools@latest init ailogic --project "<project-id>"
   ```

---

## Step 4: Configure Client Applications

Wire every client in `apps/*` so local emulator mode (`USE_EMULATORS=true`) continues working alongside live cloud environments (`USE_EMULATORS=false`).

### 4A. Flutter Client (`apps/<flutter-app>/`)

1. **Option A — Single Project:**
   ```bash
   # Run inside apps/<flutter-app>/
   flutterfire configure \
     --project="<project-id>" \
     --out="lib/firebase_options.dart" \
     --yes
   ```
   Update `config/prod.json` (used with `--dart-define-from-file=config/prod.json`) with `"USE_EMULATORS": false` and `"API_BASE_URL": "<cloud-run-url>"`, while keeping `"USE_EMULATORS": true` in `config/dev.json` (or create `config/local.json` + `config/cloud.json`).

2. **Option B — Separate `dev` + `prod` Projects (Per-Environment Options):**
   Generate distinct Dart option files so a `dev` build can never accidentally point at `prod`:
   ```bash
   # Run inside apps/<flutter-app>/
   flutterfire configure \
     --project="<dev-project-id>" \
     --out="lib/firebase_options_dev.dart" \
     --ios-bundle-id="<bundle-id>.dev" \
     --android-package-name="<package-name>.dev" \
     --yes

   flutterfire configure \
     --project="<prod-project-id>" \
     --out="lib/firebase_options_prod.dart" \
     --ios-bundle-id="<bundle-id>" \
     --android-package-name="<package-name>" \
     --yes
   ```
   Select `DefaultFirebaseOptions.currentPlatform` from `firebase_options_dev.dart` vs `firebase_options_prod.dart` based on `const String.fromEnvironment('APP_ENV', defaultValue: 'dev')` passed via `--dart-define-from-file=config/dev.json` and `config/prod.json`.

### 4B. React Client (`apps/<react-app>/` — Vite SPA or Next.js)

1. Fetch the **public** Firebase Web SDK config JSON (registering a Web App first via `npx firebase-tools@latest apps:create web <app-name> --project <project-id>` if none exists):
   ```bash
   npx -y firebase-tools@latest apps:sdkconfig web --project "<project-id>"
   ```
2. Populate public environment templates (**never** put server secrets or private keys in `VITE_*` / `NEXT_PUBLIC_*` variables!):
   - **Vite SPA (`apps/<react-app>/.env.staging` / `.env.production`):**
     ```dotenv
     VITE_USE_EMULATORS=false
     VITE_FIREBASE_API_KEY=<apiKey>
     VITE_FIREBASE_AUTH_DOMAIN=<authDomain>
     VITE_FIREBASE_PROJECT_ID=<projectId>
     VITE_FIREBASE_STORAGE_BUCKET=<storageBucket>
     VITE_FIREBASE_APP_ID=<appId>
     VITE_API_BASE_URL=https://<cloud-run-service>-<hash>.a.run.app
     ```
     *(Keep `VITE_USE_EMULATORS=true` in `.env.development` for fast local iteration via `run-local-stack`!)*
   - **Next.js (`apps/<react-app>/.env.production` / `apphosting.yaml`):**
     Use the `NEXT_PUBLIC_FIREBASE_*` equivalents (note that on **Firebase App Hosting**, `initializeApp()` with zero arguments automatically reads `FIREBASE_WEBAPP_CONFIG` injected by the platform).

---

## Step 5: Sync Workspace Documentation

1. Update `AGENTS.md` with the connected GCP/Firebase project aliases (`default` or `dev` + `prod`), primary region, and deployment commands.
2. Record completion of cloud environment wiring in `docs/PROGRESS.md`.
3. If GitHub Actions CI/CD is desired next, recommend running the `add-cicd-github-actions` skill to configure keyless **Workload Identity Federation** (zero long-lived service-account JSON keys).
