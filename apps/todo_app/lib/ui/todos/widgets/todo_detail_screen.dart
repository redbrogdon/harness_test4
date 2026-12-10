import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/todo_error.dart';
import '../../../domain/models/todo_item.dart';
import '../../../domain/models/todo_validator.dart';
import '../../../utils/result.dart';
import '../../core/themes/design_tokens.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/app_card.dart';
import '../../core/ui/app_status_badge.dart';
import '../../core/ui/app_text_field.dart';
import '../view_models/todo_list_view_model.dart';
import 'todo_date_format.dart';
import 'todo_dialogs.dart';

/// Task detail and editing screen bound to `/todos/:todoId`.
///
/// Renders either as a full pushed route (`embedded: false`) on Compact/Medium
/// viewports or as the right-hand inspector pane (`embedded: true`) on Expanded
/// viewports (`>= 840px`). Synchronizes form fields whenever [todoId] changes.
final class TodoDetailScreen extends StatefulWidget {
  /// Creates a [TodoDetailScreen] for [todoId].
  const TodoDetailScreen({
    required this.todoId,
    required this.viewModel,
    required this.onBackToList,
    this.embedded = false,
    this.onTodoDeleted,
    this.onDirtyChanged,
    super.key,
  });

  /// Validated identifier of the task to inspect and edit.
  final String todoId;

  /// Root observable ViewModel backing task mutations and state.
  final TodoListViewModel viewModel;

  /// Semantic callback returning cleanly to the task list (`/`).
  final VoidCallback onBackToList;

  /// Whether this widget is embedded inside the Expanded master-detail split.
  final bool embedded;

  /// Optional callback invoked with the deleted snapshot so a host scaffold
  /// can display a non-blocking Undo snackbar.
  final ValueChanged<TodoItem>? onTodoDeleted;

  /// Optional callback notifying an Expanded host whenever unsaved dirty state
  /// changes.
  final ValueChanged<bool>? onDirtyChanged;

  @override
  State<TodoDetailScreen> createState() => _TodoDetailScreenState();
}

