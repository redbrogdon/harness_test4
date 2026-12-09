---
name: add-backend-cloud-run
description: Scaffolds stateless Google Cloud Run serverless backend services inside services/<service_name>/ in Python (FastAPI + uv), Dart (shelf / dart_frog + packages/shared_models), or Go (net/http + chi), wired with Firebase Auth JWT + App Check verification, structured Cloud Logging, Secret Manager, Cloud Tasks, and Cloud Scheduler.
---

# Add Backend — Google Cloud Run (`add-backend-cloud-run`)

Use this skill whenever an application needs custom REST/streaming HTTP APIs, server-held secrets (**Google Cloud Secret Manager**), third-party webhooks, async background queues (**Cloud Tasks**), or cron jobs (**Cloud Scheduler**).

## 1. Choose the Right Language Stack (Always Ask Per Project)

> **Language Selection Rule:** Never assume a default Cloud Run language. If the user has not specified **Dart**, **Python (`FastAPI`)**, or **Go (`chi`)**, explicitly ask which stack fits this project at Gate 1 before scaffolding.

| Language Stack | Ideal Use Case | Contract Strategy | Reference Template |
| :--- | :--- | :--- | :--- |
| **1. Python (`FastAPI` + `uv`)** | Gemini/Vertex AI SDKs (`google-genai`), data/ML pipelines, webhook integrations, rapid REST APIs. | Auto-exported **OpenAPI 3.1** (`docs/specs/<feature>/openapi.yaml`) via Pydantic v2 models. | [references/python_fastapi_template.md](references/python_fastapi_template.md) |
| **2. Dart (`shelf` / `dart_frog`)** | Full-stack Dart monorepos paired with a Flutter client (`apps/*`) via a root **Dart Pub Workspace**. | **100% shared pure-Dart DTOs** & validators in `packages/shared_models/`. | [references/dart_shelf_shared_models.md](references/dart_shelf_shared_models.md) |
| **3. Go (`net/http` + `chi`)** | High-throughput APIs, sub-50ms cold starts, tiny distroless static binaries. | Committed **OpenAPI 3.1** (`docs/specs/<feature>/openapi.yaml`) synced with Go struct tags. | [references/go_chi_template.md](references/go_chi_template.md) |

---

## 2. Universal Cloud Run Invariants (All 3 Languages)

Every service scaffolded in `services/<service_name>/` MUST satisfy these six serverless contracts:
1. **Port Binding:** Listen on `0.0.0.0` reading `PORT` from the environment (defaulting to **`8080`** locally—remember Firestore Emulator intentionally uses `8081` so `8080` is reserved for Cloud Run).
2. **Stateless Execution:** Never store durable state on local container disk or spawn fire-and-forget threads after returning an HTTP response (Cloud Run throttles CPU outside active request lifecycles; use **Cloud Tasks** instead).
3. **Health & Graceful Shutdown:** Expose an unauthenticated `GET /healthz` endpoint and handle `SIGTERM` to drain in-flight requests cleanly within Cloud Run's 10-second shutdown window.
4. **Structured Cloud Logging + Trace Correlation:** Write single-line JSON logs to `stdout` (`severity`, `message`, `logging.googleapis.com/trace` parsed from incoming `X-Cloud-Trace-Context: TRACE_ID/SPAN_ID;o=1`).
5. **Identity & Abuse Middleware:** Verify `Authorization: Bearer <Firebase-ID-Token>` (supporting `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099` locally) and `X-Firebase-AppCheck` on client-facing protected routes.
6. **Secret Hygiene:** Inject secrets from **Secret Manager** as environment variables at deploy time (`--set-secrets`). Commit `.env.example` only—never `.env` or service-account JSON keys.

---

## 3. Scaffolding Workflows by Language

### Prerequisite Step: Enable `cloud-run-mcp`
Always enable `cloud-run-mcp` in `_agents/plugins.json` first:

```bash
python3 _agents/skills/kickoff-new-project/scripts/configure_plugins.py --enable cloud-run-mcp
```

---

### Option 1: Python (`FastAPI` + `uv`)

