---
name: add-backend-adk-agent
description: Scaffolds, authors, evaluates, instruments, and deploys stateful Python AI agents inside agents/<agent_name>/ using Google Agent Development Kit (ADK) and agents-cli, targeting Vertex AI Agent Engine or Cloud Run.
---

# Add Backend — Google ADK Agent (`add-backend-adk-agent`)

Use this skill whenever an application requires **multi-turn stateful AI agents**, deterministic **tool-calling**, **multi-agent orchestration** (`SequentialAgent`, `ParallelAgent`, `LoopAgent`), **evaluation gates** (trajectory & LLM-as-judge), or managed deployment to **Vertex AI Agent Engine** / **Cloud Run**.

> **When NOT to use ADK:** For simple one-shot client-side multimodal prompts or structured JSON extraction that need zero server secrets or multi-step tools, prefer **Firebase AI Logic** (`add-backend-firebase`).

---

## 1. End-to-End Prototype-First Lifecycle (`agents-cli`)

Always place ADK projects under `agents/<agent_name>/` and manage scaffolding via `agents-cli` (formerly `agent-starter-pack`) rather than hand-writing runtime boilerplate.

### Phase 1: Scaffold Prototype (`agents-cli scaffold create`)
Start lightweight locally first—defer deployment/CI Terraform clutter until the agent's behavior passes local evaluation:

```bash
# Prototype-first creation inside agents/<agent_name>/
agents-cli scaffold create agents/<agent_name> \
  --agent adk_base \
  --prototype
```
- **Code Preservation Rule:** Preserve generated deployment/runtime entrypoints (`agent_engine_app.py` / `server.py` / `pyproject.toml` metadata) intact so `scaffold enhance` and `scaffold upgrade` work cleanly later. Keep custom domain logic modular inside `app/agent.py`, `app/tools/`, `app/callbacks/`, and `app/prompts/`.
- If your agent will deploy to **Cloud Run**, also enable `cloud-run-mcp`:
  ```bash
  python3 _agents/skills/kickoff-new-project/scripts/configure_plugins.py --enable cloud-run-mcp
  ```

### Phase 2: Author Agents, Tools, State & Callbacks
Read [references/adk_code_patterns.md](references/adk_code_patterns.md) before writing agent code:
- **Agent Orchestration Primitives:**
  - `LlmAgent` (`Agent`): Model-driven reasoning, routing, and tool execution (`root_agent` exported in `agent.py`).
  - `SequentialAgent`: Deterministic step-by-step pipeline (`[researcher, drafter, critic]`).
  - `ParallelAgent`: Concurrent fan-out across independent sub-agents (`output_key` writes isolated state slots).
  - `LoopAgent`: Bounded iterative refinement (`max_iterations=3`) until an exit tool escalates (`tool_context.actions.escalate = True`).
- **Typed Python Tools:** Every tool function MUST have explicit Python type hints and a clear Google-style docstring (`Args:`, `Returns:`)—ADK compiles function signatures and docstrings directly into the LLM's tool schema! Return structured dictionaries (`{"status": "success", ...}` or `{"status": "error", "error_code": "...", "message": "..."}`) rather than raising uncaught exceptions for recoverable domain errors.
- **Scoped Session State (`session.state` / `ToolContext.state`):** Always namespace keys with explicit scope prefixes:
  - `temp:<key>` — Single-invocation scratchpad (discarded after turn completes).
  - *(unprefixed)* `<key>` — Current conversation `session` scope.
  - `user:<key>` — Cross-session preferences/memory scoped to the verified `user_id`.
  - `app:<key>` — Global application-wide configuration/read-only state.
- **Client Auth Bridge:** When Flutter or React clients call an ADK agent over HTTP/SSE, verify `Authorization: Bearer <Firebase-ID-Token>` + `X-Firebase-AppCheck` at the FastAPI boundary and bind the verified Firebase `uid` directly to ADK's `user_id` so a client can never spoof another user's `user:*` state or session history.
- **SDK & Model Freshness:** Always use `google-adk` paired with the unified `google-genai` SDK (`from google import genai`) and active `gemini-2.5-*` (or newer) model IDs. Never import deprecated `google-generativeai` or `vertexai.generative_models`, and never hardcode retired `gemini-1.x` or `gemini-2.0-*` models.

### Phase 3: Local Interactive Testing & Evaluation Flywheel
1. **Run Locally (Port `8000`):**
   ```bash
   # Interactive browser dev UI + trace inspector:
   uv run --directory agents/<agent_name> adk web --port 8000

   # Headless API server for local Flutter / React integration (see run-local-stack):
   uv run --directory agents/<agent_name> adk api_server --port 8000 --allow_origins=http://localhost:5173,http://localhost:3000
   ```
   *(Note: Local ADK runs on **`8000`**, Cloud Run services run on **`8080`**, and Firestore Emulator runs on **`8081`**—zero port conflicts!)*
2. **Evaluate Quality (`eval/`):**
   Read [references/adk_eval_and_observability.md](references/adk_eval_and_observability.md) to build `eval/*.evalset.json` and `eval/test_config.json`:
   - Cover happy paths, multi-tool trajectory accuracy (`tool_trajectory_avg_score`), LLM-as-judge rubric quality, and adversarial prompt-injection / out-of-scope refusals.
   - Run automated evaluations in `pytest` and via CLI before any cloud deployment:
     ```bash
     uv run --directory agents/<agent_name> adk eval app eval/core_flows.evalset.json --config_file_path=eval/test_config.json
     uv run --directory agents/<agent_name> pytest
     ```

### Phase 4: Observability & PII Hygiene
Configure OpenTelemetry / **Cloud Trace** spans and optional **BigQuery Agent Analytics** logging (see [references/adk_eval_and_observability.md](references/adk_eval_and_observability.md)):
- Redact secrets, auth tokens, and sensitive PII before emitting prompt/response payloads to logs or analytics tables.

### Phase 5: Enhance, Deploy & Publish (Gate 4 Protected)
Read [references/adk_deploy_and_publish.md](references/adk_deploy_and_publish.md) when transitioning from prototype to production:
1. **Enhance Prototype with Deployment Infrastructure:**
   ```bash
   agents-cli scaffold enhance agents/<agent_name> \
     --deployment-target agent_engine   # or `cloud_run`
   ```
   *(Use `agents-cli scaffold upgrade agents/<agent_name>` later to pull template/SDK updates cleanly.)*
2. **Deploy (Requires Gate 1 Cloud Connection + Gate 4 Confirmation):**
   - **Vertex AI Agent Engine (`agent_engine`):** Managed sessions, memory bank, and autoscaling for stateful multi-turn agents.
   - **Cloud Run (`cloud_run`):** Custom FastAPI HTTP/SSE/WebSocket ingress, Firebase Auth + App Check middleware right at the edge, VPC/sidecar control.
   - **NEVER execute `agents-cli deploy` or `agents-cli publish` without explicit Gate 4 human confirmation.**
3. **Optional Enterprise Registration:**
   Register deployed agents into Gemini Enterprise via `agents-cli publish gemini-enterprise` when building internal/workspace-integrated assistants.

---

## 2. Workspace Housekeeping Checklist

After scaffolding or updating `agents/<agent_name>/`:
- Apply canonical Python formatting, lints, and strict type checks (`ruff format`, `ruff check`, `pyright`).
- Document the agent's purpose, local port (`8000`), eval command, and deployment target in `AGENTS.md` and `docs/PROGRESS.md`.
