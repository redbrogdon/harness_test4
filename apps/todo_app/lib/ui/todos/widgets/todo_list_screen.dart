import 'package:material_ui/material_ui.dart';

import '../../../config/app_env.dart';
import '../../../domain/models/todo_error.dart';
import '../../../domain/models/todo_filter.dart';
import '../../../domain/models/todo_item.dart';
import '../../../utils/result.dart';
import '../../core/themes/design_tokens.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/app_card.dart';
import '../../core/ui/app_status_badge.dart';
import '../view_models/todo_list_view_model.dart';
import 'create_todo_modal.dart';
import 'todo_date_format.dart';
import 'todo_detail_screen.dart';
import 'todo_dialogs.dart';

/// Primary responsive Todo workspace supporting Compact (`<600px`), Medium
/// (`600–839px`), and Expanded (`>=840px` master-detail split) layouts.
final class TodoListScreen extends StatefulWidget {
  /// Creates a [TodoListScreen].
  const TodoListScreen({
    required this.viewModel,
    required this.onSelectTodo,
    required this.onFilterChanged,
    required this.onClearSelection,
    this.selectedTodoId,
    this.onOpenWorkbench,
    super.key,
  });

  /// Root observable ViewModel backing task state and mutations.
  final TodoListViewModel viewModel;

  /// Semantic callback invoked when the user opens a task's detail view.
  final ValueChanged<String> onSelectTodo;

  /// Semantic callback invoked when the user selects a new [TodoFilter].
  final ValueChanged<TodoFilter> onFilterChanged;

  /// Semantic callback closing the selected detail pane and returning to `/`.
  final VoidCallback onClearSelection;

  /// Active task ID selected in Expanded (`>=840px`) master-detail mode.
  final String? selectedTodoId;

  /// Optional debug-only callback opening `/dev/design-system`.
  final VoidCallback? onOpenWorkbench;

  @override
  State<TodoListScreen> createState() => _TodoListScreenState();
}

class _TodoListScreenState extends State<TodoListScreen> {
  bool _isDetailDirty = false;

  Future<void> _openCreateModal() async {
    final TodoItem? created = await showCreateTodoModal(
      context,
      viewModel: widget.viewModel,
    );
    if (!mounted || created == null) {
      return;
    }

    if (widget.viewModel.filter == TodoFilter.completed) {
      widget.viewModel.setFilter(TodoFilter.all);
      widget.onFilterChanged(TodoFilter.all);
    }
    announceForAccessibility(context, 'Task added: ${created.title}');
  }

  Future<void> _handleSelectTodo(String todoId) async {
    if (widget.selectedTodoId == todoId) {
      return;
    }
    if (_isDetailDirty && widget.selectedTodoId != null) {
      final bool discard = await showDiscardChangesDialog(context);
      if (!mounted || !discard) {
        return;
      }
      setState(() {
        _isDetailDirty = false;
      });
    }
    widget.onSelectTodo(todoId);
  }

  void _handleFilterChange(TodoFilter nextFilter) {
    if (widget.viewModel.filter == nextFilter) {
      return;
    }
    widget.viewModel.setFilter(nextFilter);
    widget.onFilterChanged(nextFilter);
    announceForAccessibility(context, 'Showing ${nextFilter.label} tasks');
  }

  Future<void> _handleToggleTodo(TodoItem item) async {
    final TodoFilter filterBeforeToggle = widget.viewModel.filter;
    await widget.viewModel.toggleTodo.execute(item.id);
    if (!mounted) {
      return;
    }

    final Result<TodoItem>? result = widget.viewModel.toggleTodo.result;
    switch (result) {
      case Ok<TodoItem>(value: final TodoItem toggled):
        if (toggled.isCompleted && filterBeforeToggle == TodoFilter.active) {
          _showUndoSnackBar(
            message: 'Task completed',
            onUndo: () => _undoToggle(toggled.id),
          );
        }
        announceForAccessibility(
          context,
          toggled.isCompleted
              ? "Marked '${toggled.title}' as complete"
              : "Marked '${toggled.title}' as active",
        );
      case Error<TodoItem>():
        final TodoException exception = TodoListViewModel.extractException(
          result,
        );
        _showErrorSnackBar(exception.userMessage);
      case null:
        break;
    }
  }