1. **Directory Layout (`services/<service_name>/`):**
   ```text
   services/<service_name>/
   ├── pyproject.toml              # Copied from resources/python_pyproject.toml
   ├── Dockerfile                  # Multi-stage uv -> non-root slim image
   ├── .env.example                # Documented env vars (no real secrets)
   ├── scripts/
   │   └── export_openapi.py       # Exports OpenAPI 3.1 schema to docs/specs/
   ├── src/<pkg_name>/
   │   ├── __init__.py
   │   ├── config.py               # pydantic-settings environment config
   │   ├── logging_middleware.py   # Structured JSON + X-Cloud-Trace-Context
   │   ├── auth.py                 # Firebase Auth JWT + App Check Depends()
   │   ├── main.py                 # FastAPI app, lifespan, /healthz, routers
   │   ├── api/routes/
   │   ├── domain/
   │   └── adapters/
   └── tests/
       └── test_health.py          # pytest + httpx.AsyncClient suite
   ```
2. **Apply Canonical Tooling Config & SDK Freshness:**
   - Copy `_agents/skills/add-backend-cloud-run/resources/python_pyproject.toml` -> `services/<service_name>/pyproject.toml` and replace `<service-name>` / `<pkg_name>`.
   - When calling Gemini or Vertex AI from Python, always install `google-genai` (`from google import genai`) with active `gemini-2.5-*` (or newer) model IDs—never deprecated `google-generativeai`, `vertexai.generative_models`, or retired `gemini-1.x` models.
3. **Implement Starter Patterns:**
   - Follow [references/python_fastapi_template.md](references/python_fastapi_template.md) for `main.py`, `auth.py`, `logging_middleware.py`, `Dockerfile`, and `export_openapi.py`.
4. **Initialize Lockfile & Verify Locally:**
   ```bash
   uv sync --directory services/<service_name>
   uv run --directory services/<service_name> ruff format --check .
   uv run --directory services/<service_name> ruff check .
   uv run --directory services/<service_name> pyright
   uv run --directory services/<service_name> pytest
   ```

---

### Option 2: Dart (`shelf` / `dart_frog` + `packages/shared_models/`)

1. **Enable `dart-mcp` Alongside `cloud-run-mcp`:**
   ```bash
   python3 _agents/skills/kickoff-new-project/scripts/configure_plugins.py --enable dart-mcp
   ```
2. **Create Pure-Dart Contract Package (`packages/shared_models/`) & Root Pub Workspace:**
   - If `packages/shared_models/` does not yet exist, scaffold it with **zero Flutter/UI dependencies** so both `apps/<flutter-app>/` and `services/<service_name>/` import the exact same hand-written Dart 3.13+ DTOs, sealed classes, and validators (zero `build_runner`).
   - Create (or update) a root `pubspec.yaml` declaring `workspace: [...]` across all Dart/Flutter packages (`apps/*`, `packages/shared_models`, `services/<service_name>`), with `resolution: workspace` in each member `pubspec.yaml`.
   - Copy `_agents/skills/add-backend-cloud-run/resources/dart_analysis_options.yaml` into **both** `packages/shared_models/analysis_options.yaml` and `services/<service_name>/analysis_options.yaml`.
3. **Directory Layout:**
   ```text
   pubspec.yaml                    # Root Dart Pub Workspace unifying lockfile & analyzer

   packages/shared_models/
   ├── pubspec.yaml                # resolution: workspace + dev_dependencies: checks, test
   ├── analysis_options.yaml       # Copied from resources/dart_analysis_options.yaml
   ├── lib/shared_models.dart      # Dart 3.13+ primary constructor DTOs + fromJson/toJson
   └── test/

   services/<service_name>/
   ├── pubspec.yaml                # resolution: workspace; depends on shelf, shelf_router, shared_models
   ├── analysis_options.yaml       # Copied from resources/dart_analysis_options.yaml
   ├── Dockerfile                  # Multi-stage `dart compile exe` native AOT binary
   ├── .env.example
   ├── bin/server.dart             # Binds PORT=8080 + graceful SIGTERM drain
   ├── lib/
   │   ├── middleware/
   │   │   ├── cloud_logging.dart
   │   │   └── firebase_auth.dart
   │   └── routes/
   └── test/
       └── server_test.dart        # Fake* adapters + package:checks HTTP handler tests
   ```
