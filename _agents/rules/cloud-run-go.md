---
trigger: glob
globs: "services/**/*.go,services/**/go.mod"
---

# Cloud Run — Go (`net/http` / `chi`) Conventions

## 1. Idiomatic Go Service Layout
- Keep packages concrete, flat, and cohesive under `services/<name>/`: `cmd/server/main.go` (wiring & graceful shutdown) and `internal/` (`http/`, `auth/`, `domain/`, `store/`, `config/`).
- Propagate `context.Context` as the first parameter across all I/O, database, and external API calls. Always check and wrap returned errors with context (`fmt.Errorf("fetch profile %s: %w", uid, err)`).

## 2. Cloud Run Runtime & Observability
- Listen on `:` + `os.Getenv("PORT")` (default `8080`) and use `signal.NotifyContext` (`SIGINT`, `SIGTERM`) with `http.Server.Shutdown` for clean Cloud Run request draining.
- Use `log/slog` (`slog.NewJSONHandler(os.Stdout, ...)`) mapping level keys to Cloud Logging `severity` and correlating `X-Cloud-Trace-Context`.
- Build static multi-stage containers (`CGO_ENABLED=0`) running on `gcr.io/distroless/static-debian12:nonroot`.

## 3. Auth, Contracts & Documentation
- Verify Firebase Auth ID tokens (`Authorization: Bearer <token>`) and App Check headers in reusable HTTP middleware before reaching handlers.
- Keep `docs/specs/<feature>/openapi.yaml` synchronized with request/response struct JSON tags.
- Precede every exported type, function, constant, and package with a standard Go doc comment starting with the exported identifier's name, and verify with `gofmt` + `golangci-lint` / `go vet`.