  Future<void> _undoToggle(String id) async {
    await widget.viewModel.toggleTodo.execute(id);
    if (!mounted) {
      return;
    }
    final Result<TodoItem>? result = widget.viewModel.toggleTodo.result;
    if (result is Error<TodoItem>) {
      _showErrorSnackBar(
        TodoListViewModel.extractException(result).userMessage,
      );
    } else if (result is Ok<TodoItem>) {
      announceForAccessibility(context, 'Task restored to active');
    }
  }

  Future<void> _handleDeleteTodo(TodoItem item) async {
    await widget.viewModel.deleteTodo.execute(item.id);
    if (!mounted) {
      return;
    }

    final Result<TodoItem>? result = widget.viewModel.deleteTodo.result;
    switch (result) {
      case Ok<TodoItem>(value: final TodoItem removed):
        if (widget.selectedTodoId == removed.id) {
          _isDetailDirty = false;
          widget.onClearSelection();
        }
        _handleDeletedSnapshot(removed);
      case Error<TodoItem>():
        final TodoException exception = TodoListViewModel.extractException(
          result,
        );
        _showErrorSnackBar(exception.userMessage);
      case null:
        break;
    }
  }

  void _handleDeletedSnapshot(TodoItem removed) {
    if (!mounted) {
      return;
    }
    _showUndoSnackBar(
      message: 'Task deleted',
      onUndo: () => _restoreSnapshots(<TodoItem>[removed]),
    );
    announceForAccessibility(context, "Task '${removed.title}' deleted");
  }

  Future<void> _handleClearCompleted() async {
    final int count = widget.viewModel.completedCount;
    if (count == 0) {
      return;
    }
    final bool confirmed = await showClearCompletedDialog(
      context,
      count: count,
    );
    if (!mounted || !confirmed) {
      return;
    }

    await widget.viewModel.clearCompleted.execute();
    if (!mounted) {
      return;
    }

    final Result<List<TodoItem>>? result =
        widget.viewModel.clearCompleted.result;
    switch (result) {
      case Ok<List<TodoItem>>(value: final List<TodoItem> removed):
        if (removed.isEmpty) {
          return;
        }
        if (widget.selectedTodoId != null &&
            removed.any((TodoItem i) => i.id == widget.selectedTodoId)) {
          _isDetailDirty = false;
          widget.onClearSelection();
        }
        final String noun = removed.length == 1 ? 'task' : 'tasks';
        final String summary = '${removed.length} completed $noun cleared';
        _showUndoSnackBar(
          message: summary,
          onUndo: () => _restoreSnapshots(removed),
        );
        announceForAccessibility(context, summary);
      case Error<List<TodoItem>>():
        final TodoException exception = TodoListViewModel.extractException(
          result,
        );
        _showErrorSnackBar(exception.userMessage);
      case null:
        break;
    }
  }

  Future<void> _restoreSnapshots(List<TodoItem> snapshots) async {
    await widget.viewModel.restoreTodos.execute(snapshots);
    if (!mounted) {
      return;
    }
    final Result<List<TodoItem>>? result = widget.viewModel.restoreTodos.result;
    switch (result) {
      case Ok<List<TodoItem>>():
        announceForAccessibility(context, 'Tasks restored');
      case Error<List<TodoItem>>():
        final TodoException exception = TodoListViewModel.extractException(
          result,
        );
        _showErrorSnackBar(exception.userMessage);
      case null:
        break;
    }
  }

  Future<void> _handleResetCorruptedStorage() async {
    final bool confirmed = await showResetStorageDialog(context);
    if (!mounted || !confirmed) {
      return;
    }
    await widget.viewModel.resetCorruptedStorage.execute();
    if (!mounted) {
      return;
    }
    final Result<void>? result = widget.viewModel.resetCorruptedStorage.result;
    if (result is Error<void>) {
      _showErrorSnackBar(
        TodoListViewModel.extractException(result).userMessage,
      );
      return;
    }
    announceForAccessibility(context, 'Local data reset. Ready for new tasks.');
  }

