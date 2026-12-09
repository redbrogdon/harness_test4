# Cloud Run Starter Template — Python (`FastAPI` + `uv`)

Use these idiomatic starter patterns when scaffolding `services/<service_name>/` in Python.

---

## 1. Environment Configuration (`src/<pkg>/config.py`)

```python
"""Runtime configuration loaded from environment variables and Secret Manager."""

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Typed service configuration backed by environment variables."""

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    service_name: str = "api-service"
    gcp_project_id: str = "demo-app"
    port: int = 8080
    enforce_app_check: bool = True
    allowed_origins: list[str] = ["http://localhost:5173", "http://localhost:3000"]


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return the cached singleton service settings."""
    return Settings()
```

---

## 2. Structured Cloud Logging + Trace Middleware (`src/<pkg>/logging_middleware.py`)

Cloud Run automatically ingests single-line JSON written to `stdout` and links logs to Cloud Trace spans when `logging.googleapis.com/trace` is present.

```python
"""Structured JSON logging and X-Cloud-Trace-Context correlation for Cloud Run."""

from contextvars import ContextVar
import json
import sys
import time
from typing import Callable

from fastapi import Request, Response
from starlette.middleware.base import BaseHTTPMiddleware

current_trace_id: ContextVar[str] = ContextVar("current_trace_id", default="")


def log_structured(
    severity: str,
    message: str,
    *,
    project_id: str,
    **fields: object,
) -> None:
    """Write a single-line Cloud Logging JSON entry to stdout.

    Args:
        severity: Cloud Logging severity (`INFO`, `WARNING`, `ERROR`, etc.).
        message: Human-readable event summary.
        project_id: Active GCP project ID used to format the trace resource path.
        **fields: Additional structured metadata keys.
    """
    payload: dict[str, object] = {
        "severity": severity,
        "message": message,
        **fields,
    }
    trace_id = current_trace_id.get()
    if trace_id and project_id:
        payload["logging.googleapis.com/trace"] = f"projects/{project_id}/traces/{trace_id}"
    sys.stdout.write(json.dumps(payload, default=str) + "\n")
    sys.stdout.flush()


class CloudTraceLoggingMiddleware(BaseHTTPMiddleware):
    """Extracts X-Cloud-Trace-Context and emits structured request completion logs."""

    def __init__(self, app: object, *, project_id: str) -> None:
        """Initialize the middleware with the active GCP project ID."""
        super().__init__(app)  # type: ignore[arg-type]
        self._project_id = project_id

    async def dispatch(
        self,
        request: Request,
        call_next: Callable[[Request], object],
    ) -> Response:
        """Correlate request trace context and log latency and HTTP status."""
        raw_header = request.headers.get("x-cloud-trace-context", "")
        trace_id = raw_header.split("/", maxsplit=1)[0] if raw_header else ""
        token = current_trace_id.set(trace_id)
        started = time.perf_counter()
        try:
            response: Response = await call_next(request)  # type: ignore[misc]
            elapsed_ms = round((time.perf_counter() - started) * 1000, 2)
            log_structured(
                "INFO",
                f"{request.method} {request.url.path} -> {response.status_code}",
                project_id=self._project_id,
                http_method=request.method,
                path=request.url.path,
                status_code=response.status_code,
                latency_ms=elapsed_ms,
            )
            return response
        finally:
            current_trace_id.reset(token)
```

---

## 3. Firebase Auth Bearer JWT & App Check Dependencies (`src/<pkg>/auth.py`)

Note that `firebase_admin.auth.verify_id_token` automatically respects `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099` during local stack runs!

```python
"""Firebase Auth Bearer ID token and App Check verification dependencies."""

import os
from typing import Annotated

import firebase_admin
from firebase_admin import app_check, auth
from fastapi import Depends, Header, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel

from .config import Settings, get_settings

_bearer_scheme = HTTPBearer(auto_error=False)


class AuthenticatedUser(BaseModel):
    """Verified Firebase principal extracted from the caller's Bearer JWT."""

    uid: str
    email: str | None = None
    email_verified: bool = False


def ensure_firebase_initialized(project_id: str) -> None:
    """Initialize the default Firebase Admin app exactly once."""
    if firebase_admin._apps:
        return
    firebase_admin.initialize_app(options={"projectId": project_id})


def verify_app_check_header(
    settings: Annotated[Settings, Depends(get_settings)],
    x_firebase_appcheck: Annotated[str | None, Header()] = None,
) -> None:
    """Verify X-Firebase-AppCheck header when App Check enforcement is active.

    Skips remote App Check verification automatically when connected to the
    local Firebase Auth Emulator (`FIREBASE_AUTH_EMULATOR_HOST` is set).

    Raises:
        HTTPException: 401 if the App Check token is missing or invalid.
    """
    if not settings.enforce_app_check or os.getenv("FIREBASE_AUTH_EMULATOR_HOST"):
        return
    if not x_firebase_appcheck:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing X-Firebase-AppCheck header.",
        )
    ensure_firebase_initialized(settings.gcp_project_id)
    try:
        app_check.verify_token(x_firebase_appcheck)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid Firebase App Check token.",
        ) from exc


def require_authenticated_user(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    settings: Annotated[Settings, Depends(get_settings)],
    _app_check: Annotated[None, Depends(verify_app_check_header)],
) -> AuthenticatedUser:
    """Validate the caller's Firebase ID token and return the verified user.

    Raises:
        HTTPException: 401 if the Bearer token is missing, expired, or forged.
    """
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing Authorization Bearer token.",
        )
    ensure_firebase_initialized(settings.gcp_project_id)
    try:
        claims = auth.verify_id_token(credentials.credentials, check_revoked=False)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase ID token.",
        ) from exc

    return AuthenticatedUser(
        uid=str(claims["uid"]),
        email=claims.get("email"),
        email_verified=bool(claims.get("email_verified", False)),
    )
```

