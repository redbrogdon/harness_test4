# Golden Feature Slice Exemplar (`add-client-flutter`)

Use this end-to-end vertical slice as the canonical stylistic reference when implementing Flutter features in this harness. It demonstrates:
- **Dart 3.13+ Primary Constructors** (`final class const Habit({...})`) with zero `build_runner` codegen.
- **Hand-Written `Fake*Repository`** returning `Result<T>` (zero `mockito`).
- **Co-Located Small Classes** (sealed screen states alongside their owning `ViewModel`, private `_HabitTile` / `_ErrorBanner` `StatelessWidget`s alongside their screen).
- **Zero `Widget _build*()` Helper Methods** — every UI sub-tree is a real `StatelessWidget` class.
- **Lightweight Constructor / `InheritedWidget` DI** — zero `riverpod`, `bloc`, `provider`, or `get_it`.
- **`package:checks` + `pumpScreenMatrix`** assertions instead of legacy `expect()`.

---

## 1. Domain Model (`lib/domain/models/habit.dart`)

```dart
/// Immutable daily habit with [id], [title], and completion state [isCompleted].
final class const Habit({
  /// Stable unique identifier.
  required final String id,

  /// Human-readable habit title.
  required final String title,

  /// Whether the habit has been completed today.
  final bool isCompleted = false,
}) {
  /// Creates a [Habit].
  this;

  /// Parses a [Habit] from [json] using Dart 3 pattern matching.
  factory Habit.fromJson(Map<String, Object?> json) {
    if (json case {
      'id': final String id,
      'title': final String title,
      'isCompleted': final bool isCompleted,
    }) {
      return Habit(id: id, title: title, isCompleted: isCompleted);
    }
    throw const FormatException('Invalid Habit JSON payload.');
  }

  /// Serializes this habit into a JSON-compatible map.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'isCompleted': isCompleted,
  };

  /// Returns a copy with selectively updated fields.
  Habit copyWith({String? title, bool? isCompleted}) => Habit(
    id: id,
    title: title ?? this.title,
    isCompleted: isCompleted ?? this.isCompleted,
  );
}
```

---

## 2. Repository Contract & Stateful In-Memory Fake (`lib/data/repositories/habit_repository.dart`)

```dart
import '../../domain/models/habit.dart';
import '../../utils/result.dart';

/// Single source of truth for reading and toggling user [Habit] records.
abstract interface class HabitRepository {
  /// Fetches the ordered list of habits for the active user.
  Future<Result<List<Habit>>> fetchHabits();

  /// Toggles completion for [habitId] and returns the updated [Habit].
  Future<Result<Habit>> toggleHabit({required String habitId});
}

/// Deterministic in-memory [HabitRepository] for local prototyping and tests.
final class FakeHabitRepository implements HabitRepository {
  /// Creates a [FakeHabitRepository] seeded with [initialHabits].
  FakeHabitRepository({
    List<Habit> initialHabits = const <Habit>[],
    this.shouldFail = false,
  }) : _habits = List<Habit>.of(initialHabits);

  final List<Habit> _habits;

  /// When `true`, operations return an [Error] to exercise failure UI states.
  bool shouldFail;

  @override
  Future<Result<List<Habit>>> fetchHabits() async {
    if (shouldFail) {
      return Result<List<Habit>>.error(Exception('Unable to load habits.'));
    }
    return Result<List<Habit>>.ok(List<Habit>.unmodifiable(_habits));
  }

  @override
  Future<Result<Habit>> toggleHabit({required String habitId}) async {
    if (shouldFail) {
      return Result<Habit>.error(Exception('Unable to update habit.'));
    }
    final int index = _habits.indexWhere((Habit h) => h.id == habitId);
    if (index == -1) {
      return Result<Habit>.error(Exception('Habit "$habitId" not found.'));
    }

    final Habit updated = _habits[index].copyWith(
      isCompleted: !_habits[index].isCompleted,
    );
    _habits[index] = updated;
    return Result<Habit>.ok(updated);
  }
}
```

---

## 3. Co-Located Sealed UI State & ViewModel (`lib/ui/habits/view_models/habits_view_model.dart`)

