---
name: add-client-flutter
description: >-
  Scaffolds a multi-platform Flutter client inside apps/<app_name>/ using the official
  layered MVVM architecture (ChangeNotifier, Command, Result, Repository, Service,
  go_router), strict Dart 3 static analysis, --dart-define-from-file config, and
  optional Firebase Emulator wiring. Use when creating a new Flutter app during
  project kickoff or adding a mobile/web/desktop Flutter client to an existing repo.
---

# Add Client: Flutter (`apps/<app_name>/`)

Scaffolds a clean, zero-magic Flutter application organized around the official layered **MVVM + Command** architecture under `apps/<app_name>/`.

---

## Prerequisites & Inputs
Confirm (or derive from the approved Gate 1 plan):
- `<display_name>`: Human-readable app title shown on Android/iOS launchers and Web tabs (e.g., `Daily Habits` — never leave generic `Client App` or `client_app`).
- `<app_name>`: Directory slug under `apps/` (e.g., `mobile` or `app`).
- `<pkg_name>`: Valid Dart snake_case package name matching the real app (e.g., `daily_habits`).
- `<org>`: Reverse-domain organization prefix (e.g., `com.yourorg`; default `com.example` only if unspecified).
- Persistence mode: **Local-only on-device** (`shared_preferences` behind a `LocalStorageService`), local mocks, or Firebase (`firebase_core`, `firebase_auth`, `cloud_firestore`).

---

## Step-by-Step Runbook

### Step 1: Verify Flutter & Dart Tooling
Run the environment check for Flutter before scaffolding:

```bash
python3 _agents/skills/check-dev-env/scripts/check_dev_env.py --flutter
```

### Step 2: Scaffold Flutter App & Sync Real App Identity into `apps/<app_name>/`
Never scaffold at the repository root. Create the project inside `apps/<app_name>/` using the real `<pkg_name>` and `<org>`:

```bash
flutter create --org <org> --project-name <pkg_name> apps/<app_name>
```

Immediately sync `<display_name>` into platform launchers and app metadata so physical Android/iOS/Web builds display the real app name instead of `<pkg_name>`:
- **Android:** Set `android:label="<display_name>"` and `android:allowBackup="false"` in `apps/<app_name>/android/app/src/main/AndroidManifest.xml` (prevents Android Auto Backup from silently uploading local-only or sensitive `SharedPreferences` data to cloud backups).
- **iOS (if `ios/` exists):** Set `CFBundleDisplayName` to `<display_name>` in `apps/<app_name>/ios/Runner/Info.plist`.
- **Web (if `web/` exists):** Set `<title><display_name></title>` in `apps/<app_name>/web/index.html` and `"name"` / `"short_name"` in `apps/<app_name>/web/manifest.json`.
- **Config JSON:** Set `"APP_DISPLAY_NAME": "<display_name>"` in `apps/<app_name>/config/dev.example.json` and `config/dev.json`.

### Step 3: Enable the `dart-mcp` Server
Activate the bundled Dart/Flutter MCP plugin in `_agents/plugins.json`:

```bash
python3 _agents/skills/kickoff-new-project/scripts/configure_plugins.py --enable dart-mcp
```

### Step 4: Install Canonical Analyzer & Environment Configs
1. Copy `_agents/skills/add-client-flutter/resources/analysis_options.yaml` to `apps/<app_name>/analysis_options.yaml` (overwriting the default generated file).
2. Copy `_agents/skills/add-client-flutter/resources/config_dev.example.json` to:
   - `apps/<app_name>/config/dev.example.json` (committed template)
   - `apps/<app_name>/config/dev.json` (local dev values; ensure sensitive overrides are never committed)

