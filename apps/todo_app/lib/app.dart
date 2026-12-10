import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'config/app_dependencies.dart';
import 'config/app_env.dart';
import 'data/repositories/todo_repository.dart';
import 'data/services/local_storage_service.dart';
import 'routing/app_router.dart';
import 'routing/routes.dart';
import 'ui/core/themes/app_theme.dart';
import 'ui/todos/view_models/todo_list_view_model.dart';

/// Root widget for the local-only Todo Flutter application.
final class const TodoApp({
  /// Optional [ThemeMode] override (defaults to [ThemeMode.system]).
  final ThemeMode themeMode = ThemeMode.system,

  /// Optional [TodoRepository] override injected by `main.dart` or tests.
  final TodoRepository? repository,

  /// Optional pre-constructed [TodoListViewModel] injected by tests.
  final TodoListViewModel? viewModel,

  /// Optional custom [GoRouter] injected by tests.
  final GoRouter? routerConfig,

  /// Initial declarative route location when [routerConfig] is not provided.
  final String initialLocation = Routes.todos,
  super.key,
}) extends StatefulWidget {
  /// Creates a [TodoApp].
  this;

  @override
  State<TodoApp> createState() => _TodoAppState();
}

class _TodoAppState extends State<TodoApp> {
  TodoRepository? _ownedRepository;
  TodoListViewModel? _ownedViewModel;
  GoRouter? _ownedRouter;

  TodoRepository get _effectiveRepository =>
      widget.repository ??
      (_ownedRepository ??= LocalTodoRepository(
        storage: SharedPrefsLocalStorageService(),
      ));

  TodoListViewModel get _effectiveViewModel =>
      widget.viewModel ??
      (_ownedViewModel ??= TodoListViewModel(repository: _effectiveRepository));

  GoRouter get _effectiveRouter =>
      widget.routerConfig ??
      (_ownedRouter ??= createAppRouter(
        viewModel: _effectiveViewModel,
        initialLocation: widget.initialLocation,
      ));

  @override
  void initState() {
    super.initState();
    if (!(_effectiveViewModel.hasLoadedOnce ||
        _effectiveViewModel.loadTodos.running)) {
      unawaited(_effectiveViewModel.loadTodos.execute());
    }
  }

  @override
  void dispose() {
    _ownedRouter?.dispose();
    _ownedViewModel?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDependencies(
      todoRepository: _effectiveRepository,
      todoListViewModel: _effectiveViewModel,
      child: MaterialApp.router(
        title: AppEnv.displayName,
        debugShowCheckedModeBanner: false,
        themeMode: widget.themeMode,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        routerConfig: _effectiveRouter,
      ),
    );
  }
}
