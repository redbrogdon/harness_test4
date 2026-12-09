# Flutter Layered MVVM + Command Reference (`add-client-flutter`)

Reference implementations using built-in Flutter primitives (`ChangeNotifier`, `ListenableBuilder`), Dart 3 sealed classes, `go_router`, and Effective Dart `///` documentation.

---

## 1. Sealed `Result<T>` (`lib/utils/result.dart`)

```dart
/// Represents the outcome of a fallible operation without throwing across layer boundaries.
sealed class Result<T> {
  /// Creates a [Result] instance.
  const Result();

  /// Wraps a successful [value] in an [Ok] result.
  const factory Result.ok(T value) = Ok<T>;

  /// Wraps a failure [error] in an [Error] result.
  const factory Result.error(Exception error) = Error<T>;
}

/// Successful [Result] variant carrying [value].
final class const Ok<T>(
  /// The resolved payload produced by the operation.
  final T value,
) extends Result<T> {
  /// Creates an [Ok] result with [value].
  this;
}

/// Failed [Result] variant carrying an [Exception].
final class const Error<T>(
  /// The exception describing why the operation failed.
  final Exception error,
) extends Result<T> {
  /// Creates an [Error] result with [error].
  this;
}
```

---

## 2. `Command0` & `Command1` Wrappers (`lib/utils/command.dart`)

```dart
import 'package:flutter/foundation.dart';

import 'result.dart';

/// Zero-argument asynchronous action returning a [Result].
typedef CommandAction0<T> = Future<Result<T>> Function();

/// Single-argument asynchronous action returning a [Result].
typedef CommandAction1<T, A> = Future<Result<T>> Function(A argument);

/// Observable wrapper around an asynchronous UI action.
///
/// Tracks [running], [error], and [completed] states so Views can disable
/// duplicate submissions and render feedback via [ListenableBuilder], while
/// guarding all post-`await` mutations and notifications against disposal.
abstract class Command<T> extends ChangeNotifier {
  bool _running = false;
  bool _disposed = false;
  Result<T>? _result;

  /// Whether the underlying asynchronous action is currently in flight.
  bool get running => _running;

  /// Whether the most recent execution finished with an [Error].
  bool get error => _result is Error<T>;

  /// Whether the most recent execution finished with an [Ok].
  bool get completed => _result is Ok<T>;

  /// The latest execution [Result], or `null` if not yet run or cleared.
  Result<T>? get result => _result;

  /// Resets [result] to `null` and notifies listeners if not disposed.
  void clearResult() {
    if (_disposed) {
      return;
    }
    _result = null;
    notifyListeners();
  }

  Future<void> _execute(CommandAction0<T> action) async {
    // Guard against duplicate concurrent taps or post-dispose invocations.
    if (_running || _disposed) {
      return;
    }

    _running = true;
    _result = null;
    notifyListeners();

    try {
      final Result<T> outcome = await action();
      if (_disposed) {
        return;
      }
      _result = outcome;
    } on Exception catch (exc) {
      if (!_disposed) {
        _result = Result<T>.error(exc);
      }
    } finally {
      _running = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A [Command] whose action requires no arguments.
final class Command0<T> extends Command<T> {
  /// Creates a [Command0] wrapping [_action].
  Command0(this._action);

  final CommandAction0<T> _action;

  /// Runs the wrapped zero-argument action.
  Future<void> execute() => _execute(_action);
}

/// A [Command] whose action accepts a single typed argument [A].
final class Command1<T, A> extends Command<T> {
  /// Creates a [Command1] wrapping [_action].
  Command1(this._action);

  final CommandAction1<T, A> _action;

  /// Runs the wrapped action with [argument].
  Future<void> execute(A argument) => _execute(() => _action(argument));
}
```

---

## 3. Typed Environment Config (`lib/config/app_env.dart`)

```dart
/// Compile-time environment configuration populated via `--dart-define-from-file`.
abstract final class AppEnv {
  /// Active environment label (`dev`, `staging`, `prod`).
  static const String appEnv = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'dev',
  );

  /// Whether Firebase SDKs should bind to the Local Emulator Suite.
  static const bool useEmulators = bool.fromEnvironment('USE_EMULATORS');

  /// Base URL for Cloud Run / REST API services (`8080` locally).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8080',
  );

  /// Local Firebase Auth Emulator port.
  static const int authEmulatorPort = int.fromEnvironment(
    'FIREBASE_AUTH_EMULATOR_PORT',
    defaultValue: 9099,
  );

  /// Local Cloud Firestore Emulator port (`8081` per root `firebase.json`).
  static const int firestoreEmulatorPort = int.fromEnvironment(
    'FIRESTORE_EMULATOR_PORT',
    defaultValue: 8081,
  );
}
```

### 3B. Lightweight Root Dependency Scope (`lib/config/app_dependencies.dart`)

Wire repositories and services via explicit constructor injection in `main.dart`. When multiple routes need access to shared repositories without prop-drilling, expose them through a zero-package `InheritedWidget` scope:

```dart
import 'package:flutter/widgets.dart';

import '../data/repositories/notes_repository.dart';

/// Root dependency container exposing app-wide repositories without external DI packages.
final class const AppDependencies({
  /// Shared notes repository exposed to descendant routes.
  required final NotesRepository notesRepository,
  required super.child,
  super.key,
}) extends InheritedWidget {
  /// Creates an [AppDependencies] scope wrapping [child].
  this;

  /// Looks up the nearest [AppDependencies] scope in [context].
  static AppDependencies of(BuildContext context) {
    final AppDependencies? scope = context
        .dependOnInheritedWidgetOfExactType<AppDependencies>();
    assert(scope != null, 'No AppDependencies found in widget tree.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppDependencies oldWidget) =>
      notesRepository != oldWidget.notesRepository;
}
```

---

## 4. ViewModel & `ListenableBuilder` View Pattern

```dart
import 'dart:collection';

import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/notes_repository.dart';
import '../../../domain/models/note.dart';
import '../../../utils/command.dart';
import '../../../utils/result.dart';

/// Presentation state and user commands for the Home screen.
final class HomeViewModel extends ChangeNotifier {
  /// Creates a [HomeViewModel] backed by [notesRepository].
  HomeViewModel({required this.notesRepository}) {
    loadNotes = Command0<void>(_loadNotes);
    addNote = Command1<void, String>(_addNote);
  }

  /// Repository supplying note reads and writes.
  final NotesRepository notesRepository;
  List<Note> _notes = const <Note>[];
  bool _disposed = false;

  /// Immutable snapshot of currently loaded notes.
  UnmodifiableListView<Note> get notes => UnmodifiableListView<Note>(_notes);

  /// Command that fetches initial notes from the repository.
  late final Command0<void> loadNotes;

  /// Command that creates a new note with the given title.
  late final Command1<void, String> addNote;

  Future<Result<void>> _loadNotes() async {
    final Result<List<Note>> res = await notesRepository.fetchNotes();
    if (_disposed) {
      return const Result<void>.ok(null);
    }
    switch (res) {
      case Ok<List<Note>>(:final value):
        _notes = value;
        notifyListeners();
        return const Result<void>.ok(null);
      case Error<List<Note>>(:final error):
        return Result<void>.error(error);
    }
  }

  Future<Result<void>> _addNote(String title) async {
    final String trimmed = title.trim();
    if (trimmed.isEmpty) {
      return Result<void>.error(Exception('Note title cannot be empty.'));
    }

    final Result<Note> res = await notesRepository.createNote(title: trimmed);
    if (_disposed) {
      return const Result<void>.ok(null);
    }
    switch (res) {
      case Ok<Note>(:final value):
        _notes = <Note>[value, ..._notes];
        notifyListeners();
        return const Result<void>.ok(null);
      case Error<Note>(:final error):
        return Result<void>.error(error);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    loadNotes.dispose();
    addNote.dispose();
    super.dispose();
  }
}

/// Home screen observing [HomeViewModel] without direct data-layer imports.
final class const HomeScreen({
  /// Presentation ViewModel driving this screen.
  required final HomeViewModel viewModel,
  super.key,
}) extends StatelessWidget {
  /// Creates a [HomeScreen] bound to [viewModel].
  this;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      body: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[
          viewModel,
          viewModel.loadNotes,
        ]),
        builder: (BuildContext context, _) {
          if (viewModel.loadNotes.running) {
            return const Center(child: CircularProgressIndicator());
          }
          if (viewModel.loadNotes.error) {
            return _ErrorRetryBanner(onRetry: viewModel.loadNotes.execute);
          }
          if (viewModel.notes.isEmpty) {
            return const Center(child: Text('No notes yet.'));
          }
          return ListView.builder(
            itemCount: viewModel.notes.length,
            itemBuilder: (BuildContext context, int index) {
              final Note note = viewModel.notes[index];
              return ListTile(title: Text(note.title));
            },
          );
        },
      ),
    );
  }
}

final class const _ErrorRetryBanner({
  required final VoidCallback onRetry,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: FilledButton(
        onPressed: onRetry,
        child: const Text('Retry'),
      ),
    );
  }
}
```

---

## 5. `go_router` Auth Redirect Wiring (`lib/routing/app_router.dart`)

```dart
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Contract exposed by an auth repository so [GoRouter] re-evaluates redirects on session change.
abstract interface class AuthSessionListenable implements Listenable {
  /// Whether a valid user session is currently active.
  bool get isAuthenticated;
}

/// Builds the application [GoRouter] with centralized authentication redirects.
GoRouter createAppRouter({
  required AuthSessionListenable authSession,
  required WidgetBuilder homeBuilder,
  required WidgetBuilder signInBuilder,
}) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: authSession,
    redirect: (BuildContext context, GoRouterState state) {
      final bool loggedIn = authSession.isAuthenticated;
      final bool onSignInRoute = state.matchedLocation == '/sign-in';

      if (!loggedIn && !onSignInRoute) {
        return '/sign-in';
      }
      if (loggedIn && onSignInRoute) {
        return '/';
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) =>
            homeBuilder(context),
      ),
      GoRoute(
        path: '/sign-in',
        builder: (BuildContext context, GoRouterState state) =>
            signInBuilder(context),
      ),
    ],
  );
}
```