### Step 5: Add `material_ui`, `go_router`, `checks`, Optional Local Persistence, Pub Workspace & Layered MVVM Layout
1. Add the standalone Flutter 3.50+ Material package (`material_ui`, replacing deprecated `package:flutter/material.dart`), declarative routing (`go_router`), and type-safe test assertions (`checks` `^0.4.0`—note `.has('name', extractor)` and getter matchers `.isNotEmpty`, `.isNull`, `.isTrue`, plus Flutter 3.50+/Dart 3.14+ idioms in `_agents/rules/flutter-dart.md`):
   ```bash
   flutter pub add material_ui go_router --directory=apps/<app_name>
   flutter pub add --dev checks --directory=apps/<app_name>
   ```
   - **If Local-Only On-Device Persistence was selected at Gate 1:** Also add `shared_preferences` (`flutter pub add shared_preferences --directory=apps/<app_name>`) and wrap `SharedPreferencesAsync` behind a `LocalStorageService` interface (paired with `FakeLocalStorageService` in tests, zero `dart:io` imports, versioned JSON envelope, raw-byte size cap, and serialized write queue). Keep size caps and sharding as **internal architectural safeguards**—do not surface noisy `"Local-Only Storage"` banners or artificial record limits in end-user UI unless requested—and prefer multi-year yearly/partitioned shards (`>= 365`-day default history windows) over tight `100`-day ceilings for date-based records.
2. **Dart Pub Workspace (When 2+ Dart/Flutter Packages Exist):**
   Whenever `packages/shared_models` or `services/<dart-service>` also exists in the repository, link them via a single root `pubspec.yaml` workspace (with `resolution: workspace` inside each member `pubspec.yaml`) so lockfiles and analyzer contexts stay unified:
   ```yaml
   # Root pubspec.yaml (only when 2+ Dart/Flutter packages coexist)
   name: workspace_root
   publish_to: none
   environment:
     sdk: ^3.14.0
   workspace:
     - apps/<app_name>
     - packages/shared_models
   ```
3. Replace the default counter boilerplate in `apps/<app_name>/lib/` with the layered MVVM directory layout. Read `_agents/skills/add-client-flutter/references/mvvm_command_architecture.md` and `_agents/skills/add-client-flutter/references/golden_feature_slice.md` for canonical implementations of `Result<T>`, disposal-safe `Command0`/`Command1`, Dart 3.14+ primary constructors, `Fake*Repository` test doubles, private `StatelessWidget` sub-components (zero `_buildFoo()` helper methods), local-storage/route hardening, and `package:checks` tests:

   ```text
   apps/<app_name>/lib/
   ├── main.dart                     # Entrypoint: optional emulator wiring + constructor DI
   ├── app.dart                      # MaterialApp.router + Material 3 light/dark themes
   ├── config/
   │   ├── app_dependencies.dart     # Optional lightweight InheritedWidget DI scope
   │   └── app_env.dart              # Typed String/bool.fromEnvironment constants
   ├── data/
   │   ├── repositories/             # Single source of truth + Fake* implementations
   │   └── services/                 # Stateless HTTP / Firebase / storage wrappers
   ├── domain/
   │   └── models/                   # Immutable Dart 3.14+ models (primary constructors, fromJson)
   ├── routing/
   │   ├── app_router.dart           # GoRouter configuration + centralized auth redirect
   │   ├── routes.dart               # Route path constants & validated path builders
   │   └── *_routes.dart             # Optional per-feature List<RouteBase> modules once > ~8–10 routes
   ├── ui/
   │   ├── core/
   │   │   ├── themes/               # Material 3 ColorScheme, typography, spacing tokens
   │   │   └── ui/                   # Shared accessible widgets (48x48 min targets, Semantics)
   │   └── home/                     # Initial feature slice
   │       ├── view_models/
   │       │   └── home_view_model.dart
   │       └── widgets/
   │           └── home_screen.dart
   └── utils/
       ├── command.dart              # Command0 / Command1 ChangeNotifier action wrappers
       └── result.dart               # Sealed Result<T> (Ok<T> | Error<T>)
   ```

### Step 6: Wire Automatic Firebase Emulator Support (When Firebase Is Used)
If the app uses Firebase (`add-backend-firebase`), initialize `Firebase.initializeApp(...)` in `main.dart` and connect to the Local Emulator Suite whenever `const bool.fromEnvironment('USE_EMULATORS')` is `true` (see the cross-platform `connectFirebaseEmulatorsIfEnabled()` snippet in `references/mvvm_command_architecture.md` which routes Android emulators to `10.0.2.2` and iOS/Web/Desktop to `localhost` on Firestore port `8081` without importing `dart:io`).

