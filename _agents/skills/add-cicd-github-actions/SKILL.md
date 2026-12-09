---
name: add-cicd-github-actions
description: >-
  Generates GitHub Actions CI/CD pipelines using keyless Google Cloud Workload
  Identity Federation (WIF)—zero long-lived service-account JSON keys—for
  strict polyglot PR verification, Cloud Run deployments, and Firebase
  rules/hosting deployments.
---

# Add CI/CD with GitHub Actions (Keyless Workload Identity Federation)

Provision secure, automated GitHub Actions pipelines for this monorepo using **Google Cloud Workload Identity Federation (OIDC)**. Never generate, download, or store long-lived GCP service-account JSON keys (`GCP_SA_KEY`) or legacy `FIREBASE_TOKEN` secrets.

---

## Security Architecture

1. **Zero Exported Keys:** GitHub's OIDC provider mints short-lived JWTs (`id-token: write`) per workflow run, exchanged via `google-github-actions/auth@v2` for ephemeral Google Cloud credentials.
2. **Repository-Scoped Attribute Condition:** The GCP OIDC provider enforces `assertion.repository == 'owner/repo'` at the IAM boundary so tokens from any other GitHub repository are rejected even if pool IDs are known.
3. **Gate 1 & Gate 4 Compliance:** Confirm single-project vs. `dev`+`prod` GitHub Environment layout (**Gate 1**) before scaffolding, and require explicit human confirmation (**Gate 4**, enforced by `_agents/hooks.json`) before running `gcloud iam` / `setup_workload_identity.sh` mutations.
4. **Two-Speed CI Gate:** Every PR and deploy pipeline executes `python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict` so unformatted files, linter warnings, bare `TODO`s, or failing tests block deployment automatically.

---

## Workflow

### Step 1: Interview & Confirm Topology (Gate 1)
Confirm three inputs with the user before writing workflows or running GCP setup:
1. **GitHub Repository (`owner/name`):** e.g., `acme-org/my-app`.
2. **Environment Strategy:**
   - **Single Project (Prototype):** Repository-level GitHub Variables targeting one GCP/Firebase project.
   - **Separated `dev` + `prod` (Production):** GitHub Environments (`dev` on `main` push, `prod` with required reviewers on release/manual dispatch), each storing its own `GCP_PROJECT_ID`, `GCP_WORKLOAD_IDENTITY_PROVIDER`, and `GCP_SERVICE_ACCOUNT`.
3. **Active Deployment Targets:**
   - PR Verification only (`ci.yml`)
   - Cloud Run services (`services/<name>/` -> `deploy-cloud-run.yml`)
   - Firebase rules & Hosting (`firebase/` + `apps/<web-or-flutter>/` -> `deploy-firebase.yml`)

---

### Step 2: Provision Keyless Workload Identity Federation (Gate 4)
Preview commands first with `--dry-run`, then run the bundled idempotent provisioning script for each target GCP project:

```bash
# 1. Preview all gcloud IAM commands safely without mutating cloud state
bash _agents/skills/add-cicd-github-actions/scripts/setup_workload_identity.sh \
  --project "my-gcp-project-id" \
  --repo "owner/repo-name" \
  --service-account "github-ci-deployer" \
  --target all \
  --dry-run

# 2. Execute after user approves Gate 4 prompt
bash _agents/skills/add-cicd-github-actions/scripts/setup_workload_identity.sh \
  --project "my-gcp-project-id" \
  --repo "owner/repo-name" \
  --service-account "github-ci-deployer" \
  --target all
```

Supported `--target` profiles for least-privilege IAM bindings:
- `cloud-run` — `roles/run.admin`, `roles/iam.serviceAccountUser`, `roles/artifactregistry.writer`, `roles/cloudbuild.builds.editor`
- `firebase` — `roles/firebasehosting.admin`, `roles/firebaserules.admin`, `roles/datastore.indexAdmin`, `roles/serviceusage.serviceUsageConsumer`
- `all` *(default)* — both sets above.

---

### Step 3: Set GitHub Repository / Environment Variables
`setup_workload_identity.sh` prints the exact non-secret identifiers required by the workflows. Configure them in **GitHub Settings -> Secrets and variables -> Actions -> Variables** (or via `gh variable set`):

| Variable Name | Example Value |
| :--- | :--- |
| `GCP_PROJECT_ID` | `my-gcp-project-id` |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | `projects/123456789/locations/global/workloadIdentityPools/github-actions-pool/providers/github-oidc-provider` |
| `GCP_SERVICE_ACCOUNT` | `github-ci-deployer@my-gcp-project-id.iam.gserviceaccount.com` |
| `GCP_REGION` | `us-central1` |

---

### Step 4: Scaffold Workflows into `.github/workflows/`
Copy and tailor only the templates matching the active workspace topology from `_agents/skills/add-cicd-github-actions/resources/`:

1. **Always Copy PR Verification (`ci.yml`):**
   - Source: `_agents/skills/add-cicd-github-actions/resources/ci.workflow.yml`
   - Destination: `.github/workflows/ci.yml`
   - Behavior: Reusable (`workflow_call`) + `pull_request` / `push` workflow that installs only the toolchains needed for active directories (`apps/*`, `packages/*`, `services/*`, `agents/*`, `firebase/`) and runs `python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict`.
2. **Cloud Run Services (`deploy-cloud-run.yml`, when `services/*` exists):**
   - Source: `_agents/skills/add-cicd-github-actions/resources/deploy_cloud_run.workflow.yml`
   - Destination: `.github/workflows/deploy-cloud-run.yml`
   - Tailor `SERVICE_NAME` and `SERVICE_DIR` (`services/<name>`) to match your service directory (or convert to a `matrix` if deploying multiple Cloud Run services).
3. **Firebase Rules & Hosting (`deploy-firebase.yml`, when `firebase/` exists):**
   - Source: `_agents/skills/add-cicd-github-actions/resources/deploy_firebase.workflow.yml`
   - Destination: `.github/workflows/deploy-firebase.yml`
   - Tailor `CLIENT_APP_DIR` (`apps/web` or `apps/mobile` for Flutter Web) or disable Hosting steps if deploying Firestore/Storage security rules only.

---

### Step 5: Verify Locally
1. Validate YAML syntax of generated `.github/workflows/*.yml` files.
2. Run `python3 _agents/skills/verify-codebase/scripts/verify_workspace.py --mode strict` locally so the initial CI push is guaranteed green.
3. Update `AGENTS.md` and `docs/PROGRESS.md` to record active CI/CD workflows.