---

## 4. Application Entrypoint, `/healthz` & Lifespan Shutdown (`src/<pkg>/main.py`)

`uvicorn` traps `SIGTERM` from Cloud Run, stops accepting new connections, drains active requests, and runs the FastAPI `lifespan` `finally` block cleanly.

```python
"""FastAPI Cloud Run entrypoint with lifespan resource cleanup and /healthz."""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Annotated

from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

from .auth import AuthenticatedUser, require_authenticated_user, ensure_firebase_initialized
from .config import Settings, get_settings
from .logging_middleware import CloudTraceLoggingMiddleware, log_structured


class HealthResponse(BaseModel):
    """Readiness probe payload returned by GET /healthz."""

    status: str
    service: str


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    """Initialize shared clients at startup and drain cleanly on SIGTERM."""
    settings = get_settings()
    ensure_firebase_initialized(settings.gcp_project_id)
    log_structured("INFO", "Service starting up", project_id=settings.gcp_project_id)
    try:
        yield
    finally:
        log_structured("INFO", "SIGTERM received; draining resources", project_id=settings.gcp_project_id)


def create_app() -> FastAPI:
    """Construct and configure the FastAPI application instance."""
    settings = get_settings()
    app = FastAPI(
        title=settings.service_name,
        version="0.1.0",
        lifespan=lifespan,
    )
    app.add_middleware(CloudTraceLoggingMiddleware, project_id=settings.gcp_project_id)
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.allowed_origins,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["Authorization", "Content-Type", "X-Firebase-AppCheck"],
    )

    @app.get("/healthz", response_model=HealthResponse, tags=["system"])
    async def healthz(cfg: Annotated[Settings, Depends(get_settings)]) -> HealthResponse:
        """Return container liveness/readiness status for Cloud Run probes."""
        return HealthResponse(status="ok", service=cfg.service_name)

    @app.get("/v1/me", response_model=AuthenticatedUser, tags=["auth"])
    async def read_current_user(
        user: Annotated[AuthenticatedUser, Depends(require_authenticated_user)],
    ) -> AuthenticatedUser:
        """Return the caller's verified Firebase principal."""
        return user

    return app


app = create_app()
```

---

## 5. OpenAPI 3.1 Contract Export (`scripts/export_openapi.py`)

Run this script whenever route schemas change so `docs/specs/<feature>/openapi.yaml` stays locked in sync for React/Flutter clients:

```python
"""Export the authoritative FastAPI OpenAPI 3.1 contract to docs/specs/."""

from pathlib import Path
import sys

import yaml

from api_service.main import create_app


def main() -> None:
    """Write the generated OpenAPI schema to the target YAML path."""
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("../../docs/specs/core/openapi.yaml")
    target.parent.mkdir(parents=True, exist_ok=True)
    schema = create_app().openapi()
    target.write_text(yaml.safe_dump(schema, sort_keys=False), encoding="utf-8")


if __name__ == "__main__":
    main()
```

---

## 6. Multi-Stage Non-Root `Dockerfile`

```dockerfile
FROM ghcr.io/astral-sh/uv:python3.12-bookworm-slim AS builder
WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy

COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project

COPY src ./src
COPY README.md ./
RUN uv sync --frozen --no-dev

FROM python:3.12-slim-bookworm AS runtime
RUN useradd --create-home --uid 10001 appuser
WORKDIR /app

COPY --from=builder /app/.venv /app/.venv
ENV PATH="/app/.venv/bin:$PATH" \
    PYTHONUNBUFFERED=1 \
    PORT=8080

USER appuser
EXPOSE 8080

# Exec form ensures uvicorn receives SIGTERM directly from Cloud Run PID 1.
CMD ["sh", "-c", "exec uvicorn api_service.main:app --host 0.0.0.0 --port ${PORT:-8080} --timeout-graceful-shutdown 9"]
```