4. **Implement Starter Patterns & Verify:**
   - Follow [references/dart_shelf_shared_models.md](references/dart_shelf_shared_models.md) for `shelf` (or `dart_frog`) handlers, middleware, shared DTOs, `package:checks` tests, and the native AOT `Dockerfile`.
   ```bash
   dart pub get
   dart format --output=none --set-exit-if-changed packages/shared_models services/<service_name>
   dart analyze --fatal-warnings packages/shared_models services/<service_name>
   dart test packages/shared_models services/<service_name>
   ```

---

### Option 3: Go (`net/http` + `chi`)

1. **Directory Layout (`services/<service_name>/`):**
   ```text
   services/<service_name>/
   ├── go.mod                      # Module e.g. github.com/<org>/<repo>/services/<service_name>
   ├── .golangci.yml               # Copied from resources/go_golangci.yml
   ├── Dockerfile                  # CGO_ENABLED=0 -> gcr.io/distroless/static-debian12:nonroot
   ├── .env.example
   └── cmd/
       └── server/
           └── main.go             # Wiring, PORT=8080, signal.NotifyContext SIGTERM drain
   └── internal/
       ├── config/config.go
       ├── observability/logging.go # slog JSONHandler + X-Cloud-Trace-Context
       ├── auth/middleware.go       # Firebase Admin Go SDK JWT + App Check verifier
       ├── http/router.go           # chi router, /healthz, protected API group
       └── domain/
   ```
2. **Apply Canonical Linter Config:**
   - Copy `_agents/skills/add-backend-cloud-run/resources/go_golangci.yml` -> `services/<service_name>/.golangci.yml`.
3. **Implement Starter Patterns & Sync OpenAPI Contract:**
   - Follow [references/go_chi_template.md](references/go_chi_template.md) and keep `docs/specs/<feature>/openapi.yaml` synchronized with request/response struct JSON tags.
4. **Verify Locally:**
   ```bash
   gofmt -l services/<service_name>
   go -C services/<service_name> vet ./...
   go -C services/<service_name> test -race ./...
   ```

---

## 4. Serverless Integrations (Secrets, Queues & Cron)

Whenever your service requires API keys, deferred background processing, or scheduled jobs, read [references/auth_secrets_tasks_scheduler.md](references/auth_secrets_tasks_scheduler.md) for production-hardened patterns:
- **Secret Manager:** `--set-secrets="STRIPE_WEBHOOK_SECRET=stripe-webhook-secret:latest"` + dedicated Cloud Run service account.
- **Cloud Tasks:** OIDC-authenticated `/internal/tasks/*` worker endpoints with exponential backoff and idempotency keys.
- **Cloud Scheduler:** OIDC-authenticated `/internal/cron/*` triggers.

---

## 5. Local Integration & Cloud Deployment (Gate 4)

1. **Run Locally with Emulators:** Use the `run-local-stack` skill to launch the service on `127.0.0.1:8080` wired to `FIRESTORE_EMULATOR_HOST=127.0.0.1:8081` and `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099`.
2. **Update Workspace Docs:** Record the new service directory, test commands, and contract path in `AGENTS.md` and `docs/PROGRESS.md`.
3. **Gate 4 Cloud Deployment:** Ensure `connect-cloud-env` has been executed first, and **always obtain explicit human confirmation (Gate 4)** before running `gcloud run deploy`:
   ```bash
   gcloud run deploy <service-name> \
     --source services/<service_name> \
     --region <region> \
     --project <project-id> \
     --service-account <service-name>-sa@<project-id>.iam.gserviceaccount.com \
     --allow-unauthenticated
   ```
   *(Note: Public client-facing APIs use `--allow-unauthenticated` at the IAM layer while enforcing Firebase Auth Bearer JWT + App Check inside application middleware; internal worker/cron services MUST use `--no-allow-unauthenticated` with Cloud Tasks / Scheduler OIDC service accounts.)*
