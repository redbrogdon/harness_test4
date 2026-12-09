---
name: check-dev-env
description: >-
  Verifies local CLI installation, versions, and authentication status strictly for
  the requested stack components. Use this skill before scaffolding a new client or
  backend, starting local emulators, provisioning cloud projects, or troubleshooting
  missing developer tooling.
---

# Check Development Environment (`check-dev-env`)

Always verify **only** the tools required by the user's selected stack—never demand Go, Flutter, or `agents-cli` installations if the project does not use them.

---

## Usage

Run the bundled cross-platform Python diagnostic script from the workspace root with flags matching the active or planned stack:

```bash
# Flutter + Firebase Local Emulator Suite
python3 _agents/skills/check-dev-env/scripts/check_dev_env.py --flutter --firebase

# React (Vite or Next.js) + Python Cloud Run API
python3 _agents/skills/check-dev-env/scripts/check_dev_env.py --react --cloud-run --python

# Google ADK Agent + Cloud Run + Live Cloud Auth Verification
python3 _agents/skills/check-dev-env/scripts/check_dev_env.py --adk --cloud-run --check-auth

# Machine-readable JSON output
python3 _agents/skills/check-dev-env/scripts/check_dev_env.py --flutter --firebase --json
```

---

## Supported Stack Flags & Checked Binaries

| Flag | Checked CLIs | Notes |
| :--- | :--- | :--- |
| `--flutter` | `flutter`, `dart` | Required for `add-client-flutter` and Dart Cloud Run services. |
| `--react` | `node`, `npm` | Required for `add-client-react` (Vite SPA or Next.js App Router). |
| `--firebase` | `firebase`, `java`, `node` | `java` (JDK 11+, JDK 21+ recommended) is required by Firestore/Storage Local Emulators. |
| `--cloud-run` | `gcloud` | Required for Cloud Run deployment, IAM, and Secret Manager integration. |
| `--python` | `python3`, `uv` | `uv` is the default fast package/virtualenv manager for FastAPI & ADK services. |
| `--go` | `go` | Required for Go (`chi` / `net/http`) Cloud Run services. |
| `--adk` | `python3`, `uv`, `agents-cli` | Required for `add-backend-adk-agent` scaffolding, evaluation, and deployment. |
| `--github` | `gh` | Required for PR automation and `add-cicd-github-actions` setup. |
| `--check-auth` | *(Auth probes)* | Also checks active login sessions for `firebase`, `gcloud`, and `gh` when their stack flags are passed. |

---

## Interpreting Results

1. **Exit Code `0` (`PASS` / `PASS WITH WARNINGS`):**
   - All required local CLIs for the requested flags are installed and runnable.
   - Proceed immediately with scaffolding or local emulator execution.
2. **Exit Code `1` (`FAIL`):**
   - One or more **required** binaries for the requested stack are missing from `PATH`.
   - Present the script's actionable install hint to the user and wait for confirmation before retrying scaffolding commands.
3. **Local-First vs. Cloud-Connected Mode:**
   - Do **not** pass `--check-auth` (or block progress on unauthenticated `gcloud` / `firebase` sessions) when working strictly against local mocks or the Firebase Local Emulator Suite.
   - Pass `--check-auth` when running `connect-cloud-env` or preparing a live deployment.
