---
trigger: glob
globs: "agents/**/*.py,agents/**/*.yaml,agents/**/*.json,agents/**/pyproject.toml"
---

# Google ADK & Vertex AI Agent Engine Conventions

## 1. Prototype-First ADK Lifecycle (`agents-cli`)
- Scaffold and manage agents inside `agents/<agent-name>/` using `agents-cli` (`scaffold create`, `scaffold enhance`, `scaffold upgrade`) rather than hand-rolling boilerplate infrastructure.
- Preserve generated deployment/runtime entrypoints intact; keep custom business logic modular inside agent definitions, tools, callbacks, and prompts.

## 2. Agent, Tool, State & Model Freshness
- Use `google.adk` and the unified **`google-genai`** SDK (`from google import genai`) with current `gemini-2.5-*` (or newer) model IDs—never import deprecated `google.generativeai` (`google-generativeai`) or `vertexai.generative_models`, and never reference retired `gemini-1.x` / `gemini-pro` model strings.
- Write clear, deterministic docstrings and type annotations on every Python tool function—ADK exposes function signatures and docstrings directly to the model as tool schemas!
- Keep tool functions idempotent where possible and return structured dictionaries (`{"status": "success", ...}` or actionable error payloads) rather than raising unhandled exceptions for recoverable domain errors.
- Store conversational/workflow state explicitly in ADK `session.state` / `ToolContext.state` with documented key prefixes (`user:`, `app:`, `temp:`).

## 3. Evaluation, Observability & Deployment
- Maintain an evaluation dataset (`eval/`) alongside every ADK agent covering happy paths, tool-selection accuracy, and adversarial edge cases before deploying to **Vertex AI Agent Engine** or **Cloud Run**.
- Enable Cloud Trace / OpenTelemetry instrumentation and avoid logging raw PII or secrets in prompt/response telemetry.
- Require **Gate 4** human confirmation before running `agents-cli deploy` or `agents-cli publish`.
