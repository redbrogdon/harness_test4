# Google ADK Python Code Patterns & Firebase Auth Integration

Self-contained reference for authoring modular Python agents with `google-adk` inside `agents/<agent_name>/`.

---

## 1. Agent Types & Multi-Agent Orchestration

ADK requires exporting a module-level `root_agent` inside your agent package (`app/agent.py`).

### 1.1 Single `LlmAgent` with Typed Tools & Structured Output Key
```python
"""Primary ADK root agent definition."""

from google.adk.agents import LlmAgent

from .callbacks import enforce_input_guardrail, log_tool_outcome
from .tools import lookup_order_status, schedule_callback

# Always verify active Gemini model IDs (e.g., gemini-2.5-flash / gemini-2.5-pro);
# never use retired gemini-2.0-* models.
DEFAULT_MODEL = "gemini-2.5-flash"

root_agent = LlmAgent(
    name="support_concierge",
    model=DEFAULT_MODEL,
    description="Resolves customer order inquiries and schedules support callbacks.",
    instruction="""You are a concise, accurate customer support concierge.
Current customer tier: {user:tier?}
1. Always call `lookup_order_status` before quoting delivery dates or refund eligibility.
2. Never invent order IDs; ask the user to clarify if missing.
""",
    tools=[lookup_order_status, schedule_callback],
    before_model_callback=enforce_input_guardrail,
    after_tool_callback=log_tool_outcome,
    output_key="last_concierge_reply",
)
```
*(Note: `{user:tier?}` with trailing `?` safely interpolates `session.state["user:tier"]` without raising a `KeyError` if unset.)*

### 1.2 Deterministic Workflow Agents (`SequentialAgent`, `ParallelAgent`, `LoopAgent`)
Use workflow agents instead of relying on LLM prompt instructions when execution order must be deterministic:

```python
"""Deterministic multi-agent orchestration patterns in ADK."""

from google.adk.agents import LlmAgent, LoopAgent, ParallelAgent, SequentialAgent
from google.adk.tools import ToolContext


def approve_draft(tool_context: ToolContext) -> dict[str, str]:
    """Signal that the draft meets all quality criteria and exit the refinement loop.

    Args:
        tool_context: Injected ADK runtime context used to escalate loop termination.

    Returns:
        Confirmation dictionary indicating loop completion.
    """
    tool_context.actions.escalate = True
    return {"status": "approved"}


# 1. Parallel fan-out: each branch writes to a distinct `output_key` in session.state!
parallel_research = ParallelAgent(
    name="parallel_research",
    sub_agents=[
        LlmAgent(
            name="policy_researcher",
            model="gemini-2.5-flash",
            instruction="Extract relevant policy clauses.",
            output_key="temp:policy_notes",
        ),
        LlmAgent(
            name="history_researcher",
            model="gemini-2.5-flash",
            instruction="Summarize prior account tickets.",
            output_key="temp:history_notes",
        ),
    ],
)

# 2. Iterative critique/refinement loop with hard max_iterations cap:
draft_refiner = LoopAgent(
    name="draft_refiner",
    max_iterations=3,
    sub_agents=[
        LlmAgent(
            name="drafter",
            model="gemini-2.5-flash",
            instruction="Write or revise the response using {temp:policy_notes?} and {temp:critique?}.",
            output_key="temp:draft",
        ),
        LlmAgent(
            name="critic",
            model="gemini-2.5-flash",
            instruction="Review {temp:draft}. Call `approve_draft` if accurate, else list fixes.",
            tools=[approve_draft],
            output_key="temp:critique",
        ),
    ],
)

# 3. End-to-end sequential pipeline:
pipeline_agent = SequentialAgent(
    name="resolution_pipeline",
    sub_agents=[parallel_research, draft_refiner],
)
```