### 5B. Splitting Large Routing Tables & Callback Injection (`lib/routing/*_routes.dart`)

Keep routes in a single `lib/routing/app_router.dart` for small apps (`<= 8` routes). Once an app exceeds **~8–10 routes** (or when parallel builders add routes on separate branches), decompose `routes:` into per-feature `List<RouteBase>` modules under `lib/routing/` (e.g., `lib/routing/notes_routes.dart`, `lib/routing/settings_routes.dart`) and keep `context.go(...)` wiring inside the routing layer by injecting semantic callbacks into feature screens:

```dart
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../config/app_dependencies.dart';
import '../ui/notes/widgets/note_detail_screen.dart';
import '../ui/notes/widgets/notes_screen.dart';
import 'routes.dart';

/// Builds the Notes feature route subtree, injecting navigation callbacks so
/// feature widgets remain decoupled from [GoRouter] and easy to test.
List<RouteBase> buildNotesRoutes({
  required bool Function(String id) isValidNoteId,
}) {
  return <RouteBase>[
    GoRoute(
      path: Routes.notes,
      builder: (BuildContext context, GoRouterState state) {
        final AppDependencies deps = AppDependencies.of(context);
        return NotesScreen(
          repository: deps.notesRepository,
          onSelectNote: (String noteId) {
            if (!isValidNoteId(noteId)) {
              return;
            }
            context.go(Routes.noteDetail(noteId));
          },
          onCreateNote: () => context.go(Routes.noteCreate),
        );
      },
      routes: <RouteBase>[
        GoRoute(
          path: ':noteId',
          builder: (BuildContext context, GoRouterState state) {
            final String rawId = state.pathParameters['noteId'] ?? '';
            final String noteId = isValidNoteId(rawId) ? rawId : '';
            return NoteDetailScreen(
              key: ValueKey<String>(noteId),
              noteId: noteId,
              onClose: () => context.go(Routes.notes),
            );
          },
        ),
      ],
    ),
  ];
}
```

Then compose feature route modules in `lib/routing/app_router.dart`:

```dart
routes: <RouteBase>[
  ...buildNotesRoutes(isValidNoteId: NoteValidator.isValidId),
  ...buildSettingsRoutes(),
],
```

---

## 6. Web-Safe Firebase Emulator Connection Helper

Avoid importing `dart:io` so Flutter Web builds remain compatible:

```dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../config/app_env.dart';

/// Connects Firebase Auth and Firestore to the Local Emulator Suite when enabled.
Future<void> connectFirebaseEmulatorsIfEnabled() async {
  if (!AppEnv.useEmulators) {
    return;
  }

  // Android emulators map host loopback to 10.0.2.2; iOS/Web/Desktop use localhost.
  final String host =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
          ? '10.0.2.2'
          : 'localhost';

  await FirebaseAuth.instance.useAuthEmulator(host, AppEnv.authEmulatorPort);
  FirebaseFirestore.instance.useFirestoreEmulator(
    host,
    AppEnv.firestoreEmulatorPort,
  );
}
```

---

## 7. Local-Only Storage & Parameterized Route Hardening Checklist

When building offline-first apps backed by `LocalStorageService` (`SharedPreferencesAsync` + versioned JSON envelopes) or parameterized `GoRouter` routes (`/items/:itemId`):

1. **Non-Poisoning Serialized Write Queue (`catch on Object`):** Serialize storage mutations through a FIFO `Future` chain that catches `on Object` (not just `on Exception`) when advancing the tail future—otherwise a `TypeError` or `Error` permanently poisons every subsequent queued write.
2. **Pre-Encode Size Bounds & Strict JSON Decoding:** Check `raw.length > maxEntryBytes` *before* calling `utf8.encode(raw)` to prevent memory spikes; enforce strict key whitelists (rejecting unknown/`__proto__`/`constructor`/`prototype` keys) and explicit string/numeric bounds inside every `fromJson` factory; catch `on TypeError` / `on FormatException` / `on Object` as corrupted-storage recovery states rather than crashing startup.
3. **Quarantine Backups & Android Backup Hygiene:** When quarantining corrupted JSON entries, sanitize backup key segments to `[a-zA-Z0-9_-]`, cap and prune retained backups per write, and set `android:allowBackup="false"` in `android/app/src/main/AndroidManifest.xml`.
4. **Parameterized `GoRouter` Route Safety:** Validate `:id` path parameters (rejecting reserved route segments such as `'new'`, dot segments, or malformed IDs) before building URIs or passing them to ViewModels. Key parameterized screen widgets with `ValueKey<String>(id)` and handle `didUpdateWidget` when swapping directly between two entity routes so controllers and listeners never retain stale state.
5. **Background Isolate Plugins (e.g., Notification Actions):** If a feature registers a `@pragma('vm:entry-point')` background isolate callback, initialize plugins via a Web-safe conditional wrapper (`DartPluginRegistrant.ensureInitialized()` on VM, no-op on Web), register iOS `setPluginRegistrantCallback` in `AppDelegate.swift`, and serialize concurrent background writes through a non-poisoning FIFO queue.
