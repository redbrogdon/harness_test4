# Firebase App Check & Firebase AI Logic Guide

This reference covers configuring **Firebase App Check** (abuse and quota protection across local dev, CI, and production) and **Firebase AI Logic** (client-side multimodal and structured Gemini calls in Flutter and React).

---

## Part 1: Firebase App Check

> **Mandatory Requirement:** Enable Firebase App Check before exposing Firestore, Cloud Storage, Firebase AI Logic, or public-facing Cloud Run APIs in production. Without App Check, bots with your public Firebase config can exhaust Gemini/Firestore quotas.

### 1.1 Attestation Providers by Environment

| Platform | Local Dev / Simulators / CI | Production Attestation Provider |
| :--- | :--- | :--- |
| **Web (React / Flutter Web)** | Debug token (`FIREBASE_APPCHECK_DEBUG_TOKEN`) | **reCAPTCHA Enterprise** |
| **Android** | `AndroidProvider.debug` / `DebugAppCheckProviderFactory` | **Play Integrity** |
| **iOS / macOS** | `AppleProvider.debug` / `AppCheckDebugProviderFactory` | **App Attest** (fallback: DeviceCheck) |

### 1.2 Flutter App Check Setup (`firebase_app_check`)

```dart
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// Activates Firebase App Check using debug providers in debug/profile builds
/// and hardware/reCAPTCHA Enterprise attestation in release builds.
Future<void> initializeAppCheck({required String webRecaptchaSiteKey}) async {
  await FirebaseAppCheck.instance.activate(
    providerAndroid: kDebugMode
        ? const AndroidDebugProvider()
        : const AndroidPlayIntegrityProvider(),
    providerApple: kDebugMode
        ? const AppleDebugProvider()
        : const AppleAppAttestWithDeviceCheckFallbackProvider(),
    providerWeb: ReCaptchaEnterpriseProvider(webRecaptchaSiteKey),
  );
}
```

### 1.3 React / Web App Check Setup (`firebase/app-check`)

```ts
import {
  initializeAppCheck,
  ReCaptchaEnterpriseProvider,
  type AppCheck,
} from 'firebase/app-check';
import { firebaseApp } from './firebase';

/** Initializes App Check with debug token support in development/CI. */
export function initClientAppCheck(): AppCheck | null {
  if (typeof window === 'undefined') return null;

  if (import.meta.env.DEV) {
    // Pass a pre-registered CI debug UUID if configured, otherwise auto-generate one in console.
    (self as unknown as { FIREBASE_APPCHECK_DEBUG_TOKEN: boolean | string })
      .FIREBASE_APPCHECK_DEBUG_TOKEN =
      import.meta.env.VITE_APPCHECK_DEBUG_TOKEN || true;
  }

  const siteKey = import.meta.env.VITE_RECAPTCHA_ENTERPRISE_SITE_KEY;
  if (!siteKey) return null;

  return initializeAppCheck(firebaseApp, {
    provider: new ReCaptchaEnterpriseProvider(siteKey),
    isTokenAutoRefreshEnabled: true,
  });
}
```

### 1.4 Registering Local & CI Debug Tokens
1. **Local Dev:** Launch the app locally, copy the `AppCheck debug token: "<uuid>"` printed to browser console / Logcat / Xcode logs, and register it in **Firebase Console -> App Check -> Apps -> Manage debug tokens**.
2. **CI/CD Pipelines:** Mint a dedicated debug token in Firebase Console, store it as an encrypted GitHub Actions secret (`APP_CHECK_DEBUG_TOKEN`), and inject it into E2E test runs—never commit debug tokens to source control.
3. **Custom Cloud Run Endpoints:** Attach the App Check token to outbound API calls via `X-Firebase-AppCheck: <token>` (`await FirebaseAppCheck.instance.getToken()` in Flutter or `await getToken(appCheck)` in Web) so Cloud Run middleware can reject unverified traffic.

---

## Part 2: Firebase AI Logic (Client-Side Gemini)

Firebase AI Logic (formerly branded "Vertex AI in Firebase") lets mobile and web clients call Gemini directly without custom backend proxy code.

