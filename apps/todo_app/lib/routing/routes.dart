import '../domain/models/todo_filter.dart';

/// Named route paths and URI builders for the Todo application.
abstract final class Routes {
  /// Primary root route displaying the Todo workspace (`/`).
  static const String todos = '/';

  /// Parameterized route pattern for inspecting and editing a task.
  static const String todoDetailPattern = '/todos/:todoId';

  /// Debug-only route mounting the 10-theme Design System Workbench.
  static const String designSystemWorkbench = '/dev/design-system';

  /// Builds the root workspace path with an optional `?filter=` query parameter.
  static String todosWithFilter(TodoFilter filter) {
    if (filter == TodoFilter.all) {
      return todos;
    }
    return Uri(
      path: todos,
      queryParameters: <String, String>{'filter': filter.queryValue},
    ).toString();
  }

  /// Builds the deep-linkable task detail path `/todos/:todoId`, preserving
  /// [filter] when non-default.
  static String todoDetail(String id, {TodoFilter? filter}) {
    final Map<String, String>? query =
        (filter == null || filter == TodoFilter.all)
        ? null
        : <String, String>{'filter': filter.queryValue};
    final Uri uri = Uri(
      pathSegments: <String>['todos', id],
      queryParameters: query,
    );
    return '/$uri';
  }
}
