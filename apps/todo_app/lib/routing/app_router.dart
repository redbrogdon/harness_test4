import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models/todo_error.dart';
import '../domain/models/todo_filter.dart';
import '../domain/models/todo_item.dart';
import '../domain/models/todo_validator.dart';
import '../ui/core/workbench/design_system_workbench_screen.dart';
import '../ui/todos/view_models/todo_list_view_model.dart';
import '../ui/todos/widgets/not_found_screen.dart';
import '../ui/todos/widgets/todo_detail_screen.dart';
import '../ui/todos/widgets/todo_dialogs.dart';
import '../ui/todos/widgets/todo_list_screen.dart';
import '../utils/result.dart';
import 'routes.dart';

/// Creates the declarative [GoRouter] for the Todo application, wiring semantic
/// navigation callbacks into screens and gating `/dev/design-system` behind
/// [kDebugMode].
GoRouter createAppRouter({
  required TodoListViewModel viewModel,
  String initialLocation = Routes.todos,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    errorBuilder: (BuildContext context, GoRouterState state) {
      return NotFoundScreen(onBackToTasks: () => context.go(Routes.todos));
    },
    routes: <RouteBase>[
      GoRoute(
        path: Routes.todos,
        builder: (BuildContext context, GoRouterState state) {
          final TodoFilter activeFilter = TodoFilter.fromQuery(
            state.uri.queryParameters['filter'],
          );
          return _RouteFilterSync(
            viewModel: viewModel,
            routeFilter: activeFilter,
            child: TodoListScreen(
              viewModel: viewModel,
              onSelectTodo: (String id) {
                context.go(Routes.todoDetail(id, filter: viewModel.filter));
              },
              onFilterChanged: (TodoFilter nextFilter) {
                context.go(Routes.todosWithFilter(nextFilter));
              },
              onClearSelection: () {
                context.go(Routes.todosWithFilter(viewModel.filter));
              },
              onOpenWorkbench: kDebugMode
                  ? () => context.push(Routes.designSystemWorkbench)
                  : null,
            ),
          );
        },
      ),
      GoRoute(
        path: Routes.todoDetailPattern,
        builder: (BuildContext context, GoRouterState state) {
          final String todoId = state.pathParameters['todoId'] ?? '';
          if (!TodoValidator.isValidId(todoId)) {
            return NotFoundScreen(
              onBackToTasks: () => context.go(Routes.todos),
            );
          }

          final TodoFilter activeFilter = TodoFilter.fromQuery(
            state.uri.queryParameters['filter'],
          );
          final bool isExpanded = MediaQuery.sizeOf(context).width >= 840;

          if (isExpanded) {
            return _RouteFilterSync(
              viewModel: viewModel,
              routeFilter: activeFilter,
              child: TodoListScreen(
                viewModel: viewModel,
                selectedTodoId: todoId,
                onSelectTodo: (String id) {
                  context.go(Routes.todoDetail(id, filter: viewModel.filter));
                },
                onFilterChanged: (TodoFilter nextFilter) {
                  context.go(Routes.todoDetail(todoId, filter: nextFilter));
                },
                onClearSelection: () {
                  context.go(Routes.todosWithFilter(viewModel.filter));
                },
                onOpenWorkbench: kDebugMode
                    ? () => context.push(Routes.designSystemWorkbench)
                    : null,
              ),
            );
          }

          return _RouteFilterSync(
            viewModel: viewModel,
            routeFilter: activeFilter,
            child: TodoDetailScreen(
              key: ValueKey<String>(todoId),
              todoId: todoId,
              viewModel: viewModel,
              onBackToList: () {
                context.go(Routes.todosWithFilter(activeFilter));
              },
              onTodoDeleted: (TodoItem removed) {
                final ScaffoldMessengerState? messenger =
                    ScaffoldMessenger.maybeOf(context);
                if (messenger != null) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: const Text('Task deleted'),
                        action: SnackBarAction(
                          label: 'Undo',
                          onPressed: () async {
                            await viewModel.restoreTodos.execute(<TodoItem>[
                              removed,
                            ]);
                            final Result<List<TodoItem>>? restoreResult =
                                viewModel.restoreTodos.result;
                            switch (restoreResult) {
                              case Ok<List<TodoItem>>():
                                if (messenger.mounted) {
                                  announceForAccessibility(
                                    messenger.context,
                                    'Tasks restored',
                                  );
                                }
                              case Error<List<TodoItem>>():
                                final TodoException exception =
                                    TodoListViewModel.extractException(
                                      restoreResult,
                                    );
                                if (messenger.mounted) {
                                  messenger
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(exception.userMessage),
                                      ),
                                    );
                                  announceForAccessibility(
                                    messenger.context,
                                    exception.userMessage,
                                  );
                                }
                              case null:
                                break;
                            }
                          },
                        ),
                      ),
                    );
                }
                announceForAccessibility(
                  context,
                  "Task '${removed.title}' deleted",
                );
              },
            ),
          );
        },
      ),
      if (kDebugMode)
        GoRoute(
          path: Routes.designSystemWorkbench,
          builder: (BuildContext context, GoRouterState state) {
            return const DesignSystemWorkbenchScreen();
          },
        ),
    ],
  );
}

final class _RouteFilterSync extends StatefulWidget {
  const _RouteFilterSync({
    required this.viewModel,
    required this.routeFilter,
    required this.child,
  });

  final TodoListViewModel viewModel;
  final TodoFilter routeFilter;
  final Widget child;

  @override
  State<_RouteFilterSync> createState() => _RouteFilterSyncState();
}

class _RouteFilterSyncState extends State<_RouteFilterSync> {
  @override
  void initState() {
    super.initState();
    widget.viewModel.syncFilterFromRoute(widget.routeFilter);
  }

  @override
  void didUpdateWidget(_RouteFilterSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routeFilter != widget.routeFilter ||
        oldWidget.viewModel != widget.viewModel) {
      widget.viewModel.syncFilterFromRoute(widget.routeFilter);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