### 2.1 Architectural Guardrails
- **Default Provider:** Use the **Gemini Developer API** (`FirebaseAI.googleAI` in Flutter / `new GoogleAIBackend()` in Web) by default—it includes a generous free prototyping tier and usually does not require Blaze billing to start. Switch to the Vertex AI / Agent Platform backend only when enterprise data residency or VPC controls require it.
- **Mandatory CLI Provisioning:** Running `flutterfire configure` does **NOT** provision Firebase AI Logic on the cloud project! When connecting to a live Firebase project, always run:
  ```bash
  npx -y firebase-tools@latest init ailogic
  ```
- **Model Naming Hygiene:** Never hardcode deprecated/retired `gemini-2.0-*` models. Consult `https://firebase.google.com/docs/ai-logic/models.md.txt` for current active model IDs (e.g., `gemini-2.5-flash` / `gemini-2.5-pro` or newer) and consider storing the model string in **Firebase Remote Config** so models can be upgraded without shipping an app binary update.
- **When to Escalate to Backend:** Move AI calls to Cloud Run (`services/*`) or ADK (`agents/*`) whenever workflows need private third-party API keys, multi-agent tool orchestration, privileged Firestore writes, or evaluation gates.

### 2.2 Flutter Patterns (`package:firebase_ai`)

> Always use `firebase_ai` (never the deprecated `firebase_vertexai` package).

```dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Client service wrapping Firebase AI Logic for structured & multimodal prompts.
class AiReceiptParserService {
  AiReceiptParserService({required String modelName})
      : _model = FirebaseAI.googleAI(auth: FirebaseAuth.instance)
            .generativeModel(
          model: modelName,
          generationConfig: GenerationConfig(
            responseMimeType: 'application/json',
            responseSchema: Schema.object(
              properties: {
                'merchant': Schema.string(description: 'Store or vendor name.'),
                'totalCents': Schema.integer(description: 'Total in cents.'),
                'items': Schema.array(items: Schema.string()),
              },
            ),
          ),
        );

  final GenerativeModel _model;

  /// Extracts structured JSON receipt fields from an image byte buffer.
  Future<Map<String, Object?>> parseReceiptImage({
    required Uint8List imageBytes,
    required String mimeType,
  }) async {
    final GenerateContentResponse response = await _model.generateContent([
      Content.multi([
        TextPart('Extract the merchant, total in cents, and line items.'),
        InlineDataPart(mimeType, imageBytes),
      ]),
    ]);

    final String rawJson = response.text ?? '{}';
    return jsonDecode(rawJson) as Map<String, Object?>;
  }
}
```

### 2.3 React / Web Patterns (`firebase/ai`)

```ts
import {
  getAI,
  getGenerativeModel,
  GoogleAIBackend,
  Schema,
  type GenerativeModel,
} from 'firebase/ai';
import { firebaseApp } from './firebase';

const ai = getAI(firebaseApp, { backend: new GoogleAIBackend() });

const summarySchema = Schema.object({
  properties: {
    headline: Schema.string({ description: 'Concise one-line summary.' }),
    actionItems: Schema.array({ items: Schema.string() }),
  },
});

/** Creates a structured-output Gemini model backed by Firebase AI Logic. */
export function createMeetingSummarizerModel(modelName: string): GenerativeModel {
  return getGenerativeModel(ai, {
    model: modelName,
    generationConfig: {
      responseMimeType: 'application/json',
      responseSchema: summarySchema,
      temperature: 0.2,
    },
  });
}

/** Streams plain-text tokens incrementally for responsive typing UIs. */
export async function* streamAssistantReply(
  modelName: string,
  prompt: string,
): AsyncGenerator<string, void, unknown> {
  const model = getGenerativeModel(ai, { model: modelName });
  const result = await model.generateContentStream(prompt);
  for await (const chunk of result.stream) {
    yield chunk.text();
  }
}
```

> **Large Media Tip (> 20 MB):** Inline Base64 payloads over 20 MB trigger HTTP `413` errors. Upload large videos, audio recordings, or PDFs to **Cloud Storage for Firebase** under a user-scoped path first and pass the Storage reference URI to Gemini.
