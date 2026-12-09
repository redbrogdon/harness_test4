#!/usr/bin/env bash
# Enables core Firebase, Cloud Run, Secret Manager, Tasks, Scheduler, and Vertex AI
# Google Cloud APIs on a target GCP project.
#
# Usage:
#   bash _agents/skills/connect-cloud-env/scripts/enable_gcp_apis.sh --project <PROJECT_ID> [--dry-run]

set -euo pipefail

PROJECT_ID=""
DRY_RUN="false"

usage() {
  cat <<'EOF'
Usage: enable_gcp_apis.sh --project <GCP_PROJECT_ID> [--dry-run]

Options:
  --project <ID>   Target Google Cloud / Firebase project ID (required).
  --dry-run        Print the gcloud command without executing it.
  -h, --help       Show this help message.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Error: --project requires a non-empty project ID." >&2
        usage >&2
        exit 1
      fi
      PROJECT_ID="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN="true"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: Unknown option '$1'." >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "${PROJECT_ID}" ]]; then
  echo "Error: --project <GCP_PROJECT_ID> is required." >&2
  usage >&2
  exit 1
fi

APIS=(
  "firebase.googleapis.com"
  "firestore.googleapis.com"
  "firebasestorage.googleapis.com"
  "firebaseappcheck.googleapis.com"
  "run.googleapis.com"
  "cloudbuild.googleapis.com"
  "artifactregistry.googleapis.com"
  "secretmanager.googleapis.com"
  "cloudtasks.googleapis.com"
  "cloudscheduler.googleapis.com"
  "aiplatform.googleapis.com"
  "cloudtrace.googleapis.com"
  "iamcredentials.googleapis.com"
)

echo "==> Target GCP Project: ${PROJECT_ID}"
echo "==> APIs to enable (${#APIS[@]}):"
for api in "${APIS[@]}"; do
  echo "    - ${api}"
done

if [[ "${DRY_RUN}" == "true" ]]; then
  echo "[DRY RUN] gcloud services enable ${APIS[*]} --project=${PROJECT_ID}"
  exit 0
fi

if ! command -v gcloud >/dev/null 2>&1; then
  echo "Error: 'gcloud' CLI is not installed or not on PATH. Run check-dev-env first." >&2
  exit 1
fi

gcloud services enable "${APIS[@]}" --project="${PROJECT_ID}"
echo "==> Successfully enabled all required GCP APIs on project '${PROJECT_ID}'."
