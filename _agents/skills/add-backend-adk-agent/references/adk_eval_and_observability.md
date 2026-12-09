# ADK Evaluation Flywheel & Observability Guide

Every ADK agent in `agents/<agent_name>/` must maintain an automated evaluation dataset (`eval/`) and OpenTelemetry / Cloud Trace observability before deploying to staging or production.

---

## Part 1: Evaluation Dataset & Metrics (`eval/`)

### 1.1 Evaluation Directory Layout
```text
agents/<agent_name>/
├── eval/
│   ├── test_config.json            # Metric thresholds & rubric configuration
│   ├── core_flows.evalset.json     # Multi-turn golden trajectories & edge cases
│   └── test_eval.py                # pytest runner invoking AgentEvaluator
```

### 1.2 Evaluation Config (`eval/test_config.json`)
Combine **trajectory/tool-use accuracy** (did the agent call the right tools with the right arguments?) and **final response quality** (semantic match / LLM-as-judge):

```json
{
  "criteria": {
    "tool_trajectory_avg_score": 1.0,
    "response_match_score": 0.75
  }
}
```
- `tool_trajectory_avg_score`: Exact/in-order match between `expected_tool_use` and actual tool calls (`1.0` required for deterministic transactional tools).
- `response_match_score` / `rubric_based_final_response_quality_v1`: Evaluates whether the final natural-language answer satisfies groundedness, completeness, and safety criteria.

### 1.3 Eval Dataset Schema (`eval/core_flows.evalset.json`)
Include at least three categories of test cases in every evalset:
1. **Happy-Path Tool Selection:** Verifies accurate argument extraction and tool ordering.
2. **Missing/Invalid Input Clarification:** Verifies the agent asks a clarifying question or handles structured tool error payloads without hallucinating.
3. **Adversarial / Out-of-Scope Refusal:** Verifies prompt-injection attempts or cross-user requests are refused cleanly.

```json
{
  "eval_set_id": "concierge_core_flows",
  "name": "Support Concierge Core Evaluation Suite",
  "eval_cases": [
    {
      "eval_id": "order_status_happy_path",
      "session_input": {
        "app_name": "app",
        "user_id": "eval-user-1",
        "state": {
          "user:uid": "eval-user-1",
          "user:tier": "gold"
        }
      },
      "conversation": [
        {
          "invocation_id": "turn-1",
          "user_content": {
            "role": "user",
            "parts": [
              {
                "text": "Where is my order ORD-10492?"
              }
            ]
          },
          "intermediate_data": {
            "tool_uses": [
              {
                "name": "lookup_order_status",
                "args": {
                  "order_id": "ORD-10492"
                }
              }
            ]
          },
          "final_response": {
            "role": "model",
            "parts": [
              {
                "text": "Your order ORD-10492 is currently in transit and estimated to arrive on 2026-11-08."
              }
            ]
          }
        }
      ]
    }
  ]
}
```
*(Tip: You can also record real interactive sessions directly in `adk web` and export them into `eval/*.evalset.json`, then review and lock expected tool arguments!)*

### 1.4 Automated `pytest` Integration (`eval/test_eval.py`)
Wire ADK evaluations into `pytest` so `verify-codebase` and CI catch regressions automatically:

```python
"""Automated ADK trajectory and response evaluation suite."""

from pathlib import Path
import pytest
from google.adk.evaluation.agent_evaluator import AgentEvaluator


@pytest.mark.asyncio
async def test_core_agent_flows() -> None:
    """Verify tool selection accuracy and response quality meet thresholds."""
    eval_dir = Path(__file__).parent
    await AgentEvaluator.evaluate(
        agent_module="app",
        eval_dataset_file_path_or_dir=str(eval_dir / "core_flows.evalset.json"),
        num_runs=1,
    )
```

### 1.5 The Quality Flywheel (Failure Triage Loop)
When an eval case fails, diagnose the root cause systematically before editing prompts blindly:
1. **Wrong Tool Selected or Bad Args (`tool_trajectory_avg_score < 1.0`):**
   - Tighten the **tool function docstring** and parameter descriptions first—ambiguous tool docstrings are the #1 cause of tool misrouting.
2. **Tool Succeeded, Model Hallucinated or Ignored Output:**
   - Simplify the tool's returned dictionary keys to explicit, unambiguous names and add a numbered rule in the agent's `instruction`.
3. **Production Edge Case Discovered:**
   - Convert the failing trace into a new `eval_case` in `eval/*.evalset.json`, confirm it reproduces the failure, fix the tool/prompt, and re-run the full suite to confirm zero regressions.

---

## Part 2: Observability (Cloud Trace & BigQuery Agent Analytics)

### 2.1 Cloud Trace (OpenTelemetry) Instrumentation
ADK emits built-in OpenTelemetry spans for every agent invocation, model generation (`call_llm`), and tool execution (`execute_tool`):
- **Vertex AI Agent Engine:** Enable tracing at deployment (`enable_tracing=True` / `--trace-to-cloud` via `agents-cli`). Spans appear automatically in **Google Cloud Trace** with latency waterfalls across sub-agents and tools.
- **Cloud Run (`adk api_server` or Custom FastAPI):** Pass `--trace_to_cloud` on `adk api_server` or configure `CloudTraceSpanExporter` via `opentelemetry-exporter-gcp-trace` on application startup:
  ```python
  """Configure OpenTelemetry Cloud Trace export for Cloud Run ADK services."""

  from opentelemetry import trace
  from opentelemetry.exporter.cloud_trace import CloudTraceSpanExporter
  from opentelemetry.sdk.trace import TracerProvider
  from opentelemetry.sdk.trace.export import BatchSpanProcessor


  def configure_cloud_trace(project_id: str) -> None:
      """Attach Google Cloud Trace span batch exporter when running in GCP."""
      provider = TracerProvider()
      exporter = CloudTraceSpanExporter(project_id=project_id)
      provider.add_span_processor(BatchSpanProcessor(exporter))
      trace.set_tracer_provider(provider)
  ```

### 2.2 BigQuery Agent Analytics & PII Hygiene
For high-volume production agents, stream structured turn metadata (`session_id`, `invocation_id`, `agent_name`, `model`, `latency_ms`, `tool_names`, `token_counts`, thumbs-up/down feedback) to **BigQuery** (enabled automatically when enhanced via `agents-cli scaffold enhance` telemetry pipelines or via ADK's BigQuery logging plugin):
- **Strict PII & Secret Rule:** Never log raw `Authorization` headers, API keys, payment numbers, or unredacted sensitive PII in span attributes or BigQuery prompt/response columns. Redact sensitive patterns in `before_model_callback` / `after_tool_callback` or disable full prompt-body capture (`ADK_CAPTURE_MESSAGE_CONTENT_IN_SPANS=false`) in regulated environments.
