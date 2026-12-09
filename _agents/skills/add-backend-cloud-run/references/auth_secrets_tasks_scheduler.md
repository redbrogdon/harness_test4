# GCP Serverless Recipes: Secret Manager, Cloud Tasks & Cloud Scheduler

Because Cloud Run instances scale to zero and throttle CPU outside active HTTP requests, never rely on `.env` files in production or in-process background threads/timers. Use **Secret Manager**, **Cloud Tasks**, and **Cloud Scheduler** instead.

> **Gate 4 Reminder:** Creating secrets, granting IAM bindings, creating queues/cron jobs, or deploying Cloud Run revisions mutates live GCP state and **always requires explicit Gate 4 confirmation**.

---

## 1. Google Cloud Secret Manager (`--set-secrets`)

### 1.1 Dedicated Least-Privilege Service Account
Never run production Cloud Run services under the default Compute Engine service account (`*-compute@developer.gserviceaccount.com`). Create a per-service identity and grant secret access strictly to individual secrets:

```bash
# 1. Create dedicated service account
gcloud iam service-accounts create api-service-sa \
  --display-name="API Cloud Run Service Account" \
  --project="${PROJECT_ID}"

# 2. Create secret & upload value from stdin (avoid shell history leaks)
gcloud secrets create stripe-webhook-secret \
  --replication-policy="automatic" \
  --project="${PROJECT_ID}"

printf "%s" "${SECRET_VALUE}" | gcloud secrets versions add stripe-webhook-secret \
  --data-file=- \
  --project="${PROJECT_ID}"

# 3. Grant secretAccessor ONLY on this specific secret
gcloud secrets add-iam-policy-binding stripe-webhook-secret \
  --member="serviceAccount:api-service-sa@${PROJECT_ID}.iam.gserviceaccount.com" \
  --role="roles/secretmanager.secretAccessor" \
  --project="${PROJECT_ID}"
```

### 1.2 Mounting Secrets as Environment Variables on Cloud Run
Bind secrets to environment variables at deploy time so your application reads `os.environ["STRIPE_WEBHOOK_SECRET"]` identically in local dev (`.env`, gitignored) and Cloud Run:

```bash
gcloud run deploy api-service \
  --source services/api \
  --region="${REGION}" \
  --project="${PROJECT_ID}" \
  --service-account="api-service-sa@${PROJECT_ID}.iam.gserviceaccount.com" \
  --set-secrets="STRIPE_WEBHOOK_SECRET=stripe-webhook-secret:latest"
```
- Pin specific versions (`:1`, `:2`) in `prod` when deterministic rollbacks are required; use `:latest` in `dev` for seamless rotation.

---

## 2. Cloud Tasks (Async Push Queues & Retries)

Use **Cloud Tasks** whenever an API endpoint needs to offload slow or retryable work (sending emails, generating embeddings/PDFs, syncing webhooks) without blocking the client HTTP response.

### 2.1 Security Architecture: User JWTs vs. OIDC Service-Account Tokens
- **Public Client Routes (`/v1/*`):** Authenticated via **Firebase Auth Bearer ID tokens** + **App Check**.
- **Internal Task/Cron Routes (`/internal/tasks/*`, `/internal/cron/*`):** Authenticated via **Google-signed OIDC ID tokens** minted for a dedicated invoker service account (`tasks-invoker-sa@${PROJECT_ID}.iam.gserviceaccount.com`).
- **Best Practice:** Either deploy a separate `--no-allow-unauthenticated` worker Cloud Run service (where Cloud Run IAM validates the OIDC token automatically before container ingress!) **or**, if hosted on the same service, verify the Google OIDC Bearer token (`google.oauth2.id_token.verify_oauth2_token(token, Request(), audience=SERVICE_URL)`) and assert `claims["email"] == EXPECTED_INVOKER_SA_EMAIL`.

### 2.2 Creating a Queue with Exponential Backoff
```bash
gcloud tasks queues create background-default \
  --location="${REGION}" \
  --max-dispatches-per-second=10 \
  --max-concurrent-dispatches=25 \
  --max-attempts=5 \
  --min-backoff=5s \
  --max-backoff=300s \
  --project="${PROJECT_ID}"
```

### 2.3 Enqueueing an OIDC-Authenticated Push Task (Python Pattern)
Always design task handlers to be **idempotent** (Cloud Tasks guarantees *at-least-once* delivery) and pass a deterministic task/idempotency key when appropriate:

```python
"""Enqueue HTTP push tasks to Cloud Tasks with local-dev direct fallback."""

import json
import os

from google.cloud import tasks_v2
import httpx


async def enqueue_worker_task(
    *,
    project_id: str,
    location: str,
    queue_name: str,
    worker_base_url: str,
    relative_uri: str,
    invoker_sa_email: str,
    payload: dict[str, object],
) -> None:
    """Dispatch payload via Cloud Tasks in GCP or direct HTTP POST in local dev."""
    target_url = f"{worker_base_url.rstrip('/')}/{relative_uri.lstrip('/')}"
    body_bytes = json.dumps(payload).encode("utf-8")

    # Local emulator / dev fallback: invoke local endpoint directly without GCP dependency.
    if os.getenv("USE_LOCAL_TASKS_DIRECT") == "true":
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.post(
                target_url,
                content=body_bytes,
                headers={"Content-Type": "application/json", "X-Local-Task-Bypass": "true"},
            )
            response.raise_for_status()
        return

    client = tasks_v2.CloudTasksAsyncClient()
    parent = client.queue_path(project_id, location, queue_name)
    task = tasks_v2.Task(
        http_request=tasks_v2.HttpRequest(
            http_method=tasks_v2.HttpMethod.POST,
            url=target_url,
            headers={"Content-Type": "application/json"},
            body=body_bytes,
            oidc_token=tasks_v2.OidcToken(
                service_account_email=invoker_sa_email,
                audience=worker_base_url,
            ),
        )
    )
    await client.create_task(parent=parent, task=task)
```
*(CRITICAL: Never honor `X-Local-Task-Bypass` unless `os.getenv("K_SERVICE")` is unset AND `ENV == "local"`!)*

---

## 3. Cloud Scheduler (Managed Cron Triggers)

Use **Cloud Scheduler** to trigger recurring maintenance, digest notifications, or cleanup jobs over OIDC-authenticated HTTP POST requests:

```bash
gcloud scheduler jobs create http nightly-cleanup \
  --location="${REGION}" \
  --schedule="0 3 * * *" \
  --time-zone="Etc/UTC" \
  --uri="${CLOUD_RUN_URL}/internal/cron/nightly-cleanup" \
  --http-method=POST \
  --oidc-service-account-email="tasks-invoker-sa@${PROJECT_ID}.iam.gserviceaccount.com" \
  --oidc-token-audience="${CLOUD_RUN_URL}" \
  --attempt-deadline=300s \
  --max-retry-attempts=3 \
  --project="${PROJECT_ID}"
```

- If a cron job takes more than a few seconds or fans out across many users, have `/internal/cron/*` **fan out individual per-user work items into Cloud Tasks** and return `202 Accepted` rapidly rather than running a giant monolithic loop inside one HTTP request.
