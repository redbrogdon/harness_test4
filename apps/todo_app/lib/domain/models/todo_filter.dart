/// Filter modes for viewing local tasks in the Todo workspace.
enum TodoFilter {
  /// Displays both active and completed tasks.
  all('all', 'All'),

  /// Displays only incomplete tasks.
  active('active', 'Active'),

  /// Displays only completed tasks.
  completed('completed', 'Completed');

  const TodoFilter(this.queryValue, this.label);

  /// URL query string value (`?filter=<queryValue>`).
  final String queryValue;

  /// Human-readable UI label for filter controls and navigation items.
  final String label;

  /// Normalizes a raw `?filter=` query parameter into a valid [TodoFilter],
  /// defaulting any missing or unrecognized value safely to [TodoFilter.all].
  static TodoFilter fromQuery(String? rawValue) {
    final String? normalized = rawValue?.trim().toLowerCase();
    return switch (normalized) {
      'active' => TodoFilter.active,
      'completed' => TodoFilter.completed,
      _ => TodoFilter.all,
    };
  }
}
