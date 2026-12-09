---
trigger: glob
globs: "services/**/*.py,services/**/pyproject.toml,services/**/Dockerfile"
---

# Cloud Run — Python (`FastAPI` + `uv`) Conventions

## 1. Tooling & Project Layout
- Manage dependencies and virtual environments exclusively with **`uv`** (`pyproject.toml` + `uv.lock`).
- Format and lint with **`ruff`** (`uv run ruff format` and `uv run ruff check`) and type-check with **`pyright`** or **`mypy`**.
- Organize each service under `services/<name>/src/<pkg>/` (`main.py`, `api/routes/`, `domain/`, `adapters/`, `auth.py`, `config.py`) and `tests/`.

## 2. Stateless Serverless & Cloud Run Standards
- Bind HTTP server to `0.0.0.0` reading `PORT` from the environment (default `8080`).
- Keep containers stateless: never rely on local disk persistence across requests or background threads surviving after an HTTP response returns (use **Cloud Tasks** or **Cloud Scheduler** for background/deferred work).
- Read secrets via environment variables injected from **Google Cloud Secret Manager** at Cloud Run deploy time (`--set-secrets`), with local `.env.example` documentation only.
- Emit structured JSON logs to `stdout` including Cloud Run trace correlation (`logging.googleapis.com/trace` parsed from `X-Cloud-Trace-Context`).

## 3. Auth, Contracts, AI SDKs & Docstrings
- Verify `Authorization: Bearer <Firebase-ID-Token>` (and `X-Firebase-AppCheck` when client-facing) via reusable FastAPI `Depends(...)` dependencies.
- Define explicit Pydantic v2 request/response models on every route so FastAPI generates an accurate **OpenAPI 3.1** schema (`docs/specs/<feature>/openapi.yaml`).
- When calling Gemini or Vertex AI from Python, use the unified **`google-genai`** SDK (`from google import genai`) and current `gemini-2.5-*` (or newer) configurable model IDs—never import deprecated `google-generativeai` (`google.generativeai`) or `vertexai.generative_models`, and never hardcode retired `gemini-1.x` models.
- Write Google-style docstrings (`Args:`, `Returns:`, `Raises:`) on all public modules, classes, dependencies, and route handlers (formatted with Ruff's default `line-length = 100`).
