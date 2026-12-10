import 'package:material_ui/material_ui.dart';

import '../data/repositories/todo_repository.dart';
import '../ui/todos/view_models/todo_list_view_model.dart';

/// Lightweight [InheritedWidget] dependency container exposing [TodoRepository]
/// and [TodoListViewModel] across the widget tree without third-party DI.
final class AppDependencies extends InheritedWidget {
  /// Creates an [AppDependencies] scope providing [todoRepository] and
  /// [todoListViewModel] to [child].
  const AppDependencies({
    required this.todoRepository,
    required this.todoListViewModel,
    required super.child,
    super.key,
  });

  /// Single source of truth for local task persistence.
  final TodoRepository todoRepository;

  /// Root observable ViewModel coordinating task state and commands.
  final TodoListViewModel todoListViewModel;

  /// Resolves the nearest [AppDependencies] ancestor from [context].
  static AppDependencies of(BuildContext context) {
    final AppDependencies? scope = context
        .dependOnInheritedWidgetOfExactType<AppDependencies>();
    assert(
      scope != null,
      'No AppDependencies found in context. Wrap the app with AppDependencies.',
    );
    return scope!;
  }

  @override
  bool updateShouldNotify(AppDependencies oldWidget) {
    return todoRepository != oldWidget.todoRepository ||
        todoListViewModel != oldWidget.todoListViewModel;
  }
}
