---
name: add-client-react
description: >-
  Scaffolds a strict TypeScript React web application inside apps/<app_name>/ in
  either Mode A (Vite + React SPA for Firebase Hosting, default) or Mode B
  (Next.js App Router for SSR/SEO on Firebase App Hosting or Cloud Run). Includes
  canonical strict tsconfig, ESLint flat config, Prettier, Vitest, and centralized
  Firebase Auth + App Check API client patterns.
---

# Add Client: React (`apps/<app_name>/`)

Supports **two explicit React architectures** inside `apps/<app_name>/`:
- **Mode A (Default) — Vite + React + TypeScript SPA:** Fast client-rendered SPA ideal for **Firebase Hosting**, authenticated dashboards, and interactive web apps.
- **Mode B (SSR / SEO) — Next.js App Router + TypeScript:** Server Components + streaming SSR ideal for **Firebase App Hosting** or **Cloud Run** when public SEO, OpenGraph metadata, or server-rendered routes are required.

---

## Step-by-Step Runbook

### Step 1: Verify Node.js & npm Tooling
Run `check-dev-env` for React before scaffolding:

```bash
python3 _agents/skills/check-dev-env/scripts/check_dev_env.py --react
```

---

### Step 2: Scaffold into `apps/<app_name>/` (Choose Mode A or Mode B)

#### Mode A (Default): Vite + React + TypeScript SPA
```bash
npm create vite@latest apps/<app_name> -- --template react-ts
npm --prefix apps/<app_name> install
npm --prefix apps/<app_name> install react-router-dom
npm --prefix apps/<app_name> install -D \
  prettier eslint @eslint/js typescript-eslint eslint-plugin-react-hooks \
  eslint-plugin-jsdoc globals vitest jsdom @testing-library/react @testing-library/jest-dom \
  @playwright/test
npx --prefix apps/<app_name> playwright install chromium webkit
```

#### Mode B (SSR / SEO): Next.js App Router + TypeScript
```bash
npx create-next-app@latest apps/<app_name> \
  --ts --app --eslint --src-dir --import-alias "@/*" --use-npm --yes
npm --prefix apps/<app_name> install -D \
  prettier @eslint/js typescript-eslint eslint-plugin-react-hooks \
  eslint-plugin-jsdoc globals vitest jsdom @testing-library/react @testing-library/jest-dom \
  @playwright/test
npx --prefix apps/<app_name> playwright install chromium webkit
```

---

### Step 3: Apply Canonical TypeScript, ESLint, Prettier & Playwright Configs
1. **TypeScript Strict Baseline:**
   - Copy `_agents/skills/add-client-react/resources/tsconfig.base.json` to `apps/<app_name>/tsconfig.base.json`.
   - Update `apps/<app_name>/tsconfig.json` (or `tsconfig.app.json` in Vite) to extend `./tsconfig.base.json` so `strict: true`, `noUncheckedIndexedAccess: true`, and `noImplicitOverride: true` are active everywhere.
2. **Prettier:**
   - Copy `_agents/skills/add-client-react/resources/prettierrc.json` to `apps/<app_name>/.prettierrc.json`.
3. **ESLint (Two-Speed Balanced + Strict-Types):**
   - Copy `_agents/skills/add-client-react/resources/eslint.config.mjs` to `apps/<app_name>/eslint.config.mjs` (remove any conflicting generated `eslint.config.js` if present).
4. **Playwright Real-Browser Responsive & Orientation Matrix:**
   - Copy `_agents/skills/add-client-react/resources/playwright.config.ts` to `apps/<app_name>/playwright.config.ts` (for Mode B Next.js, set `PLAYWRIGHT_WEB_COMMAND="npm run build && npm run start -- -p 4173"` or adjust `webServer.command`).
   - Copy `_agents/skills/add-client-react/resources/responsive_matrix.spec.ts` to `apps/<app_name>/e2e/responsive_matrix.spec.ts` so Chromium and WebKit/Safari verify portrait (`320x568`, `390x844`), landscape (`844x390`), tablet (`768x1024`, `1024x768`), and desktop (`1440x900`) layouts for zero horizontal CSS overflow and zero runtime console errors.
5. **`package.json` Scripts:**
   Ensure `apps/<app_name>/package.json` exposes consistent verification scripts used by `verify-codebase` and CI:
   ```json
   {
     "scripts": {
       "typecheck": "tsc --noEmit",
       "format": "prettier --write \"src/**/*.{ts,tsx,css,json}\"",
       "format:check": "prettier --check \"src/**/*.{ts,tsx,css,json}\"",
       "lint": "eslint src",
       "lint:strict": "eslint --max-warnings=0 src",
       "test": "vitest run",
       "test:e2e": "playwright test"
     }
   }
   ```

---

### Step 4: Organize Feature-Sliced Directory Layout & Shared API Client
Read `_agents/skills/add-client-react/references/vite_and_nextjs_patterns.md` and establish the clean module structure inside `apps/<app_name>/src/`:

```text
apps/<app_name>/src/
├── app/                          # Mode B: Next.js App Router routes (Server Components by default)
├── features/                     # Feature modules (components + custom hooks + feature types)
│   └── home/
│       ├── components/
│       ├── hooks/
│       └── types.ts
└── shared/
    ├── api/
    │   └── apiClient.ts          # Single fetch wrapper injecting Bearer JWT + App Check headers
    ├── auth/
    │   └── tokenProvider.ts      # Firebase Auth / Emulator token accessor
    ├── config/
    │   └── env.ts                # Validated VITE_* or NEXT_PUBLIC_* environment reader
    └── ui/                       # Accessible semantic UI primitives
```

- **Environment Template:** Commit `apps/<app_name>/.env.example` (never `.env.local` or `.env`) documenting `VITE_API_BASE_URL` / `VITE_USE_EMULATORS` (Mode A) or `NEXT_PUBLIC_API_BASE_URL` / `NEXT_PUBLIC_USE_EMULATORS` (Mode B).

---

### Step 5: Add Smoke Unit + Viewport Matrix Tests & Verify All Gates
1. Add an initial component or API-client unit test (e.g., `src/features/home/components/HomeView.test.tsx`) verifying accessible rendering with Vitest + Testing Library, and add new routes to `e2e/responsive_matrix.spec.ts`.
2. Run formatting, strict typechecking, linting, unit tests, and the real-browser responsive matrix:

```bash
npm --prefix apps/<app_name> run format
npm --prefix apps/<app_name> run typecheck
npm --prefix apps/<app_name> run lint:strict
npm --prefix apps/<app_name> run test
npm --prefix apps/<app_name> run test:e2e
```

Update root `AGENTS.md` and `docs/PROGRESS.md` if adding this client to an already-initialized workspace. Next, run `_agents/skills/design-system-workbench/SKILL.md` to brainstorm 10 switchable candidate themes, build the core `src/shared/ui/` component catalog, and compare them live at `/dev/design-system` before building feature screens.