  void _showUndoSnackBar({
    required String message,
    required VoidCallback onUndo,
  }) {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    if (messenger == null) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(label: 'Undo', onPressed: onUndo),
        ),
      );
  }

  void _showErrorSnackBar(String message) {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    if (messenger != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
    announceForAccessibility(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, Widget? _) {
        final double width = MediaQuery.sizeOf(context).width;
        if (width >= 840) {
          return _ExpandedTodoWorkspace(
            viewModel: widget.viewModel,
            selectedTodoId: widget.selectedTodoId,
            onNewTask: _openCreateModal,
            onSelectTodo: _handleSelectTodo,
            onFilterChanged: _handleFilterChange,
            onToggleTodo: _handleToggleTodo,
            onDeleteTodo: _handleDeleteTodo,
            onClearCompleted: _handleClearCompleted,
            onRetryLoad: () => widget.viewModel.loadTodos.execute(),
            onResetCorrupted: _handleResetCorruptedStorage,
            onClearSelection: widget.onClearSelection,
            onDetailDeleted: _handleDeletedSnapshot,
            onDetailDirtyChanged: (bool dirty) {
              _isDetailDirty = dirty;
            },
            onOpenWorkbench: widget.onOpenWorkbench,
          );
        }

        if (width >= 600) {
          return _MediumTodoWorkspace(
            viewModel: widget.viewModel,
            onNewTask: _openCreateModal,
            onSelectTodo: _handleSelectTodo,
            onFilterChanged: _handleFilterChange,
            onToggleTodo: _handleToggleTodo,
            onDeleteTodo: _handleDeleteTodo,
            onClearCompleted: _handleClearCompleted,
            onRetryLoad: () => widget.viewModel.loadTodos.execute(),
            onResetCorrupted: _handleResetCorruptedStorage,
            onOpenWorkbench: widget.onOpenWorkbench,
          );
        }

        return _CompactTodoWorkspace(
          viewModel: widget.viewModel,
          onNewTask: _openCreateModal,
          onSelectTodo: _handleSelectTodo,
          onFilterChanged: _handleFilterChange,
          onToggleTodo: _handleToggleTodo,
          onDeleteTodo: _handleDeleteTodo,
          onClearCompleted: _handleClearCompleted,
          onRetryLoad: () => widget.viewModel.loadTodos.execute(),
          onResetCorrupted: _handleResetCorruptedStorage,
          onOpenWorkbench: widget.onOpenWorkbench,
        );
      },
    );
  }
}

String _activeSummaryLabel(TodoListViewModel viewModel) {
  if (viewModel.totalCount == 0) {
    return 'No tasks yet';
  }
  final int active = viewModel.activeCount;
  if (active == 0) {
    return 'All caught up';
  }
  if (active == 1) {
    return '1 task remaining';
  }
  return '$active tasks remaining';
}

final class const _CompactTodoWorkspace({
  required final TodoListViewModel viewModel,
  required final VoidCallback onNewTask,
  required final ValueChanged<String> onSelectTodo,
  required final ValueChanged<TodoFilter> onFilterChanged,
  required final ValueChanged<TodoItem> onToggleTodo,
  required final ValueChanged<TodoItem> onDeleteTodo,
  required final VoidCallback onClearCompleted,
  required final VoidCallback onRetryLoad,
  required final VoidCallback onResetCorrupted,
  required final VoidCallback? onOpenWorkbench,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    final double scaledSample = MediaQuery.textScalerOf(context).scale(16);
    final bool collapseFab = width < 360 || scaledSample >= 24;
    final bool canCreate =
        !viewModel.isInitialLoading &&
        !viewModel.isStorageCorrupted &&
        viewModel.loadError == null;

    final Widget? fab;
    if (!canCreate) {
      fab = null;
    } else if (collapseFab) {
      fab = FloatingActionButton(
        tooltip: 'New task',
        onPressed: onNewTask,
        child: const Icon(Icons.add),
      );
    } else {
      fab = FloatingActionButton.extended(
        onPressed: onNewTask,
        icon: const Icon(Icons.add),
        label: const Text('New task'),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: const Text(AppEnv.displayName)),
        actions: <Widget>[
          if (onOpenWorkbench != null)
            IconButton(
              tooltip: 'Open Design System Workbench',
              onPressed: onOpenWorkbench,
              icon: const Icon(Icons.palette_outlined),
            ),
        ],
      ),
      floatingActionButton: fab,
      body: SafeArea(
        child: _TodoListScrollPane(
          viewModel: viewModel,
          showInlineFilterBar: true,
          selectedTodoId: null,
          horizontalPadding: AppDesignTokens.of(context).spaceMd,
          bottomPadding: 88,
          onNewTask: onNewTask,
          onSelectTodo: onSelectTodo,
          onFilterChanged: onFilterChanged,
          onToggleTodo: onToggleTodo,
          onDeleteTodo: onDeleteTodo,
          onClearCompleted: onClearCompleted,
          onRetryLoad: onRetryLoad,
          onResetCorrupted: onResetCorrupted,
        ),
      ),
    );
  }
}