```dart
import 'dart:collection';
import 'package:flutter/foundation.dart';

import '../../../data/repositories/habit_repository.dart';
import '../../../domain/models/habit.dart';
import '../../../utils/command.dart';
import '../../../utils/result.dart';

/// Exhaustive visual state union for the Habits screen.
sealed class HabitsUiState {
  /// Creates a [HabitsUiState].
  const HabitsUiState();
}

/// Initial loading state while habits are being fetched.
final class const HabitsLoading() extends HabitsUiState {
  /// Creates a [HabitsLoading] state.
  this;
}

/// Loaded state carrying an immutable [habits] snapshot (including empty list).
final class const HabitsLoaded({
  /// Ordered snapshot of loaded habits.
  required final UnmodifiableListView<Habit> habits,
}) extends HabitsUiState {
  /// Creates a [HabitsLoaded] state.
  this;
}

/// Recoverable error state carrying a human-readable [message].
final class const HabitsFailure({
  /// Human-readable error message for display.
  required final String message,
}) extends HabitsUiState {
  /// Creates a [HabitsFailure] state.
  this;
}

/// Presentation logic and user commands for `HabitsScreen`.
final class HabitsViewModel extends ChangeNotifier {
  /// Creates a [HabitsViewModel] backed by [habitRepository].
  HabitsViewModel({required this.habitRepository}) {
    // Initialize commands inside the constructor body (never reference primary
    // constructor parameters inside `late` field initializers).
    loadCommand = Command0<void>(_load);
    toggleCommand = Command1<void, String>(_toggle);
  }

  /// Repository supplying habit reads and completion updates.
  final HabitRepository habitRepository;
  HabitsUiState _uiState = const HabitsLoading();
  bool _disposed = false;

  /// Current screen state observed by `HabitsScreen`.
  HabitsUiState get uiState => _uiState;

  /// Loads the initial habit list from the repository.
  late final Command0<void> loadCommand;

  /// Toggles completion for a habit by its ID.
  late final Command1<void, String> toggleCommand;

  Future<Result<void>> _load() async {
    if (_disposed) {
      return const Result<void>.ok(null);
    }
    _uiState = const HabitsLoading();
    notifyListeners();

    final Result<List<Habit>> res = await habitRepository.fetchHabits();
    if (_disposed) {
      return const Result<void>.ok(null);
    }
    switch (res) {
      case Ok<List<Habit>>(:final value):
        _uiState = HabitsLoaded(habits: UnmodifiableListView<Habit>(value));
        notifyListeners();
        return const Result<void>.ok(null);
      case Error<List<Habit>>(:final error):
        _uiState = HabitsFailure(message: error.toString());
        notifyListeners();
        return Result<void>.error(error);
    }
  }

  Future<Result<void>> _toggle(String habitId) async {
    final Result<Habit> res = await habitRepository.toggleHabit(
      habitId: habitId,
    );
    if (_disposed) {
      return const Result<void>.ok(null);
    }
    switch (res) {
      case Ok<Habit>(:final value):
        if (_uiState case HabitsLoaded(:final habits)) {
          final List<Habit> next = <Habit>[
            for (final Habit item in habits)
              if (item.id == value.id) value else item,
          ];
          _uiState = HabitsLoaded(habits: UnmodifiableListView<Habit>(next));
          notifyListeners();
        }
        return const Result<void>.ok(null);
      case Error<Habit>(:final error):
        return Result<void>.error(error);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    loadCommand.dispose();
    toggleCommand.dispose();
    super.dispose();
  }
}
```

---

## 4. Screen & Private `StatelessWidget` Sub-Components (`lib/ui/habits/widgets/habits_screen.dart`)

```dart
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/habit.dart';
import '../view_models/habits_view_model.dart';

/// Displays daily habits observed from [viewModel].
final class const HabitsScreen({
  /// Presentation ViewModel driving this screen.
  required final HabitsViewModel viewModel,
  super.key,
}) extends StatelessWidget {
  /// Creates a [HabitsScreen].
  this;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Daily Habits')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: viewModel,
          builder: (BuildContext context, _) {
            return switch (viewModel.uiState) {
              HabitsLoading() => const Center(
                child: CircularProgressIndicator(),
              ),
              HabitsFailure(:final message) => _ErrorBanner(
                message: message,
                onRetry: viewModel.loadCommand.execute,
              ),
              HabitsLoaded(:final habits) when habits.isEmpty =>
                const _EmptyHabitsPlaceholder(),
              HabitsLoaded(:final habits) => ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: habits.length,
                itemBuilder: (BuildContext context, int index) {
                  final Habit habit = habits[index];
                  return _HabitTile(
                    habit: habit,
                    onToggle: () => viewModel.toggleCommand.execute(habit.id),
                  );
                },
              ),
            };
          },
        ),
      ),
    );
  }
}

final class const _HabitTile({
  required final Habit habit,
  required final VoidCallback onToggle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: habit.isCompleted,
      onChanged: (_) => onToggle(),
      title: Text(habit.title),
      controlAffinity: ListTileControlAffinity.leading,
    );
  }
}

final class const _EmptyHabitsPlaceholder() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('No habits yet. Add your first daily ritual to begin.'),
      ),
    );
  }
}

final class const _ErrorBanner({
  required final String message,
  required final VoidCallback onRetry,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
```

---

## 5. Route-Scoped Modal Safety & Accessible Custom Tap Targets

Never call unconditional `Navigator.of(context).pop(result)` inside a `showModalBottomSheet` or `showDialog` async callback or Cancel button—downward sheet drags and same-frame scrim taps can bypass/race `PopScope` and pop the underlying root `GoRouter` page. Pair modal helpers with a `callerRoute.isCurrent` open guard and a route-scoped pop guard:

