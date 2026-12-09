#!/usr/bin/env bash
# ==============================================================================
# Provision Keyless Google Cloud Workload Identity Federation (WIF) for GitHub
# ==============================================================================
# Creates an idempotent Workload Identity Pool, GitHub OIDC Provider scoped
# strictly to a single owner/repo, and a least-privilege deploy Service Account
# with zero exported service-account JSON keys.
#
# Usage:
#   bash _agents/skills/add-cicd-github-actions/scripts/setup_workload_identity.sh \
#     --project <gcp-project-id> \
#     --repo <owner/name> \
#     [--service-account github-ci-deployer] \
#     [--pool github-actions-pool] \
#     [--provider github-oidc-provider] \
#     [--target all|cloud-run|firebase] \
#     [--dry-run]
# ==============================================================================

set -euo pipefail

PROJECT_ID=""
GITHUB_REPO=""
SA_NAME="github-ci-deployer"
POOL_ID="github-actions-pool"
PROVIDER_ID="github-oidc-provider"
DEPLOY_TARGET="all"
DRY_RUN="false"

print_usage() {
  cat <<'EOF'
Usage: setup_workload_identity.sh --project <PROJECT_ID> --repo <OWNER/REPO> [options]

Required:
  --project <id>            Google Cloud Project ID
  --repo <owner/name>       GitHub repository in 'owner/name' format

Options:
  --service-account <name>  Deployer service account ID (default: github-ci-deployer)
  --pool <id>               Workload Identity Pool ID (default: github-actions-pool)
  --provider <id>           OIDC Provider ID (default: github-oidc-provider)
  --target <mode>           IAM role profile: all | cloud-run | firebase (default: all)
  --dry-run                 Print gcloud commands without mutating GCP resources
  -h, --help                Show this help message
EOF
}

run_cmd() {
  if [[ "${DRY_RUN}" == "true" ]]; then
    printf '[dry-run] %s\n' "$*"
    return 0
  fi
  "$@"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project)
      PROJECT_ID="${2:-}"
      shift 2
      ;;
    --repo)
      GITHUB_REPO="${2:-}"
      shift 2
      ;;
    --service-account)
      SA_NAME="${2:-}"
      shift 2
      ;;
    --pool)
      POOL_ID="${2:-}"
      shift 2
      ;;
    --provider)
      PROVIDER_ID="${2:-}"
      shift 2
      ;;
    --target)
      DEPLOY_TARGET="${2:-}"
      shift 2
      ;;
    --dry-run)
      DRY_RUN="true"
      shift
      ;;
    -h|--help)
      print_usage
      exit 0
      ;;
    *)
      printf 'Error: Unknown argument "%s"\n\n' "$1" >&2
      print_usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "${PROJECT_ID}" || -z "${GITHUB_REPO}" ]]; then
  printf 'Error: Both --project and --repo are required.\n\n' >&2
  print_usage >&2
  exit 1
fi

if [[ ! "${GITHUB_REPO}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  printf 'Error: --repo "%s" must match "owner/name" format.\n' "${GITHUB_REPO}" >&2
  exit 1
fi

case "${DEPLOY_TARGET}" in
  all|cloud-run|firebase) ;;
  *)
    printf 'Error: --target must be one of: all, cloud-run, firebase.\n' >&2
    exit 1
    ;;
esac

if ! command -v gcloud >/dev/null 2>&1; then
  printf 'Error: gcloud CLI is not installed or not on PATH.\n' >&2
  exit 1
fi

SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

printf '==> Enabling required IAM & STS APIs on project "%s"...\n' "${PROJECT_ID}"
run_cmd gcloud services enable \
  iam.googleapis.com \
  iamcredentials.googleapis.com \
  sts.googleapis.com \
  cloudresourcemanager.googleapis.com \
  --project="${PROJECT_ID}"

if [[ "${DRY_RUN}" == "true" ]]; then
  PROJECT_NUMBER="<PROJECT_NUMBER>"
else
  PROJECT_NUMBER="$(gcloud projects describe "${PROJECT_ID}" --format='value(projectNumber)')"
fi

POOL_FULL_NAME="projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL_ID}"
PROVIDER_FULL_NAME="${POOL_FULL_NAME}/providers/${PROVIDER_ID}"

printf '==> Ensuring Workload Identity Pool "%s" exists...\n' "${POOL_ID}"
if [[ "${DRY_RUN}" == "false" ]] && gcloud iam workload-identity-pools describe "${POOL_ID}" \
  --project="${PROJECT_ID}" --location="global" >/dev/null 2>&1; then
  printf '    Pool "%s" already exists; skipping create.\n' "${POOL_ID}"
else
  run_cmd gcloud iam workload-identity-pools create "${POOL_ID}" \
    --project="${PROJECT_ID}" \
    --location="global" \
    --display-name="GitHub Actions Pool"