final class const _MediumTodoWorkspace({
  required final TodoListViewModel viewModel,
  required final VoidCallback onNewTask,
  required final ValueChanged<String> onSelectTodo,
  required final ValueChanged<TodoFilter> onFilterChanged,
  required final ValueChanged<TodoItem> onToggleTodo,
  required final ValueChanged<TodoItem> onDeleteTodo,
  required final VoidCallback onClearCompleted,
  required final VoidCallback onRetryLoad,
  required final VoidCallback onResetCorrupted,
  required final VoidCallback? onOpenWorkbench,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final bool canCreate =
        !viewModel.isInitialLoading &&
        !viewModel.isStorageCorrupted &&
        viewModel.loadError == null;

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: <Widget>[
            _CompactFilterRail(
              selectedFilter: viewModel.filter,
              enabled:
                  !viewModel.isInitialLoading && !viewModel.isStorageCorrupted,
              canCreate: canCreate,
              onNewTask: onNewTask,
              onFilterChanged: onFilterChanged,
              onOpenWorkbench: onOpenWorkbench,
            ),
            VerticalDivider(width: 1, color: scheme.outlineVariant),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: _TodoListScrollPane(
                    viewModel: viewModel,
                    showInlineFilterBar: false,
                    showWorkspaceTitle: true,
                    selectedTodoId: null,
                    horizontalPadding: tokens.spaceLg,
                    bottomPadding: tokens.spaceLg,
                    onNewTask: onNewTask,
                    onSelectTodo: onSelectTodo,
                    onFilterChanged: onFilterChanged,
                    onToggleTodo: onToggleTodo,
                    onDeleteTodo: onDeleteTodo,
                    onClearCompleted: onClearCompleted,
                    onRetryLoad: onRetryLoad,
                    onResetCorrupted: onResetCorrupted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class const _ExpandedTodoWorkspace({
  required final TodoListViewModel viewModel,
  required final String? selectedTodoId,
  required final VoidCallback onNewTask,
  required final ValueChanged<String> onSelectTodo,
  required final ValueChanged<TodoFilter> onFilterChanged,
  required final ValueChanged<TodoItem> onToggleTodo,
  required final ValueChanged<TodoItem> onDeleteTodo,
  required final VoidCallback onClearCompleted,
  required final VoidCallback onRetryLoad,
  required final VoidCallback onResetCorrupted,
  required final VoidCallback onClearSelection,
  required final ValueChanged<TodoItem> onDetailDeleted,
  required final ValueChanged<bool> onDetailDirtyChanged,
  required final VoidCallback? onOpenWorkbench,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final bool canCreate =
        !viewModel.isInitialLoading &&
        !viewModel.isStorageCorrupted &&
        viewModel.loadError == null;

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: <Widget>[
            _ExtendedSidebar(
              viewModel: viewModel,
              canCreate: canCreate,
              onNewTask: onNewTask,
              onFilterChanged: onFilterChanged,
              onOpenWorkbench: onOpenWorkbench,
            ),
            VerticalDivider(width: 1, color: scheme.outlineVariant),
            Expanded(
              flex: 5,
              child: _TodoListScrollPane(
                viewModel: viewModel,
                showInlineFilterBar: false,
                showWorkspaceTitle: false,
                selectedTodoId: selectedTodoId,
                horizontalPadding: tokens.spaceMd,
                bottomPadding: tokens.spaceLg,
                onNewTask: onNewTask,
                onSelectTodo: onSelectTodo,
                onFilterChanged: onFilterChanged,
                onToggleTodo: onToggleTodo,
                onDeleteTodo: onDeleteTodo,
                onClearCompleted: onClearCompleted,
                onRetryLoad: onRetryLoad,
                onResetCorrupted: onResetCorrupted,
              ),
            ),
            VerticalDivider(width: 1, color: scheme.outlineVariant),
            Expanded(
              flex: 6,
              child: selectedTodoId != null
                  ? TodoDetailScreen(
                      key: ValueKey<String>(selectedTodoId!),
                      todoId: selectedTodoId!,
                      viewModel: viewModel,
                      embedded: true,
                      onBackToList: onClearSelection,
                      onTodoDeleted: onDetailDeleted,
                      onDirtyChanged: onDetailDirtyChanged,
                    )
                  : const _DetailSelectionPlaceholder(),
            ),
          ],
        ),
      ),
    );
  }
}

final class const _CompactFilterRail({
  required final TodoFilter selectedFilter,
  required final bool enabled,
  required final bool canCreate,
  required final VoidCallback onNewTask,
  required final ValueChanged<TodoFilter> onFilterChanged,
  required final VoidCallback? onOpenWorkbench,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Material(
      color: scheme.surfaceContainerLow,
      child: SizedBox(
        width: 84,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double minHeight = (constraints.maxHeight - 32).clamp(
              0.0,
              double.infinity,
            );
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceMd),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (canCreate)
                          FloatingActionButton(
                            heroTag: 'rail_new_task_fab',
                            tooltip: 'New task',
                            onPressed: onNewTask,
                            child: const Icon(Icons.add),
                          ),
                        SizedBox(height: tokens.spaceMd),
                        for (final TodoFilter filter in TodoFilter.values)
                          Padding(
                            padding: EdgeInsets.only(bottom: tokens.spaceXs),
                            child: _RailDestinationButton(
                              filter: filter,
                              selected: filter == selectedFilter,
                              enabled: enabled,
                              onTap: () => onFilterChanged(filter),
                            ),
                          ),
                      ],
                    ),
                    if (onOpenWorkbench != null)
                      IconButton(
                        tooltip: 'Open Design System Workbench',
                        onPressed: onOpenWorkbench,
                        icon: const Icon(Icons.palette_outlined),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

final class const _RailDestinationButton({
  required final TodoFilter filter,
  required final bool selected,
  required final bool enabled,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final IconData icon = _iconForFilter(filter);

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: selected,
      label: filter.label,
      child: Tooltip(
        message: filter.label,
        excludeFromSemantics: true,
        child: Material(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 64, minHeight: 56),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceXs,
                    vertical: tokens.spaceXs + 2,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        icon,
                        size: 20,
                        color: selected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        filter.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: selected
                              ? scheme.onPrimaryContainer
                              : scheme.onSurfaceVariant,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class const _ExtendedSidebar({
  required final TodoListViewModel viewModel,
  required final bool canCreate,
  required final VoidCallback onNewTask,
  required final ValueChanged<TodoFilter> onFilterChanged,
  required final VoidCallback? onOpenWorkbench,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Material(
      color: scheme.surfaceContainerLow,
      child: SizedBox(
        width: 232,
        child: SingleChildScrollView(
          padding: EdgeInsets.all(tokens.spaceMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        AppEnv.displayName,
                        style: textTheme.headlineSmall,
                      ),
                    ),
                  ),
                  if (onOpenWorkbench != null)
                    IconButton(
                      tooltip: 'Open Design System Workbench',
                      onPressed: onOpenWorkbench,
                      icon: const Icon(Icons.palette_outlined),
                    ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
              AppButton(
                label: 'New task',
                icon: Icons.add,
                expand: true,
                onPressed: canCreate ? onNewTask : null,
              ),
              SizedBox(height: tokens.spaceMd),
              for (final TodoFilter filter in TodoFilter.values)
                Padding(
                  padding: EdgeInsets.only(bottom: tokens.spaceXs),
                  child: _SidebarNavItem(
                    filter: filter,
                    count: switch (filter) {
                      TodoFilter.all => viewModel.totalCount,
                      TodoFilter.active => viewModel.activeCount,
                      TodoFilter.completed => viewModel.completedCount,
                    },
                    selected: viewModel.filter == filter,
                    enabled:
                        !viewModel.isInitialLoading &&
                        !viewModel.isStorageCorrupted,
                    onTap: () => onFilterChanged(filter),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class const _SidebarNavItem({
  required final TodoFilter filter,
  required final int count,
  required final bool selected,
  required final bool enabled,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: selected,
      label: '${filter.label} ($count)',
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.spaceSm + 4,
                  vertical: tokens.spaceSm,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      _iconForFilter(filter),
                      size: 20,
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                    SizedBox(width: tokens.spaceSm + 4),
                    Expanded(
                      child: Text(
                        filter.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge?.copyWith(
                          color: selected
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                    SizedBox(width: tokens.spaceSm),
                    AppStatusBadge(
                      label: '$count',
                      tone: selected
                          ? AppStatusTone.primary
                          : AppStatusTone.neutral,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

IconData _iconForFilter(TodoFilter filter) {
  return switch (filter) {
    TodoFilter.all => Icons.inbox_outlined,
    TodoFilter.active => Icons.radio_button_unchecked,
    TodoFilter.completed => Icons.check_circle_outline,
  };
}

final class const _TodoListScrollPane({
  required final TodoListViewModel viewModel,
  required final bool showInlineFilterBar,
  required final String? selectedTodoId,
  required final double horizontalPadding,
  required final double bottomPadding,
  required final VoidCallback onNewTask,
  required final ValueChanged<String> onSelectTodo,
  required final ValueChanged<TodoFilter> onFilterChanged,
  required final ValueChanged<TodoItem> onToggleTodo,
  required final ValueChanged<TodoItem> onDeleteTodo,
  required final VoidCallback onClearCompleted,
  required final VoidCallback onRetryLoad,
  required final VoidCallback onResetCorrupted,
  final bool showWorkspaceTitle = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final List<TodoItem> visibleTodos = viewModel.filteredTodos;

    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            tokens.spaceMd,
            horizontalPadding,
            tokens.spaceSm,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (showWorkspaceTitle) ...<Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      AppEnv.displayName,
                      style: textTheme.headlineSmall,
                    ),
                  ),
                  SizedBox(height: tokens.spaceXs),
                ],
                _SummaryHeaderRow(
                  summaryText: _activeSummaryLabel(viewModel),
                  completedCount: viewModel.completedCount,
                  enabled:
                      !viewModel.isInitialLoading &&
                      !viewModel.isStorageCorrupted,
                  onClearCompleted: onClearCompleted,
                ),
                if (showInlineFilterBar) ...<Widget>[
                  SizedBox(height: tokens.spaceSm + 4),
                  _FilterChipRow(
                    selectedFilter: viewModel.filter,
                    totalCount: viewModel.totalCount,
                    activeCount: viewModel.activeCount,
                    completedCount: viewModel.completedCount,
                    enabled:
                        !viewModel.isInitialLoading &&
                        !viewModel.isStorageCorrupted,
                    onFilterChanged: onFilterChanged,
                  ),
                ],
              ],
            ),
          ),
        ),
        if (viewModel.isInitialLoading)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              tokens.spaceSm,
              horizontalPadding,
              bottomPadding,
            ),
            sliver: const _LoadingSkeletonSliver(),
          )
        else if (viewModel.isStorageCorrupted)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              tokens.spaceMd,
              horizontalPadding,
              bottomPadding,
            ),
            sliver: SliverToBoxAdapter(
              child: TodoCorruptedRecoveryCard(
                onRetry: onRetryLoad,
                onResetRequested: onResetCorrupted,
                isBusy:
                    viewModel.loadTodos.running ||
                    viewModel.resetCorruptedStorage.running,
              ),
            ),
          )
        else if (viewModel.loadError != null && viewModel.totalCount == 0)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              tokens.spaceMd,
              horizontalPadding,
              bottomPadding,
            ),
            sliver: SliverToBoxAdapter(
              child: TodoStorageErrorCard(
                message: viewModel.loadError!.userMessage,
                onRetry: onRetryLoad,
                isBusy: viewModel.loadTodos.running,
              ),
            ),
          )
        else if (viewModel.totalCount == 0)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              tokens.spaceLg,
              horizontalPadding,
              bottomPadding,
            ),
            sliver: SliverToBoxAdapter(
              child: _FirstRunEmptyState(onAddFirstTask: onNewTask),
            ),
          )
        else if (visibleTodos.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              tokens.spaceLg,
              horizontalPadding,
              bottomPadding,
            ),
            sliver: SliverToBoxAdapter(
              child: _FilteredEmptyState(
                filter: viewModel.filter,
                onShowAll: () => onFilterChanged(TodoFilter.all),
                onShowActive: () => onFilterChanged(TodoFilter.active),
                onNewTask: onNewTask,
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              tokens.spaceSm,
              horizontalPadding,
              bottomPadding,
            ),
            sliver: SliverList.separated(
              itemCount: visibleTodos.length,
              separatorBuilder: (BuildContext _, int _) =>
                  const SizedBox(height: 12),
              itemBuilder: (BuildContext context, int index) {
                final TodoItem item = visibleTodos[index];
                return _TodoItemCard(
                  key: ValueKey<String>(item.id),
                  item: item,
                  isSelected: item.id == selectedTodoId,
                  onToggle: () => onToggleTodo(item),
                  onOpenDetail: () => onSelectTodo(item.id),
                  onDelete: () => onDeleteTodo(item),
                );
              },
            ),
          ),
      ],
    );
  }
}

final class const _SummaryHeaderRow({
  required final String summaryText,
  required final int completedCount,
  required final bool enabled,
  required final VoidCallback onClearCompleted,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: tokens.spaceSm,
      runSpacing: tokens.spaceXs,
      children: <Widget>[
        Text(summaryText, style: textTheme.bodySmall),
        if (completedCount > 0)
          TextButton(
            onPressed: enabled ? onClearCompleted : null,
            child: const Text('Clear completed'),
          ),
      ],
    );
  }
}

