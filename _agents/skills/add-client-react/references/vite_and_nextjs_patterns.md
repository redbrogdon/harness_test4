# Vite SPA & Next.js App Router Patterns (`add-client-react`)

Canonical patterns for strict TypeScript API boundaries, Firebase Auth + App Check header injection, custom feature hooks, and hosting integration.

---

## 1. Centralized Authenticated API Client (`src/shared/api/apiClient.ts`)

Never scatter raw `fetch()` calls or manual `Authorization` header logic across UI components. Route all backend requests through a single typed wrapper:

```ts
/** Discriminated union representing a typed API response without uncaught exceptions. */
export type ApiResult<T> =
  | { readonly ok: true; readonly data: T }
  | { readonly ok: false; readonly status: number; readonly message: string };

/** Supplies optional Firebase Auth ID tokens and App Check tokens per request. */
export interface SecurityTokenProvider {
  readonly getIdToken: () => Promise<string | null>;
  readonly getAppCheckToken?: () => Promise<string | null>;
}

/** Configuration options for creating a shared {@link ApiClient}. */
export interface ApiClientOptions {
  readonly baseUrl: string;
  readonly tokenProvider?: SecurityTokenProvider;
}

/** Options for an individual HTTP request through {@link ApiClient}. */
export interface RequestOptions {
  readonly method?: 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE';
  readonly body?: unknown;
  readonly signal?: AbortSignal;
}

/** Typed HTTP client surface shared by feature services and hooks. */
export interface ApiClient {
  readonly request: <T>(
    path: string,
    options?: RequestOptions,
  ) => Promise<ApiResult<T>>;
}

/**
 * Creates a typed HTTP client that automatically attaches Firebase Auth Bearer
 * tokens and Firebase App Check headers when available.
 */
export function createApiClient(config: ApiClientOptions): ApiClient {
  const normalizedBase = config.baseUrl.replace(/\/+$/, '');

  return {
    async request<T>(
      path: string,
      options: RequestOptions = {},
    ): Promise<ApiResult<T>> {
      const headers = new Headers({
        Accept: 'application/json',
      });

      if (options.body !== undefined) {
        headers.set('Content-Type', 'application/json');
      }

      if (config.tokenProvider) {
        const [idToken, appCheckToken] = await Promise.all([
          config.tokenProvider.getIdToken(),
          config.tokenProvider.getAppCheckToken
            ? config.tokenProvider.getAppCheckToken()
            : Promise.resolve(null),
        ]);

        if (idToken) {
          headers.set('Authorization', `Bearer ${idToken}`);
        }
        if (appCheckToken) {
          headers.set('X-Firebase-AppCheck', appCheckToken);
        }
      }

      try {
        const response = await fetch(`${normalizedBase}${path}`, {
          method: options.method ?? 'GET',
          headers,
          body:
            options.body !== undefined
              ? JSON.stringify(options.body)
              : undefined,
          signal: options.signal,
        });

        if (!response.ok) {
          const errorText = await response.text();
          return {
            ok: false,
            status: response.status,
            message: errorText || response.statusText,
          };
        }

        const payload = (await response.json()) as T;
        return { ok: true, data: payload };
      } catch (err: unknown) {
        const message =
          err instanceof Error ? err.message : 'Unexpected network error';
        return { ok: false, status: 0, message };
      }
    },
  };
}
```

---

## 2. Feature Hook & Guard-Clause Component Pattern (`src/features/<feature>/`)

Keep component render bodies small and declarative by extracting stateful orchestration into a typed feature hook:

```tsx
import { useCallback, useEffect, useState, type JSX } from 'react';
import type { ApiClient } from '../../../shared/api/apiClient';

/** Immutable domain item rendered in the feature list. */
export interface NoteItem {
  readonly id: string;
  readonly title: string;
}

/** State snapshot exposed by {@link useNotes}. */
export interface UseNotesState {
  readonly items: readonly NoteItem[];
  readonly isLoading: boolean;
  readonly errorMessage: string | null;
  readonly reload: () => Promise<void>;
}

/**
 * Loads notes from the backend API and exposes loading, error, and reload state.
 */
export function useNotes(apiClient: ApiClient): UseNotesState {
  const [items, setItems] = useState<readonly NoteItem[]>([]);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const reload = useCallback(async (): Promise<void> => {
    setIsLoading(true);
    setErrorMessage(null);

    const result = await apiClient.request<readonly NoteItem[]>('/v1/notes');
    if (!result.ok) {
      setErrorMessage(result.message);
      setIsLoading(false);
      return;
    }

    setItems(result.data);
    setIsLoading(false);
  }, [apiClient]);

  useEffect(() => {
    void reload();
  }, [reload]);

  return { items, isLoading, errorMessage, reload };
}

/** Props for {@link NotesListSection}. */
export interface NotesListSectionProps {
  readonly state: UseNotesState;
}

/**
 * Renders the notes list with accessible loading, error, and empty guard states.
 */
export function NotesListSection({
  state,
}: NotesListSectionProps): JSX.Element {
  if (state.isLoading) {
    return <p role="status">Loading notes…</p>;
  }

  if (state.errorMessage !== null) {
    return (
      <div role="alert">
        <p>Could not load notes: {state.errorMessage}</p>
        <button type="button" onClick={() => void state.reload()}>
          Retry
        </button>
      </div>
    );
  }

  if (state.items.length === 0) {
    return <p>No notes created yet.</p>;
  }

  return (
    <ul>
      {state.items.map((item) => (
        <li key={item.id}>{item.title}</li>
      ))}
    </ul>
  );
}
```

---

## 3. Mode A vs. Mode B Environment & Hosting Wiring

### Mode A: Vite + React SPA -> Firebase Hosting
- **Environment variables (`apps/<app_name>/.env.example`):**
  ```dotenv
  VITE_APP_ENV=dev
  VITE_USE_EMULATORS=true
  VITE_API_BASE_URL=http://localhost:8000
  ```
- **Firebase Hosting (`firebase/firebase.json`):**
  Point `"public"` to `"../apps/<app_name>/dist"` (or `"apps/<app_name>/dist"` from repo root) with an SPA rewrite so client-side routes resolve to `/index.html`:
  ```json
  {
    "hosting": {
      "public": "apps/web/dist",
      "ignore": ["firebase.json", "**/.*", "**/node_modules/**"],
      "rewrites": [
        { "source": "**", "destination": "/index.html" }
      ]
    }
  }
  ```

### Mode B: Next.js App Router -> Firebase App Hosting or Cloud Run
- **Server vs. Client Component Boundary:**
  - Keep `src/app/**/page.tsx` and `layout.tsx` as **Server Components** by default for metadata, SEO, and server-side fetches.
  - Add `'use client';` only at interactive leaf components in `src/features/<feature>/components/` that use browser hooks (`useState`, `useEffect`, Firebase client Auth listeners).
- **Environment variables (`apps/<app_name>/.env.example`):**
  ```dotenv
  NEXT_PUBLIC_APP_ENV=dev
  NEXT_PUBLIC_USE_EMULATORS=true
  NEXT_PUBLIC_API_BASE_URL=http://localhost:8000
  ```
- **Deployment Target Options:**
  - **Firebase App Hosting:** Configure `apps/<app_name>/apphosting.yaml` (`runConfig` CPU/memory/concurrency + Secret Manager references for server-only secrets).
  - **Cloud Run Container:** Set `output: 'standalone'` in `next.config.ts` for minimal Node container images.
