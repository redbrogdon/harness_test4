# Cloud Run Starter Template — Dart (`shelf` / `dart_frog`) + `packages/shared_models`

When building a Dart backend paired with a Flutter client, share 100% pure-Dart DTOs and validators via `packages/shared_models/` and compile the Cloud Run server to a native AOT executable (`dart compile exe`).

---

## 1. Root Dart Pub Workspace & Pure-Dart Contract Package (`packages/shared_models/`)

> **Rule:** Never import `package:flutter/*` or `dart:ui` inside `packages/shared_models/` so both client and server compile cleanly. Never introduce `build_runner`, `freezed`, or `json_serializable`—use Dart 3.13+ primary constructors and pattern-matching `fromJson`.

### Root `pubspec.yaml` (Dart Pub Workspace)
```yaml
name: workspace_root
publish_to: none

environment:
  sdk: ^3.13.0

workspace:
  - packages/shared_models
  - services/api
  # Add apps/<flutter-app> here when a Flutter client is present
```

### `packages/shared_models/pubspec.yaml`
```yaml
name: shared_models
description: Pure-Dart DTOs, sealed types, and validators shared across Flutter and Cloud Run.
version: 0.1.0
publish_to: none
resolution: workspace

environment:
  sdk: ^3.13.0

dev_dependencies:
  checks: ^0.3.0
  lints: ^6.1.0
  test: ^1.25.0
```

### `packages/shared_models/lib/shared_models.dart`
```dart
/// Shared pure-Dart data contracts between Flutter clients and Dart Cloud Run.
library;

/// Readiness probe payload returned by `GET /healthz` with [status] and [service].
final class const HealthStatusDto({
  /// Service readiness label (for example, `'ok'`).
  required final String status,

  /// Logical Cloud Run service identifier.
  required final String service,
}) {
  /// Creates a [HealthStatusDto].
  this;

  /// Parses a [HealthStatusDto] using Dart 3 pattern matching.
  factory HealthStatusDto.fromJson(Map<String, Object?> json) {
    if (json case {
      'status': final String status,
      'service': final String service,
    }) {
      return HealthStatusDto(status: status, service: service);
    }
    throw const FormatException('Invalid HealthStatusDto payload.');
  }

  /// Serializes this DTO to a JSON-compatible map.
  Map<String, Object?> toJson() => <String, Object?>{
    'status': status,
    'service': service,
  };
}
```

---

## 2. Dart Cloud Run Service (`services/<service_name>/`)

*(You may use either lightweight `shelf` + `shelf_router` shown below, or `dart_frog` which compiles down to `shelf` middleware and routes.)*

### `services/<service_name>/pubspec.yaml`
```yaml
name: api_service
description: Stateless Dart Cloud Run backend service.
version: 0.1.0
publish_to: none
resolution: workspace

environment:
  sdk: ^3.13.0

dependencies:
  dart_jsonwebtoken: ^2.14.0
  http: ^1.2.2
  shared_models: any
  shelf: ^1.4.2
  shelf_router: ^1.1.4

dev_dependencies:
  checks: ^0.3.0
  lints: ^6.1.0
  test: ^1.25.0
```

### Structured Cloud Logging + Trace Middleware (`lib/middleware/cloud_logging.dart`)
```dart
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';

/// Emits single-line Cloud Logging JSON to stdout with trace correlation.
Middleware cloudLoggingMiddleware({required String projectId}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final Stopwatch stopwatch = Stopwatch()..start();
      final String traceHeader = request.headers['x-cloud-trace-context'] ?? '';
      final String traceId = traceHeader.split('/').first;

      final Response response = await innerHandler(request);
      stopwatch.stop();

      final Map<String, Object?> entry = <String, Object?>{
        'severity': response.statusCode >= 500 ? 'ERROR' : 'INFO',
        'message': '${request.method} /${request.url.path} -> ${response.statusCode}',
        'httpMethod': request.method,
        'path': '/${request.url.path}',
        'statusCode': response.statusCode,
        'latencyMs': stopwatch.elapsedMilliseconds,
        if (traceId.isNotEmpty)
          'logging.googleapis.com/trace': 'projects/$projectId/traces/$traceId',
      };
      stdout.writeln(jsonEncode(entry));
      return response;
    };
  };
}
```