final class const _FilterChipRow({
  required final TodoFilter selectedFilter,
  required final int totalCount,
  required final int activeCount,
  required final int completedCount,
  required final bool enabled,
  required final ValueChanged<TodoFilter> onFilterChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Wrap(
      spacing: tokens.spaceSm,
      runSpacing: tokens.spaceSm,
      children: <Widget>[
        for (final TodoFilter filter in TodoFilter.values)
          ChoiceChip(
            label: Text(
              '${filter.label} (${switch (filter) {
                TodoFilter.all => totalCount,
                TodoFilter.active => activeCount,
                TodoFilter.completed => completedCount,
              }})',
            ),
            selected: filter == selectedFilter,
            onSelected: enabled
                ? (bool isSelected) {
                    if (isSelected) {
                      onFilterChanged(filter);
                    }
                  }
                : null,
          ),
      ],
    );
  }
}

final class const _TodoItemCard({
  required final TodoItem item,
  required final bool isSelected,
  required final VoidCallback onToggle,
  required final VoidCallback onOpenDetail,
  required final VoidCallback onDelete,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final Duration motion = tokens.resolveMotion(context, tokens.motionFast);

    final String notesPreview = item.notes.isEmpty
        ? ''
        : TodoFormatting.formatNotesPreview(item.notes);
    final String checkboxLabel = item.isCompleted
        ? "Mark '${item.title}' as active"
        : "Mark '${item.title}' as complete";
    final String bodyLabel =
        '${item.title}. ${item.isCompleted ? 'Completed' : 'Active'}.'
        '${notesPreview.isNotEmpty ? ' $notesPreview.' : ''} Open details';

    final Color cardBackground;
    if (isSelected) {
      cardBackground = scheme.primaryContainer;
    } else if (item.isCompleted) {
      cardBackground = scheme.surfaceContainerLow;
    } else {
      cardBackground = scheme.surfaceContainerLowest;
    }

    final Color titleColor;
    if (isSelected) {
      titleColor = scheme.onPrimaryContainer;
    } else if (item.isCompleted) {
      titleColor = scheme.onSurfaceVariant;
    } else {
      titleColor = scheme.onSurface;
    }

    return AppCard(
      isSelected: isSelected,
      padding: EdgeInsets.zero,
      backgroundColor: cardBackground,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (isSelected)
            ExcludeSemantics(
              child: Container(
                width: 4,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.horizontal(
                    right: Radius.circular(tokens.radiusPill),
                  ),
                ),
              ),
            ),
          Semantics(
            container: true,
            button: true,
            checked: item.isCompleted,
            label: checkboxLabel,
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              child: ExcludeSemantics(
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: AnimatedContainer(
                      duration: motion,
                      curve: tokens.motionCurve,
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: item.isCompleted
                            ? scheme.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(
                          (tokens.radiusSm * 0.6).clamp(4.0, 8.0),
                        ),
                        border: Border.all(
                          color: item.isCompleted
                              ? scheme.primary
                              : scheme.outline,
                          width: 1.75,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: item.isCompleted
                          ? Icon(Icons.check, size: 15, color: scheme.onPrimary)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Semantics(
              container: true,
              button: true,
              selected: isSelected,
              label: bodyLabel,
              child: InkWell(
                onTap: onOpenDetail,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                child: ExcludeSemantics(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: tokens.spaceSm + 4,
                        horizontal: tokens.spaceXs,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyLarge?.copyWith(
                              color: titleColor,
                              decoration: item.isCompleted
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                          if (notesPreview.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              notesPreview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: isSelected
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Semantics(
            container: true,
            button: true,
            label: "Delete '${item.title}'",
            child: Tooltip(
              message: 'Delete task',
              excludeFromSemantics: true,
              child: InkWell(
                onTap: onDelete,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                child: ExcludeSemantics(
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: isSelected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class const _LoadingSkeletonSliver() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return SliverList.separated(
      itemCount: 4,
      separatorBuilder: (BuildContext _, int _) => const SizedBox(height: 12),
      itemBuilder: (BuildContext context, int index) {
        return ExcludeSemantics(
          child: AppCard(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceMd,
              vertical: tokens.spaceMd,
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(tokens.radiusSm / 2),
                  ),
                ),
                SizedBox(width: tokens.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        height: 14,
                        width: index.isEven ? 180 : 140,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(tokens.radiusSm),
                        ),
                      ),
                      SizedBox(height: tokens.spaceSm),
                      Container(
                        height: 10,
                        width: index.isEven ? 120 : 96,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(tokens.radiusSm),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final class const _FirstRunEmptyState({
  required final VoidCallback onAddFirstTask,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: AppCard(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExcludeSemantics(
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(tokens.radiusLg),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.checklist_rounded,
                    size: 30,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              SizedBox(height: tokens.spaceMd),
              Semantics(
                header: true,
                child: Text(
                  'Plan your day with ease',
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium,
                ),
              ),
              SizedBox(height: tokens.spaceSm),
              Text(
                'Capture tasks as they come to mind and check them off at your '
                'own pace.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: tokens.spaceLg),
              AppButton(
                label: 'Add your first task',
                icon: Icons.add,
                onPressed: onAddFirstTask,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class const _FilteredEmptyState({
  required final TodoFilter filter,
  required final VoidCallback onShowAll,
  required final VoidCallback onShowActive,
  required final VoidCallback onNewTask,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final bool isActiveEmpty = filter == TodoFilter.active;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: AppCard(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExcludeSemantics(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(tokens.radiusLg),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    isActiveEmpty
                        ? Icons.check_circle_outline
                        : Icons.task_alt_outlined,
                    size: 28,
                    color: isActiveEmpty ? scheme.primary : scheme.secondary,
                  ),
                ),
              ),
              SizedBox(height: tokens.spaceMd),
              Semantics(
                header: true,
                child: Text(
                  isActiveEmpty ? 'All caught up' : 'No completed tasks yet',
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium,
                ),
              ),
              SizedBox(height: tokens.spaceSm),
              Text(
                isActiveEmpty
                    ? 'Everything on your active list is finished.'
                    : 'Tasks you check off will appear here.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: tokens.spaceLg),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: <Widget>[
                  if (isActiveEmpty) ...<Widget>[
                    AppButton(
                      label: 'Show all tasks',
                      variant: AppButtonVariant.outline,
                      onPressed: onShowAll,
                    ),
                    AppButton(
                      label: 'New task',
                      icon: Icons.add,
                      onPressed: onNewTask,
                    ),
                  ] else
                    AppButton(
                      label: 'View active tasks',
                      variant: AppButtonVariant.secondary,
                      onPressed: onShowActive,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class const _DetailSelectionPlaceholder() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(tokens.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExcludeSemantics(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(tokens.radiusLg),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.description_outlined,
                  size: 28,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            SizedBox(height: tokens.spaceMd),
            Text(
              'Select a task to view or edit details',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
