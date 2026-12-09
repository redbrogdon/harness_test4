# Cloud Run Starter Template — Go (`net/http` + `chi`)

Use these idiomatic Go patterns when scaffolding `services/<service_name>/` for tiny container footprints and sub-50ms Cloud Run cold starts.

---

## 1. Structured Cloud Logging + Trace Helper (`internal/observability/logging.go`)

```go
// Package observability provides Cloud Run structured JSON logging and trace correlation.
package observability

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"strings"
	"time"
)

type traceContextKey struct{}

// NewCloudLogger returns a JSON slog.Logger mapping slog keys to Cloud Logging conventions.
func NewCloudLogger() *slog.Logger {
	handler := slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{
		ReplaceAttr: func(_ []string, a slog.Attr) slog.Attr {
			if a.Key == slog.LevelKey {
				a.Key = "severity"
			}
			if a.Key == slog.MessageKey {
				a.Key = "message"
			}
			return a
		},
	})
	return slog.New(handler)
}

// TraceMiddleware extracts X-Cloud-Trace-Context and logs HTTP request completion.
func TraceMiddleware(logger *slog.Logger, projectID string) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			start := time.Now()
			rawTrace := r.Header.Get("X-Cloud-Trace-Context")
			traceID, _, _ := strings.Cut(rawTrace, "/")

			ctx := r.Context()
			var attrs []any
			if traceID != "" && projectID != "" {
				tracePath := fmt.Sprintf("projects/%s/traces/%s", projectID, traceID)
				ctx = context.WithValue(ctx, traceContextKey{}, tracePath)
				attrs = append(attrs, slog.String("logging.googleapis.com/trace", tracePath))
			}

			rec := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
			next.ServeHTTP(rec, r.WithContext(ctx))

			attrs = append(attrs,
				slog.String("httpMethod", r.Method),
				slog.String("path", r.URL.Path),
				slog.Int("statusCode", rec.status),
				slog.Int64("latencyMs", time.Since(start).Milliseconds()),
			)
			logger.InfoContext(ctx, fmt.Sprintf("%s %s -> %d", r.Method, r.URL.Path, rec.status), attrs...)
		})
	}
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (r *statusRecorder) WriteHeader(code int) {
	r.status = code
	r.ResponseWriter.WriteHeader(code)
}
```

---

## 2. Firebase Auth Bearer JWT & App Check Middleware (`internal/auth/middleware.go`)

`firebase.google.com/go/v4/auth` automatically detects `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099` in local stack mode!

```go
// Package auth provides Firebase Auth ID token and App Check verification middleware.
package auth

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"strings"

	firebase "firebase.google.com/go/v4"
	"firebase.google.com/go/v4/appcheck"
	fbauth "firebase.google.com/go/v4/auth"
)

type uidContextKey struct{}

// UserUIDFromContext extracts the verified Firebase UID stored by Verifier.Middleware.
func UserUIDFromContext(ctx context.Context) (string, bool) {
	uid, ok := ctx.Value(uidContextKey{}).(string)
	return uid, ok && uid != ""
}

// Verifier validates Firebase Auth Bearer tokens and App Check headers.
type Verifier struct {
	authClient     *fbauth.Client
	appCheckClient *appcheck.Client
	enforceCheck   bool
}

// NewVerifier initializes a Firebase Admin Verifier for the given GCP projectID.
func NewVerifier(ctx context.Context, projectID string, enforceAppCheck bool) (*Verifier, error) {
	app, err := firebase.NewApp(ctx, &firebase.Config{ProjectID: projectID})
	if err != nil {
		return nil, err
	}
	authClient, err := app.Auth(ctx)
	if err != nil {
		return nil, err
	}
	appCheckClient, err := app.AppCheck(ctx)
	if err != nil {
		return nil, err
	}
	return &Verifier{
		authClient:     authClient,
		appCheckClient: appCheckClient,
		enforceCheck:   enforceAppCheck && os.Getenv("FIREBASE_AUTH_EMULATOR_HOST") == "",
	}, nil
}

// Middleware rejects unauthenticated requests and injects the verified Firebase UID.
func (v *Verifier) Middleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if v.enforceCheck {
			checkToken := r.Header.Get("X-Firebase-AppCheck")
			if checkToken == "" {
				writeJSONError(w, http.StatusUnauthorized, "missing X-Firebase-AppCheck header")
				return
			}
			if _, err := v.appCheckClient.VerifyToken(checkToken); err != nil {
				writeJSONError(w, http.StatusUnauthorized, "invalid Firebase App Check token")
				return
			}
		}

		rawAuth := r.Header.Get("Authorization")
		tokenStr, ok := strings.CutPrefix(rawAuth, "Bearer ")
		if !ok || strings.TrimSpace(tokenStr) == "" {
			writeJSONError(w, http.StatusUnauthorized, "missing Authorization Bearer token")
			return
		}

		token, err := v.authClient.VerifyIDToken(r.Context(), strings.TrimSpace(tokenStr))
		if err != nil {
			writeJSONError(w, http.StatusUnauthorized, "invalid or expired Firebase ID token")
			return
		}

		ctx := context.WithValue(r.Context(), uidContextKey{}, token.UID)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func writeJSONError(w http.ResponseWriter, code int, msg string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(map[string]string{"error": msg})
}
```

