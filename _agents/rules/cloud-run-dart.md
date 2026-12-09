---
trigger: glob
globs: "services/**/*.dart,packages/**/*.dart"
---

# Cloud Run — Dart (`shelf` / `dart_frog`) & Shared Models Conventions

## 1. Shared Pure-Dart Contract Package & Pub Workspace
- When pairing a Dart Cloud Run service (`services/<name>/`) with a Flutter client (`apps/<name>/`), place shared DTOs, pattern-matching `fromJson`/`toJson` serializers, sealed result types, and input validators in `packages/shared_models/` (zero `build_runner` codegen).
- Link `apps/<name>/`, `packages/shared_models/`, and `services/<name>/` via a root `pubspec.yaml` **Dart Pub Workspace** (`workspace: [...]`) with `resolution: workspace` in each package so the monorepo shares a single `pubspec.lock`.
- Keep `packages/shared_models/` **100% pure Dart** (zero `dart:ui` or `package:flutter` imports) so both client and native AOT server compile cleanly.

## 2. Stateless Cloud Run Execution
- Read `Platform.environment['PORT'] ?? '8080'` and bind to `InternetAddress.anyIPv4`, handling `ProcessSignal.sigterm` for graceful Cloud Run instance shutdown.
- Compile to a self-contained native AOT binary (`dart compile exe`) inside a minimal multi-stage `Dockerfile` for sub-second cold starts and tiny container images.
- Emit single-line JSON structured logs (`severity`, `message`, `logging.googleapis.com/trace`) to `stdout`.

## 3. Security, Testing & Documentation
- Enforce Firebase Auth Bearer JWT verification and App Check header validation via `shelf` / `dart_frog` middleware on protected routes.
- Inject secrets via **Google Cloud Secret Manager** environment bindings—never hardcode credentials or bundle service-account JSON keys in container images.
- Test handlers and middleware with in-memory `Fake*` doubles and **`package:checks`** (`check(response.statusCode).equals(200)`), and document all public APIs with Effective Dart `///` doc comments.