### Firebase Auth Bearer JWT & App Check Middleware (`lib/middleware/firebase_auth.dart`)
```dart
import 'dart:convert';
import 'package:shelf/shelf.dart';

/// Context key storing the verified Firebase UID on authenticated [Request]s.
const String firebaseUidContextKey = 'firebase.uid';

/// Signature for asynchronous Firebase ID token verification (JWKS in prod or Auth Emulator locally).
typedef VerifyIdTokenFn = Future<String> Function(String rawToken);

/// Signature for asynchronous Firebase App Check header verification.
typedef VerifyAppCheckFn = Future<void> Function(String appCheckToken);

/// Protects downstream routes with Firebase Auth Bearer JWT and App Check verification.
Middleware firebaseAuthMiddleware({
  required VerifyIdTokenFn verifyIdToken,
  required VerifyAppCheckFn? verifyAppCheck,
  required bool isEmulatorMode,
}) {
  return (Handler innerHandler) {
    return (Request request) async {
      if (!isEmulatorMode && verifyAppCheck != null) {
        final String? appCheckHeader = request.headers['x-firebase-appcheck'];
        if (appCheckHeader == null || appCheckHeader.isEmpty) {
          return _unauthorized('Missing X-Firebase-AppCheck header.');
        }
        try {
          await verifyAppCheck(appCheckHeader);
        } on Object {
          return _unauthorized('Invalid Firebase App Check token.');
        }
      }

      final String? authHeader = request.headers['authorization'];
      if (authHeader == null || !authHeader.startsWith('Bearer ')) {
        return _unauthorized('Missing Authorization Bearer token.');
      }

      final String token = authHeader.substring('Bearer '.length).trim();
      try {
        final String uid = await verifyIdToken(token);
        final Request authedRequest = request.change(
          context: <String, Object?>{firebaseUidContextKey: uid},
        );
        return innerHandler(authedRequest);
      } on Object {
        return _unauthorized('Invalid or expired Firebase ID token.');
      }
    };
  };
}

Response _unauthorized(String message) => Response(
      401,
      body: jsonEncode(<String, String>{'error': message}),
      headers: const <String, String>{'content-type': 'application/json'},
    );
```
*(In production, verify `RS256` signatures against Google's Secure Token JWKS endpoint `https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com` checking `iss == "https://securetoken.google.com/$projectId"` and `aud == projectId`; when `FIREBASE_AUTH_EMULATOR_HOST` is set locally, validate against `http://$emulatorHost/identitytoolkit.googleapis.com/v1/accounts:lookup?key=demo-api-key`.)*

### Server Entrypoint with `/healthz` & Graceful `SIGTERM` Shutdown (`bin/server.dart`)
```dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:api_service/middleware/cloud_logging.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

Future<void> main() async {
  final int port = int.parse(Platform.environment['PORT'] ?? '8080');
  final String projectId = Platform.environment['GCLOUD_PROJECT'] ?? 'demo-app';

  final Router publicRouter = Router()
    ..get('/healthz', (Request _) {
      const HealthStatusDto payload = HealthStatusDto(
        status: 'ok',
        service: 'api-service',
      );
      return Response.ok(
        jsonEncode(payload.toJson()),
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });

  final Handler handler = const Pipeline()
      .addMiddleware(cloudLoggingMiddleware(projectId: projectId))
      .addHandler(publicRouter.call);

  final HttpServer server = await shelf_io.serve(
    handler,
    InternetAddress.anyIPv4,
    port,
  );

  // Gracefully drain in-flight requests when Cloud Run sends SIGTERM.
  late final StreamSubscription<ProcessSignal> sigtermSub;
  sigtermSub = ProcessSignal.sigterm.watch().listen((_) async {
    await sigtermSub.cancel();
    await server.close(force: false);
    exit(0);
  });
}
```

---

### Server Handler Test with `package:checks` (`test/server_test.dart`)
```dart
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:test/scaffolding.dart';

void main() {
  test('HealthStatusDto round-trips JSON cleanly', () {
    const HealthStatusDto dto = HealthStatusDto(
      status: 'ok',
      service: 'api-service',
    );
    final Response response = Response.ok(jsonEncode(dto.toJson()));

    check(response.statusCode).equals(200);
    return response.readAsString().then((String body) {
      final HealthStatusDto parsed = HealthStatusDto.fromJson(
        jsonDecode(body) as Map<String, Object?>,
      );
      check(parsed.status).equals('ok');
      check(parsed.service).equals('api-service');
    });
  });
}
```

---

## 3. Native AOT Multi-Stage `Dockerfile` (`dart compile exe`)

When `packages/shared_models` and `services/api` use `resolution: workspace`, build with the **repository root** as the Docker context and stage a backend-only root `pubspec.yaml` so `dart:stable` resolves the workspace without needing `apps/<flutter-app>` or the Flutter SDK inside the server container:

```dockerfile
FROM dart:stable AS build
WORKDIR /workspace

# Stage a server-only Pub Workspace manifest so Flutter client packages are excluded.
RUN printf "name: server_build\npublish_to: none\nenvironment:\n  sdk: ^3.13.0\nworkspace:\n  - packages/shared_models\n  - services/api\n" > pubspec.yaml
COPY packages/shared_models/pubspec.* packages/shared_models/
COPY services/api/pubspec.* services/api/
RUN dart pub get

COPY packages/shared_models packages/shared_models
COPY services/api services/api
RUN dart compile exe services/api/bin/server.dart -o /workspace/server

# Minimal runtime image (includes glibc + CA certificates for HTTPS/Firestore calls).
FROM gcr.io/distroless/cc-debian12:nonroot
COPY --from=build /workspace/server /app/server

ENV PORT=8080
EXPOSE 8080
ENTRYPOINT ["/app/server"]
```

