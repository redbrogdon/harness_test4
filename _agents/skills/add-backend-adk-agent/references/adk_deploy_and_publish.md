# ADK Deployment & Publishing Guide (`agents-cli`)

> **Gate 4 Enforcement:** `agents-cli deploy`, `agents-cli publish`, `gcloud run deploy`, and IAM/Secret Manager mutations modify live cloud environments and **ALWAYS require explicit human approval (Gate 4)**. Ensure `connect-cloud-env` has been completed first.

---

## 1. Choosing Deployment Target: Vertex AI Agent Engine vs. Cloud Run

| Dimension | Vertex AI Agent Engine (`agent_engine`) | Google Cloud Run (`cloud_run`) |
| :--- | :--- | :--- |
| **Best For** | Stateful multi-turn agents, managed `VertexAiSessionService` & Memory Bank, Gemini Enterprise publishing, internal/A2A ecosystems. | Direct Flutter/React client SSE/WebSocket APIs enforcing Firebase Auth + App Check in custom FastAPI middleware, custom sidecars/containers. |
| **Session Persistence** | Built-in managed sessions & long-term memory out of the box. | Stateless container; wire `VertexAiSessionService`, Firestore, or Cloud SQL for durable sessions across instances. |
| **Auth Model** | Google IAM (`roles/aiplatform.user`) — call via a thin authenticated Cloud Run gateway when invoked by untrusted mobile/web clients! | Direct HTTPS endpoint (`--allow-unauthenticated` + Firebase Auth JWT & App Check middleware, or `--no-allow-unauthenticated` IAM). |
| **Scaling** | Managed agent runtime autoscaling. | Request/concurrency-based container autoscaling (`0` to `N`). |

---

## 2. Enhancing a Prototype for Production (`agents-cli scaffold enhance`)

Once your prototype inside `agents/<agent_name>/` passes local unit and `eval/` suites, layer in deployment manifests and optional CI/CD workflows without overwriting your `app/` agent code:

```bash
# Add Vertex AI Agent Engine deployment scaffolding:
agents-cli scaffold enhance agents/<agent_name> \
  --deployment-target agent_engine

# Or add Cloud Run container + deployment scaffolding:
agents-cli scaffold enhance agents/<agent_name> \
  --deployment-target cloud_run
```
- When newer ADK / `agents-cli` templates release, upgrade infrastructure non-destructively via:
  ```bash
  agents-cli scaffold upgrade agents/<agent_name>
  ```

---

## 3. Service Accounts, IAM & Secrets

1. **Dedicated Runtime Service Account:**
   Create `<agent-name>-sa@<project-id>.iam.gserviceaccount.com` with strictly minimum roles:
   - `roles/aiplatform.user` (to invoke Gemini models on Vertex AI)
   - `roles/cloudtrace.agent` & `roles/logging.logWriter` (for Cloud Trace & Cloud Logging)
   - `roles/datastore.user` *(only if tools read/write Firestore)*
   - `roles/secretmanager.secretAccessor` *(bound per individual secret, never project-wide if avoidable)*
2. **Third-Party Tool Secrets:**
   Store external API credentials in **Google Cloud Secret Manager**—never inside `pyproject.toml`, `.env` committed to git, or prompt instructions. Load them at runtime via environment bindings (`--set-secrets` on Cloud Run or Secret Manager client / env vars in Agent Engine).

---

## 4. Deploying the Agent (`agents-cli deploy`) — *Gate 4*

### 4.1 Deploy to Vertex AI Agent Engine
```bash
agents-cli deploy agent-engine \
  --project "${PROJECT_ID}" \
  --region "${REGION}" \
  --source agents/<agent_name> \
  --display-name "<agent-display-name>"
```
- `agents-cli` packages the agent wheel/dependencies, provisions or updates the Reasoning Engine / Agent Engine resource, enables Cloud Trace, and writes deployment metadata (resource name & revision) for downstream publishing or rollback.

### 4.2 Deploy to Cloud Run
```bash
agents-cli deploy cloud-run \
  --project "${PROJECT_ID}" \
  --region "${REGION}" \
  --source agents/<agent_name> \
  --service-name "<agent-service-name>" \
  --service-account "<agent-name>-sa@${PROJECT_ID}.iam.gserviceaccount.com"
```

### 4.3 Post-Deploy Smoke Check & Rollback
1. Send a single smoke-test turn verifying trace export in Cloud Trace and expected tool output.
2. If latency, error rate, or tool routing regresses:
   - **Cloud Run:** Shift 100% traffic back to the prior healthy revision immediately (`gcloud run services update-traffic <service> --to-revisions=<prev-rev>=100`).
   - **Agent Engine:** Redeploy the last green git tag or point your gateway's `AGENT_ENGINE_RESOURCE_NAME` env var back to the previous Reasoning Engine resource while triaging.

---

## 5. Publishing to Gemini Enterprise (`agents-cli publish gemini-enterprise`) — *Gate 4*

If the user asks to surface a deployed ADK agent inside **Gemini Enterprise** (Agentspace / Enterprise assistant catalog):

### 5.1 ADK vs. A2A Registration Modes
- **ADK Native Mode (Default for Agent Engine):** Links a deployed Vertex AI Agent Engine resource (`projects/.../locations/.../reasoningEngines/...`) directly into a Gemini Enterprise app—auto-detected from `deployment_metadata.json` when run inside `agents/<agent_name>/`.
- **A2A (Agent2Agent) Mode:** Registers an agent exposing an A2A-compliant Agent Card URL (for example, an ADK agent hosted on Cloud Run with `--a2a`).

### 5.2 Programmatic Command Reference
```bash
agents-cli publish gemini-enterprise \
  --project "${PROJECT_ID}" \
  --location "global" \
  --app-id "${GEMINI_ENTERPRISE_APP_ID}" \
  --display-name "Customer Support Concierge" \
  --description "Checks order fulfillment status and schedules callbacks." \
  --source agents/<agent_name>
```
Common flags & troubleshooting:
- `--agent-engine-id <RESOURCE_NAME>`: Explicitly pass the deployed Agent Engine resource URI if not auto-detected from deployment metadata.
- `--a2a-card-url <HTTPS_URL>`: Register in A2A mode instead of native Agent Engine mode.
- **`PERMISSION_DENIED` on publish:** Confirm Discovery Engine / Gemini Enterprise API (`discoveryengine.googleapis.com`) is enabled on `${PROJECT_ID}` and your caller holds `roles/discoveryengine.admin`.