> **`sub_agents` vs. `AgentTool`:**
> - Pass specialists via `sub_agents=[...]` when transferring conversational control to the sub-agent.
> - Wrap a specialist with `from google.adk.tools.agent_tool import AgentTool` (`tools=[AgentTool(agent=specialist)]`) when the parent agent should invoke the specialist like a function call and retain control of the final user reply.

---

## 2. Authoring Deterministic Python Tools

ADK inspects your function's **name, parameter type annotations, default values, and docstring** to build the Gemini tool declaration. Follow these four rules:

1. **Simple JSON-Serializable Signatures:** Use `str`, `int`, `float`, `bool`, `list[...]`, or `dict[str, ...]` for tool parameters (avoid complex custom classes in tool inputs; `tool_context: ToolContext` is injected automatically by ADK and hidden from the model).
2. **Comprehensive Google-Style Docstrings:** Explain *when* to call the tool, exact parameter formats, and return keys.
3. **Structured Error Payloads Over Exceptions:** Return `{"status": "error", "error_code": "...", "message": "..."}` on domain validation/not-found errors so the LLM can self-correct gracefully.
4. **Read Auth Identity from State, Never LLM Arguments:** Never let the LLM pass `user_id` as a tool parameter for sensitive lookups! Read the authenticated `uid` stored in `tool_context.state["user:uid"]` by your server boundary:

```python
"""Domain tools exposed to the ADK support concierge agent."""

from google.adk.tools import ToolContext


def lookup_order_status(order_id: str, tool_context: ToolContext) -> dict[str, object]:
    """Fetch fulfillment status and tracking metadata for a customer's order.

    Call this tool whenever the user asks where an order is, whether it has
    shipped, or whether it qualifies for a return.

    Args:
        order_id: Alphanumeric order identifier formatted like 'ORD-10492'.
        tool_context: Injected ADK tool context providing verified user state.

    Returns:
        A dictionary with `status` ('success' or 'error') and order details or
        an actionable `message` explaining why lookup failed.
    """
    normalized_id = order_id.strip().upper()
    if not normalized_id.startswith("ORD-"):
        return {
            "status": "error",
            "error_code": "INVALID_ORDER_ID_FORMAT",
            "message": "Order IDs must start with 'ORD-' (for example, 'ORD-10492').",
        }

    verified_uid = tool_context.state.get("user:uid")
    if not verified_uid:
        return {
            "status": "error",
            "error_code": "UNAUTHENTICATED",
            "message": "Authenticated user context is required to inspect orders.",
        }

    # Replace with Firestore / backend repository query filtered by `ownerId == verified_uid`.
    tool_context.state["temp:last_checked_order_id"] = normalized_id
    return {
        "status": "success",
        "order_id": normalized_id,
        "fulfillment_state": "IN_TRANSIT",
        "estimated_delivery": "2026-11-08",
    }
```

---

## 3. State Scopes (`session.state` & `ToolContext.state`)

| Prefix | Example Key | Persistence Scope | Typical Usage |
| :--- | :--- | :--- | :--- |
| `temp:` | `temp:draft` | Current turn/invocation only | Intermediate tool outputs, multi-agent scratchpads. |
| *(none)* | `active_ticket_id` | Current `Session` | Multi-turn conversational context within a chat thread. |
| `user:` | `user:uid`, `user:tier` | Across all sessions for `user_id` *(with persistent `SessionService`)* | Verified user identity, language/locale preferences. |
| `app:` | `app:feature_flags` | Shared across all users of `app_name` | Global catalog versions, policy constants. |

Always mutate state via `tool_context.state[key] = value` or `callback_context.state[key] = value` (or `output_key` on an `LlmAgent`) so ADK records `EventActions.state_delta` cleanly in the session event log!

---

## 4. Guardrail & Audit Callbacks (`app/callbacks.py`)

Returning a `types.Content` from `before_model_callback` (or a `dict` from `before_tool_callback`) **short-circuits** execution immediately without calling the model or tool:

```python
"""Lifecycle callbacks enforcing input guardrails and tool audit logging."""

from typing import Any

from google.adk.agents.callback_context import CallbackContext
from google.adk.models import LlmRequest, LlmResponse
from google.adk.tools.base_tool import BaseTool
from google.adk.tools.tool_context import ToolContext
from google.genai import types


def enforce_input_guardrail(
    callback_context: CallbackContext,
    llm_request: LlmRequest,
) -> LlmResponse | None:
    """Block oversized prompts before incurring Gemini token spend."""
    latest_text = ""
    if llm_request.contents and llm_request.contents[-1].parts:
        latest_text = "".join(
            part.text or "" for part in llm_request.contents[-1].parts
        )
    if len(latest_text) > 8000:
        return LlmResponse(
            content=types.Content(
                role="model",
                parts=[types.Part.from_text(text="Please shorten your message under 8,000 characters.")],
            )
        )
    return None


def log_tool_outcome(
    tool: BaseTool,
    args: dict[str, Any],
    tool_context: ToolContext,
    tool_response: dict[str, Any],
) -> dict[str, Any] | None:
    """Record non-PII tool execution telemetry on session state."""
    tool_context.state["temp:last_tool_name"] = tool.name
    tool_context.state["temp:last_tool_status"] = tool_response.get("status", "unknown")
    return None
```

---

## 5. Exposing ADK Behind Firebase Auth + App Check (Flutter / React Clients)

Never expose raw `adk api_server` directly to the public internet, because unauthenticated callers could pass arbitrary `user_id` strings! Wrap the ADK `Runner` in a FastAPI endpoint protected by Firebase Auth Bearer JWT + App Check verification (whether deployed to Cloud Run or called via an authenticated gateway in front of Vertex AI Agent Engine):

```python
"""Authenticated FastAPI SSE streaming gateway for Flutter & React clients."""

import json
from collections.abc import AsyncIterator
from typing import Annotated

from fastapi import Depends, FastAPI, HTTPException, status
from fastapi.responses import StreamingResponse
from google.adk.runners import Runner
from google.adk.sessions import InMemorySessionService
from google.genai import types
from pydantic import BaseModel, Field

from .agent import root_agent
# Reuse the Firebase Auth + App Check dependency from `add-backend-cloud-run`:
from .auth import AuthenticatedUser, require_authenticated_user

APP_NAME = "concierge_agent"
session_service = InMemorySessionService()  # Swap with VertexAiSessionService in production
runner = Runner(app_name=APP_NAME, agent=root_agent, session_service=session_service)

app = FastAPI(title="Authenticated ADK Gateway")


class ChatTurnRequest(BaseModel):
    """Client chat request scoped automatically to the caller's Firebase UID."""

    session_id: str = Field(min_length=1, max_length=128)
    message: str = Field(min_length=1, max_length=8000)


@app.post("/v1/agent/stream")
async def stream_agent_turn(
    body: ChatTurnRequest,
    user: Annotated[AuthenticatedUser, Depends(require_authenticated_user)],
) -> StreamingResponse:
    """Stream ADK agent events as Server-Sent Events bound to `user.uid`."""
    existing = await session_service.get_session(
        app_name=APP_NAME,
        user_id=user.uid,
        session_id=body.session_id,
    )
    if existing is None:
        await session_service.create_session(
            app_name=APP_NAME,
            user_id=user.uid,
            session_id=body.session_id,
            state={"user:uid": user.uid},
        )

    content = types.Content(
        role="user",
        parts=[types.Part.from_text(text=body.message)],
    )

    async def event_generator() -> AsyncIterator[str]:
        async for event in runner.run_async(
            user_id=user.uid,
            session_id=body.session_id,
            new_message=content,
        ):
            if event.content and event.content.parts:
                chunk_text = "".join(p.text or "" for p in event.content.parts)
                if chunk_text:
                    payload = json.dumps({"text": chunk_text, "is_final": event.is_final_response()})
                    yield f"data: {payload}\n\n"

    return StreamingResponse(event_generator(), media_type="text/event-stream")
```