---

## 3. Server Entrypoint, `/healthz` & Graceful `SIGTERM` Drain (`cmd/server/main.go`)

```go
// Command server runs the stateless Go Cloud Run HTTP service.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"

	"example.com/api-service/internal/auth"
	"example.com/api-service/internal/observability"
)

func main() {
	logger := observability.NewCloudLogger()
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	projectID := envOrDefault("GCLOUD_PROJECT", "demo-app")
	port := envOrDefault("PORT", "8080")

	verifier, err := auth.NewVerifier(ctx, projectID, true)
	if err != nil {
		logger.Error("initialize firebase verifier", "err", err)
		os.Exit(1)
	}

	r := chi.NewRouter()
	r.Use(middleware.Recoverer)
	r.Use(observability.TraceMiddleware(logger, projectID))

	r.Get("/healthz", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]string{
			"status":  "ok",
			"service": "api-service",
		})
	})

	r.Group(func(protected chi.Router) {
		protected.Use(verifier.Middleware)
		protected.Get("/v1/me", func(w http.ResponseWriter, r *http.Request) {
			uid, _ := auth.UserUIDFromContext(r.Context())
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(map[string]string{"uid": uid})
		})
	})

	srv := &http.Server{
		Addr:              ":" + port,
		Handler:           r,
		ReadHeaderTimeout: 5 * time.Second,
	}

	errCh := make(chan error, 1)
	go func() {
		logger.Info(fmt.Sprintf("listening on :%s", port))
		if serveErr := srv.ListenAndServe(); !errors.Is(serveErr, http.ErrServerClosed) {
			errCh <- serveErr
		}
		close(errCh)
	}()

	select {
	case serveErr := <-errCh:
		logger.Error("http server failed", "err", serveErr)
		os.Exit(1)
	case <-ctx.Done():
		logger.Info("SIGTERM received; draining active HTTP requests")
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 9*time.Second)
		defer cancel()
		if shutdownErr := srv.Shutdown(shutdownCtx); shutdownErr != nil {
			logger.Error("graceful shutdown failed", "err", shutdownErr)
		}
	}
}

func envOrDefault(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}
```

---

## 4. Distroless Static Multi-Stage `Dockerfile` (`CGO_ENABLED=0`)

```dockerfile
FROM golang:1.23-bookworm AS builder
WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go build -trimpath -ldflags="-s -w" -o /out/server ./cmd/server

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=builder /out/server /server

ENV PORT=8080
EXPOSE 8080
USER nonroot:nonroot
ENTRYPOINT ["/server"]
```
