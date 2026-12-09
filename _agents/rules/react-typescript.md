---
trigger: glob
globs: "**/*.tsx,**/*.ts,**/*.jsx,**/package.json"
---

# React & TypeScript Conventions

## 1. Framework Modes
- **Vite + React + TypeScript SPA (Default):** Client-rendered SPA targeting **Firebase Hosting**. Organize under `src/features/<feature>/` (components, hooks, api) and `src/shared/` (ui primitives, auth, router).
- **Next.js App Router + TypeScript (SSR / SEO):** Targeting **Firebase App Hosting** or **Cloud Run**. Keep components Server Components by default; add `'use client'` only at interactive leaf boundaries.

## 2. Strict TypeScript & Readability
- Enforce `strict: true` and `noUncheckedIndexedAccess: true` in `tsconfig.json`. Never use `any`; prefer `unknown` with type narrowing or Zod/OpenAPI schema validation at network boundaries.
- Define explicit `interface` or `type` props for every component and explicit return types on exported hooks and service functions.
- Document exported components, hooks, and API clients with concise TSDoc (`/** ... */`) comments.
- Keep component bodies small: extract custom hooks (`use<Feature>...`) for stateful orchestration/effects and small named sub-components for distinct UI sections.

## 3. Accessibility, Auth, API & AI SDK Integration
- Use semantic HTML elements (`button`, `nav`, `main`, `dialog`), proper ARIA attributes, keyboard focus management, and responsive layouts (formatted with Prettier's default `printWidth: 80`).
- Attach Firebase Auth ID tokens (`Authorization: Bearer <idToken>`) and Firebase App Check tokens via a single shared API client wrapper rather than scattering `fetch` headers across components.
- For client-side Gemini features, use `firebase/ai` (Firebase AI Logic) or `@google/genai` with current `gemini-2.5-*` (or newer) models—never deprecated `@google/generative-ai`, `firebase/vertexai`, or retired `gemini-1.x` model IDs.