fi

printf '==> Ensuring OIDC Provider "%s" scoped to "%s" exists...\n' "${PROVIDER_ID}" "${GITHUB_REPO}"
ATTRIBUTE_MAPPING="google.subject=assertion.sub,attribute.actor=assertion.actor,attribute.repository=assertion.repository,attribute.repository_owner=assertion.repository_owner,attribute.ref=assertion.ref"
# Restrict token exchange at the provider boundary to the exact GitHub repository.
ATTRIBUTE_CONDITION="assertion.repository == '${GITHUB_REPO}'"

if [[ "${DRY_RUN}" == "false" ]] && gcloud iam workload-identity-pools providers describe "${PROVIDER_ID}" \
  --project="${PROJECT_ID}" --location="global" --workload-identity-pool="${POOL_ID}" >/dev/null 2>&1; then
  run_cmd gcloud iam workload-identity-pools providers update-oidc "${PROVIDER_ID}" \
    --project="${PROJECT_ID}" \
    --location="global" \
    --workload-identity-pool="${POOL_ID}" \
    --attribute-mapping="${ATTRIBUTE_MAPPING}" \
    --attribute-condition="${ATTRIBUTE_CONDITION}"
else
  run_cmd gcloud iam workload-identity-pools providers create-oidc "${PROVIDER_ID}" \
    --project="${PROJECT_ID}" \
    --location="global" \
    --workload-identity-pool="${POOL_ID}" \
    --display-name="GitHub OIDC Provider" \
    --issuer-uri="https://token.actions.githubusercontent.com" \
    --attribute-mapping="${ATTRIBUTE_MAPPING}" \
    --attribute-condition="${ATTRIBUTE_CONDITION}"
fi

printf '==> Ensuring least-privilege Service Account "%s" exists...\n' "${SA_EMAIL}"
if [[ "${DRY_RUN}" == "false" ]] && gcloud iam service-accounts describe "${SA_EMAIL}" \
  --project="${PROJECT_ID}" >/dev/null 2>&1; then
  printf '    Service Account "%s" already exists; skipping create.\n' "${SA_EMAIL}"
else
  run_cmd gcloud iam service-accounts create "${SA_NAME}" \
    --project="${PROJECT_ID}" \
    --display-name="GitHub Actions Deployer (${GITHUB_REPO})"
fi

ROLES=()
if [[ "${DEPLOY_TARGET}" == "all" || "${DEPLOY_TARGET}" == "cloud-run" ]]; then
  ROLES+=(
    "roles/run.admin"
    "roles/iam.serviceAccountUser"
    "roles/artifactregistry.writer"
    "roles/cloudbuild.builds.editor"
  )
fi
if [[ "${DEPLOY_TARGET}" == "all" || "${DEPLOY_TARGET}" == "firebase" ]]; then
  ROLES+=(
    "roles/firebasehosting.admin"
    "roles/firebaserules.admin"
    "roles/datastore.indexAdmin"
    "roles/serviceusage.serviceUsageConsumer"
  )
fi

printf '==> Granting "%s" deploy roles to "%s"...\n' "${DEPLOY_TARGET}" "${SA_EMAIL}"
for role in "${ROLES[@]}"; do
  run_cmd gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${SA_EMAIL}" \
    --role="${role}" \
    --condition=None \
    --quiet >/dev/null
done

printf '==> Binding roles/iam.workloadIdentityUser strictly to repo "%s"...\n' "${GITHUB_REPO}"
run_cmd gcloud iam service-accounts add-iam-policy-binding "${SA_EMAIL}" \
  --project="${PROJECT_ID}" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/${POOL_FULL_NAME}/attribute.repository/${GITHUB_REPO}" \
  --quiet >/dev/null

cat <<EOF

================================================================================
Keyless Workload Identity Federation Ready! (Zero JSON keys created)
================================================================================
Configure these GitHub Repository (or Environment) Variables:

  GCP_PROJECT_ID=${PROJECT_ID}
  GCP_WORKLOAD_IDENTITY_PROVIDER=${PROVIDER_FULL_NAME}
  GCP_SERVICE_ACCOUNT=${SA_EMAIL}
  GCP_REGION=us-central1

Optional GitHub CLI one-liners:
  gh variable set GCP_PROJECT_ID --repo "${GITHUB_REPO}" --body "${PROJECT_ID}"
  gh variable set GCP_WORKLOAD_IDENTITY_PROVIDER --repo "${GITHUB_REPO}" --body "${PROVIDER_FULL_NAME}"
  gh variable set GCP_SERVICE_ACCOUNT --repo "${GITHUB_REPO}" --body "${SA_EMAIL}"
  gh variable set GCP_REGION --repo "${GITHUB_REPO}" --body "us-central1"
================================================================================
EOF