class _TodoDetailScreenState extends State<TodoDetailScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  String? _syncedId;
  String _baselineTitle = '';
  String _baselineNotes = '';
  String? _titleError;
  String? _notesError;
  String? _bannerError;
  bool _isDirty = false;
  bool _isSaving = false;
  bool _isDeleting = false;
  bool _isToggling = false;
  bool _showSavedConfirmation = false;

  bool get _isBusy => _isSaving || _isDeleting || _isToggling;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onViewModelChanged);
    _syncFromViewModel(forceReset: true);
  }

  @override
  void didUpdateWidget(TodoDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_onViewModelChanged);
      widget.viewModel.addListener(_onViewModelChanged);
    }
    if (oldWidget.todoId != widget.todoId ||
        oldWidget.viewModel != widget.viewModel) {
      _syncFromViewModel(forceReset: true);
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onViewModelChanged);
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onViewModelChanged() {
    if (!mounted) {
      return;
    }
    _syncFromViewModel(forceReset: false);
    setState(() {});
  }

  void _syncFromViewModel({required bool forceReset}) {
    final TodoItem? item = widget.viewModel.todoById(widget.todoId);
    if (item == null) {
      if (forceReset) {
        _syncedId = null;
        _baselineTitle = '';
        _baselineNotes = '';
        _titleController.clear();
        _notesController.clear();
        _titleError = null;
        _notesError = null;
        _bannerError = null;
        _showSavedConfirmation = false;
        _setDirty(isDirty: false);
      }
      return;
    }

    final bool switchingTask = _syncedId != item.id;
    if (forceReset || switchingTask || !_isDirty) {
      _syncedId = item.id;
      _baselineTitle = item.title;
      _baselineNotes = item.notes;
      if (_titleController.text != item.title) {
        _titleController.text = item.title;
      }
      if (_notesController.text != item.notes) {
        _notesController.text = item.notes;
      }
      if (forceReset || switchingTask) {
        _titleError = null;
        _notesError = null;
        _bannerError = null;
        _showSavedConfirmation = false;
      }
      _setDirty(isDirty: false);
    }
  }

  void _setDirty({required bool isDirty}) {
    if (_isDirty == isDirty) {
      return;
    }
    _isDirty = isDirty;
    widget.onDirtyChanged?.call(isDirty);
  }

  void _recomputeDirty() {
    final bool nextDirty =
        _titleController.text != _baselineTitle ||
        _notesController.text != _baselineNotes;
    setState(() {
      _showSavedConfirmation = false;
      if (_titleError != null) {
        _titleError = null;
      }
      if (_notesError != null) {
        _notesError = null;
      }
    });
    _setDirty(isDirty: nextDirty);
  }

  Future<void> _handleToggleCompletion() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isToggling = true;
      _bannerError = null;
    });

    await widget.viewModel.toggleTodo.execute(widget.todoId);
    if (!mounted) {
      return;
    }

    final Result<TodoItem>? result = widget.viewModel.toggleTodo.result;
    setState(() {
      _isToggling = false;
    });
    switch (result) {
      case Ok<TodoItem>(value: final TodoItem toggled):
        announceForAccessibility(
          context,
          toggled.isCompleted ? 'Task marked complete' : 'Task marked active',
        );
      case Error<TodoItem>():
        final TodoException exception = TodoListViewModel.extractException(
          result,
        );
        setState(() {
          _bannerError = exception.userMessage;
        });
        announceForAccessibility(context, exception.userMessage);
      case null:
        break;
    }
  }

  Future<void> _handleSave() async {
    if (_isBusy || !_isDirty) {
      return;
    }

    String? titleError;
    String? notesError;
    try {
      TodoValidator.validateTitle(_titleController.text, isFromStorage: false);
    } on TodoException catch (exception) {
      titleError = exception.userMessage;
    }
    try {
      TodoValidator.validateNotes(_notesController.text);
    } on TodoException catch (exception) {
      notesError = exception.userMessage;
    }

    if (titleError != null || notesError != null) {
      setState(() {
        _titleError = titleError;
        _notesError = notesError;
        _bannerError = null;
      });
      announceForAccessibility(context, titleError ?? notesError!);
      return;
    }

    setState(() {
      _isSaving = true;
      _titleError = null;
      _notesError = null;
      _bannerError = null;
    });

    await widget.viewModel.updateTodo.execute((
      id: widget.todoId,
      title: _titleController.text,
      notes: _notesController.text,
    ));

    if (!mounted) {
      return;
    }

    final Result<TodoItem>? result = widget.viewModel.updateTodo.result;
    switch (result) {
      case Ok<TodoItem>(value: final TodoItem updated):
        _baselineTitle = updated.title;
        _baselineNotes = updated.notes;
        _titleController.text = updated.title;
        _notesController.text = updated.notes;
        _setDirty(isDirty: false);
        setState(() {
          _isSaving = false;
          _showSavedConfirmation = widget.embedded;
        });
        announceForAccessibility(context, 'Changes saved');
        if (!widget.embedded) {
          widget.onBackToList();
        }
      case Error<TodoItem>():
        final TodoException exception = TodoListViewModel.extractException(
          result,
        );
        setState(() {
          _isSaving = false;
          if (exception.code == TodoErrorCode.validationFailed) {
            if (exception.userMessage == TodoErrorMessages.invalidNotes) {
              _notesError = exception.userMessage;
            } else {
              _titleError = exception.userMessage;
            }
          } else {
            _bannerError = exception.userMessage;
          }
        });
        announceForAccessibility(context, exception.userMessage);
      case null:
        setState(() {
          _isSaving = false;
        });
    }
  }

  Future<void> _handleDelete() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isDeleting = true;
      _bannerError = null;
    });

    await widget.viewModel.deleteTodo.execute(widget.todoId);
    if (!mounted) {
      return;
    }

    final Result<TodoItem>? result = widget.viewModel.deleteTodo.result;
    switch (result) {
      case Ok<TodoItem>(value: final TodoItem removed):
        _setDirty(isDirty: false);
        setState(() {
          _isDeleting = false;
        });
        widget.onTodoDeleted?.call(removed);
        widget.onBackToList();
      case Error<TodoItem>():
        final TodoException exception = TodoListViewModel.extractException(
          result,
        );
        setState(() {
          _isDeleting = false;
          _bannerError = exception.userMessage;
        });
        announceForAccessibility(context, exception.userMessage);
      case null:
        setState(() {
          _isDeleting = false;
        });
    }
  }

  Future<void> _handleBackRequest() async {
    if (_isBusy) {
      return;
    }
    if (!_isDirty) {
      widget.onBackToList();
      return;
    }
    final bool discard = await showDiscardChangesDialog(context);
    if (!mounted || !discard) {
      return;
    }
    _setDirty(isDirty: false);
    widget.onBackToList();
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
      final TodoException exception = TodoListViewModel.extractException(
        result,
      );
      setState(() {
        _bannerError = exception.userMessage;
      });
      announceForAccessibility(context, exception.userMessage);
      return;
    }
    widget.onBackToList();
  }

  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final TodoItem? item = widget.viewModel.todoById(widget.todoId);

    final Widget bodyContent = _DetailContentBody(
      viewModel: widget.viewModel,
      item: item,
      embedded: widget.embedded,
      titleController: _titleController,
      notesController: _notesController,
      titleError: _titleError,
      notesError: _notesError,
      bannerError: _bannerError,
      isDirty: _isDirty,
      isSaving: _isSaving,
      isDeleting: _isDeleting,
      isToggling: _isToggling,
      onFieldChanged: _recomputeDirty,
      onToggleCompletion: _handleToggleCompletion,
      onSave: _handleSave,
      onDelete: _handleDelete,
      onDismissBanner: () {
        setState(() {
          _bannerError = null;
        });
      },
      onRetryLoad: () => widget.viewModel.loadTodos.execute(),
      onResetCorrupted: _handleResetCorruptedStorage,
      onBackToTasks: _handleBackRequest,
    );

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _EmbeddedDetailHeader(
            showSavedConfirmation: _showSavedConfirmation,
            onClose: _handleBackRequest,
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(tokens.spaceLg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: bodyContent,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) async {
        if (didPop) {
          return;
        }
        await _handleBackRequest();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back to tasks',
            onPressed: _handleBackRequest,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Semantics(header: true, child: const Text('Task details')),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(tokens.spaceMd),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: bodyContent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class const _EmbeddedDetailHeader({
  required final bool showSavedConfirmation,
  required final VoidCallback onClose,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceLg,
        vertical: tokens.spaceSm + 4,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text('Task details', style: textTheme.titleMedium),
            ),
          ),
          if (showSavedConfirmation) ...<Widget>[
            const AppStatusBadge(
              label: 'Saved',
              tone: AppStatusTone.success,
              icon: Icons.check,
            ),
            SizedBox(width: tokens.spaceSm),
          ],
          IconButton(
            tooltip: 'Close task details',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

final class const _DetailContentBody({
  required final TodoListViewModel viewModel,
  required final TodoItem? item,
  required final bool embedded,
  required final TextEditingController titleController,
  required final TextEditingController notesController,
  required final String? titleError,
  required final String? notesError,
  required final String? bannerError,
  required final bool isDirty,
  required final bool isSaving,
  required final bool isDeleting,
  required final bool isToggling,
  required final VoidCallback onFieldChanged,
  required final VoidCallback onToggleCompletion,
  required final VoidCallback onSave,
  required final VoidCallback onDelete,
  required final VoidCallback onDismissBanner,
  required final VoidCallback onRetryLoad,
  required final VoidCallback onResetCorrupted,
  required final VoidCallback onBackToTasks,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (viewModel.isInitialLoading) {
      return const _DetailSkeletonCard();
    }

    if (viewModel.isStorageCorrupted) {
      return TodoCorruptedRecoveryCard(
        onRetry: onRetryLoad,
        onResetRequested: onResetCorrupted,
        onBackToTasks: embedded ? null : onBackToTasks,
        isBusy:
            viewModel.loadTodos.running ||
            viewModel.resetCorruptedStorage.running,
      );
    }

    final TodoItem? currentItem = item;
    if (currentItem == null && viewModel.loadError != null) {
      return TodoStorageErrorCard(
        message: viewModel.loadError!.userMessage,
        onRetry: onRetryLoad,
        isBusy: viewModel.loadTodos.running,
      );
    }

    if (currentItem == null) {
      return _DetailNotFoundCard(onBackToTasks: onBackToTasks);
    }

    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final bool inputsEnabled = !isSaving && !isDeleting;
    final int titleLength = titleController.text.length;
    final int notesLength = notesController.text.length;
    final String? titleCounter =
        titleLength >= TodoValidator.titleCounterThreshold
        ? '$titleLength/${TodoValidator.maxTitleLength}'
        : null;
    final String? notesCounter =
        notesLength >= TodoValidator.notesCounterThreshold
        ? '$notesLength/2,000'
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (bannerError != null) ...<Widget>[
          TodoInlineErrorBanner(
            message: bannerError!,
            onDismiss: onDismissBanner,
          ),
          SizedBox(height: tokens.spaceMd),
        ],
        _CompletionToggleCard(
          item: currentItem,
          isBusy: isToggling || isDeleting,
          onToggle: onToggleCompletion,
        ),
        SizedBox(height: tokens.spaceMd),
        AppCard(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppTextField(
                label: 'Title',
                hintText: 'What needs to be done?',
                controller: titleController,
                enabled: inputsEnabled,
                helperText: titleCounter,
                errorText: titleError,
                textInputAction: TextInputAction.done,
                inputFormatters: const <TextInputFormatter>[
                  SingleLineTitleFormatter(),
                ],
                onChanged: (_) => onFieldChanged(),
                onSubmitted: (_) {
                  if (isDirty) {
                    onSave();
                  }
                },
              ),
              SizedBox(height: tokens.spaceMd),
              AppTextField(
                label: 'Notes',
                hintText: 'Add notes...',
                controller: notesController,
                enabled: inputsEnabled,
                minLines: 4,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                helperText: notesCounter,
                errorText: notesError,
                onChanged: (_) => onFieldChanged(),
              ),
              SizedBox(height: tokens.spaceMd),
              _TaskMetadataRow(item: currentItem),
              SizedBox(height: tokens.spaceLg),
              Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  AppButton(
                    label: 'Save changes',
                    icon: Icons.check,
                    variant: AppButtonVariant.primary,
                    isLoading: isSaving,
                    onPressed: isDirty && !isDeleting ? onSave : null,
                  ),
                  AppButton(
                    label: 'Delete task',
                    icon: Icons.delete_outline,
                    variant: AppButtonVariant.destructive,
                    isLoading: isDeleting,
                    onPressed: isSaving ? null : onDelete,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class const _CompletionToggleCard({
  required final TodoItem item,
  required final bool isBusy,
  required final VoidCallback onToggle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final Duration animDuration = tokens.resolveMotion(
      context,
      tokens.motionFast,
    );
    final String? completedLabel = item.completedAt != null
        ? 'Completed ${TodoFormatting.formatLocalTimestamp(item.completedAt!)}'
        : null;
    final String baseLabel = item.isCompleted
        ? "Mark '${item.title}' as active"
        : "Mark '${item.title}' as complete";
    final String semanticLabel = completedLabel != null
        ? '$baseLabel. $completedLabel'
        : baseLabel;

    return Semantics(
      container: true,
      button: true,
      enabled: !isBusy,
      checked: item.isCompleted,
      label: semanticLabel,
      child: AppCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: isBusy ? null : onToggle,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          child: ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.spaceMd,
                vertical: tokens.spaceSm + 4,
              ),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: AnimatedContainer(
                        duration: animDuration,
                        curve: tokens.motionCurve,
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: item.isCompleted
                              ? scheme.primary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(tokens.radiusSm),
                          border: Border.all(
                            color: item.isCompleted
                                ? scheme.primary
                                : scheme.outline,
                            width: 1.75,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: item.isCompleted
                            ? Icon(
                                Icons.check,
                                size: 16,
                                color: scheme.onPrimary,
                              )
                            : null,
                      ),
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Wrap(
                          spacing: tokens.spaceSm,
                          runSpacing: tokens.spaceXs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            AppStatusBadge(
                              label: item.isCompleted ? 'Completed' : 'Active',
                              tone: item.isCompleted
                                  ? AppStatusTone.success
                                  : AppStatusTone.primary,
                              icon: item.isCompleted
                                  ? Icons.check_circle_outline
                                  : Icons.radio_button_unchecked,
                            ),
                            Text(
                              item.isCompleted
                                  ? 'Tap to reopen'
                                  : 'Tap to complete',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                        if (completedLabel != null) ...<Widget>[
                          SizedBox(height: tokens.spaceXs),
                          Text(completedLabel, style: textTheme.bodySmall),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class const _TaskMetadataRow({required final TodoItem item})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Wrap(
      spacing: tokens.spaceMd,
      runSpacing: tokens.spaceXs,
      children: <Widget>[
        Text(
          'Created ${TodoFormatting.formatLocalTimestamp(item.createdAt)}',
          style: textTheme.bodySmall,
        ),
        Text(
          'Updated ${TodoFormatting.formatLocalTimestamp(item.updatedAt)}',
          style: textTheme.bodySmall,
        ),
      ],
    );
  }
}

final class const _DetailSkeletonCard() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return ExcludeSemantics(
      child: AppCard(
        padding: EdgeInsets.all(tokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
              ),
            ),
            SizedBox(height: tokens.spaceMd),
            Container(
              height: 112,
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
              ),
            ),
            SizedBox(height: tokens.spaceMd),
            Container(
              height: 16,
              width: 180,
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class const _DetailNotFoundCard({
  required final VoidCallback onBackToTasks,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return AppCard(
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              Icons.explore_outlined,
              size: 36,
              color: scheme.secondary,
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          Semantics(
            header: true,
            child: Text(
              'Task not found',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium,
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          Text(
            TodoErrorMessages.notFound,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: tokens.spaceLg),
          AppButton(
            label: 'Back to tasks',
            icon: Icons.arrow_back,
            onPressed: onBackToTasks,
          ),
        ],
      ),
    );
  }
}