### Step 7: Install Multi-Viewport & Headless Screenshot Harnesses and Verify
1. Copy `_agents/skills/add-client-flutter/resources/screen_matrix_harness.dart` to `apps/<app_name>/test/helpers/screen_matrix_harness.dart`, and copy `_agents/skills/add-client-flutter/resources/screenshot_harness.dart` to `apps/<app_name>/test/helpers/screenshot_harness.dart` (used for headless `2x` DPR PNG visual previews with real SDK `Roboto` + `MaterialIcons` fonts and enabled Material shadows whenever live browser/device capture is unavailable).
2. Update `apps/<app_name>/test/widget_test.dart` (and every future feature screen test) to call `pumpScreenMatrix(...)` and assert with `package:checks` (`check(...)`, never legacy `expect()`) so `flutter test` mechanically verifies every screen across:
   - Compact phone portrait (`320x568`), notched phone portrait (`390x844`), and **phone landscape (`844x390`)**
   - `200%` accessibility `TextScaler` and open **soft-keyboard (`viewInsetsBottom: 320`)**
   - Tablet portrait/landscape (`768x1024`, `1024x768`) and desktop (`1440x900`)
   - Both `ThemeMode.light` & `ThemeMode.dark`, and `TargetPlatform.iOS`, `android`, and `macOS`
3. Format, analyze, run the multi-viewport widget test matrix, and (if `web/` is enabled) verify Web compilation so unguarded `dart:io` imports never slip past VM tests:
   ```bash
   dart format apps/<app_name>
   flutter analyze --fatal-warnings apps/<app_name>
   flutter test apps/<app_name>
   flutter build web --no-pub # Run from inside apps/<app_name> when web/ exists
   ```

---

## Running Locally, Physical Device Upgrades & Android Plugin Troubleshooting

1. **Launch Locally** from `apps/<app_name>/`:
   ```bash
   flutter run --dart-define-from-file=config/dev.json
   ```
2. **Physical Android In-Place Upgrades (Preserve User Data):**
   - **NEVER use `flutter install`** to update an existing app on a physical Android device—it uninstalls the previous build first and **wipes all on-device `SharedPreferences` / SQLite data**!
   - Always discover the target serial with `adb devices -l` and upgrade in-place (see `_agents/skills/run-local-stack/SKILL.md` Section 3):
     ```bash
     flutter build apk --release --dart-define-from-file=config/dev.json
     adb -s <device-id> install -r build/app/outputs/flutter-apk/app-release.apk
     ```
3. **Android Native Plugin `compileSdk` / Desugaring Check:**
   - Adding modern Android plugins (such as `flutter_local_notifications` pulling newer `androidx.core` AARs) can fail `assembleRelease` (`checkReleaseAarMetadata`) against Flutter's default `compileSdk` or require Java core library desugaring. Run `flutter build apk --release` right after adding native Android plugins and bump `compileSdk` / enable `isCoreLibraryDesugaringEnabled = true` in `apps/<app_name>/android/app/build.gradle.kts` when required by the plugin AAR error.
4. **Live `dart-mcp-server` Inspection Loop:**
   Whenever a live Flutter app instance is running during development or QA, attach `dart-mcp-server` tools for real-time inspection:
   - Connect via `dtd` / `vm_service`.
   - After editing `lib/**`, trigger `hot_reload` (or `hot_restart` when changing `main()`, routing, or state initialization).
   - Call `get_runtime_errors` and `widget_inspector` to catch live `RenderFlex` overflows or tree anomalies, and drive interactive flows via `flutter_driver_command`.

Update root `AGENTS.md` and `docs/PROGRESS.md` if adding this client to an already-initialized workspace. Next, run `_agents/skills/design-system-workbench/SKILL.md` to brainstorm 10 switchable candidate themes (plus launcher icon concepts), build the core `lib/ui/core/ui/` component catalog, and compare them live at `/dev/design-system` before building feature screens.