```dart
/// Pops only the enclosing [ModalRoute] for [context] when it is still the
/// active topmost non-root route on its [Navigator].
void _popOwnModalRoute<T>(BuildContext context, [T? result]) {
  final ModalRoute<Object?>? route = ModalRoute.of(context);
  if (route == null || !route.isCurrent || route.isFirst) {
    return;
  }
  Navigator.of(context).pop<T>(result);
}

/// Opens a guarded modal dialog only when the caller route is still active.
Future<bool?> showConfirmDialog({required BuildContext context}) {
  final ModalRoute<Object?>? callerRoute = ModalRoute.of(context);
  if (callerRoute != null && !callerRoute.isCurrent) {
    return Future<bool?>.value();
  }
  return showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('Confirm action?'),
      actions: <Widget>[
        TextButton(
          onPressed: () => _popOwnModalRoute<bool>(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => _popOwnModalRoute<bool>(dialogContext, true),
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
}
```

When building a custom `InkWell` target (e.g., a 48x48dp check-in button), place `Semantics(container: true, button: true, ...)` **outside** `InkWell` and `ExcludeSemantics` strictly **inside** `InkWell.child` so `SemanticsAction.tap` and keyboard focus remain intact:

```dart
final class const _AccessibleToggleTarget({
  required final String label,
  required final bool isChecked,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      checked: isChecked,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Icon(isChecked ? Icons.check_box : Icons.check_box_outline_blank),
          ),
        ),
      ),
    );
  }
}
```

---

## 6. Unit, Semantics & Multi-Viewport Widget Tests (`test/ui/habits/habits_screen_test.dart`)

> Always assert with **`package:checks` `^0.4.0`** (`check(...)`) rather than legacy `expect()`. Note the `0.4.0` signatures: `.has('label', (T v) => v.prop)` takes the property name first, and `.isTrue` / `.isFalse` / `.isNull` / `.isNotEmpty` are getters (no parentheses). Always dispose `tester.ensureSemantics()` handles inside `try / finally`.

```dart
import 'package:checks/checks.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:my_app/data/repositories/habit_repository.dart';
import 'package:my_app/domain/models/habit.dart';
import 'package:my_app/ui/habits/view_models/habits_view_model.dart';
import 'package:my_app/ui/habits/widgets/habits_screen.dart';
import 'package:my_app/utils/result.dart';

import '../../helpers/screen_matrix_harness.dart';

void main() {
  group('HabitRepository & HabitsViewModel', () {
    test('toggles habit completion in FakeHabitRepository', () async {
      final FakeHabitRepository repository = FakeHabitRepository(
        initialHabits: const <Habit>[
          Habit(id: 'h1', title: 'Morning walk'),
          Habit(id: 'h2', title: 'Read 20 pages'),
        ],
      );

      final Result<Habit> toggled = await repository.toggleHabit(habitId: 'h1');
      check(toggled)
          .isA<Ok<Habit>>()
          .has('isCompleted', (Ok<Habit> r) => r.value.isCompleted)
          .isTrue;

      final Result<List<Habit>> all = await repository.fetchHabits();
      check(all)
          .isA<Ok<List<Habit>>>()
          .has(
            'ids',
            (Ok<List<Habit>> r) => r.value.map((Habit h) => h.id).toList(),
          )
          .deepEquals(<String>['h1', 'h2']);
    });
  });

  group('HabitsScreen', () {
    testWidgets('renders cleanly across the full viewport & 200% text matrix', (
      WidgetTester tester,
    ) async {
      final FakeHabitRepository repository = FakeHabitRepository(
        initialHabits: const <Habit>[
          Habit(id: 'h1', title: 'Morning walk'),
          Habit(id: 'h2', title: 'Read 20 pages', isCompleted: true),
        ],
      );
      final HabitsViewModel viewModel = HabitsViewModel(
        habitRepository: repository,
      );
      await viewModel.loadCommand.execute();

      final SemanticsHandle semanticsHandle = tester.ensureSemantics();
      try {
        await pumpScreenMatrix(
          tester,
          (ThemeMode themeMode) => MaterialApp(
            themeMode: themeMode,
            theme: ThemeData.light(useMaterial3: true),
            darkTheme: ThemeData.dark(useMaterial3: true),
            home: HabitsScreen(viewModel: viewModel),
          ),
          verifyVariant: (WidgetTester tester, ScreenViewportVariant _) async {
            check(find.text('Morning walk').evaluate()).isNotEmpty;
            check(
              tester
                  .getSemantics(find.text('Morning walk'))
                  .getSemanticsData()
                  .hasAction(SemanticsAction.tap),
            ).isTrue;
          },
        );
      } finally {
        semanticsHandle.dispose();
      }
    });
  });
}
```
