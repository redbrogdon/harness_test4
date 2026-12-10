import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/todo_error.dart';
import '../../../domain/models/todo_item.dart';
import '../../../domain/models/todo_validator.dart';
import '../../../utils/modal_safety.dart';
import '../../../utils/result.dart';
import '../../core/themes/design_tokens.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/app_text_field.dart';
import '../view_models/todo_list_view_model.dart';
import 'todo_date_format.dart';
import 'todo_dialogs.dart';

/// Opens the responsive Create Task modal (`showModalBottomSheet` on `<600px`,
/// centered `Dialog` on `>=600px`) and returns the newly created [TodoItem] or
/// `null` if dismissed.
Future<TodoItem?> showCreateTodoModal(
  BuildContext context, {
  required TodoListViewModel viewModel,
}) async {
  if (!canOpenModalFrom(context)) {
    return null;
  }

  final double width = MediaQuery.sizeOf(context).width;
  if (width < 600) {
    return showModalBottomSheet<TodoItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) {
        return _CreateTodoModalBody(viewModel: viewModel, isBottomSheet: true);
      },
    );
  }

  return showDialog<TodoItem>(
    context: context,
    builder: (BuildContext dialogContext) {
      final AppDesignTokens tokens = AppDesignTokens.of(dialogContext);
      return Dialog(
        insetPadding: EdgeInsets.all(tokens.spaceMd),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: _CreateTodoModalBody(
            viewModel: viewModel,
            isBottomSheet: false,
          ),
        ),
      );
    },
  );
}

final class _CreateTodoModalBody extends StatefulWidget {
  const _CreateTodoModalBody({
    required this.viewModel,
    required this.isBottomSheet,
  });

  final TodoListViewModel viewModel;
  final bool isBottomSheet;

  @override
  State<_CreateTodoModalBody> createState() => _CreateTodoModalBodyState();
}

class _CreateTodoModalBodyState extends State<_CreateTodoModalBody> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final FocusNode _titleFocusNode = FocusNode();

  String? _titleError;
  String? _notesError;
  String? _bannerError;
  bool _isSubmitting = false;

  bool get _isDirty =>
      _titleController.text.trim().isNotEmpty ||
      _notesController.text.trim().isNotEmpty;

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _titleFocusNode.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) {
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
      _titleError = null;
      _notesError = null;
      _bannerError = null;
      _isSubmitting = true;
    });

    await widget.viewModel.createTodo.execute((
      title: _titleController.text,
      notes: _notesController.text,
    ));

    if (!mounted) {
      return;
    }

    final Result<TodoItem>? result = widget.viewModel.createTodo.result;
    switch (result) {
      case Ok<TodoItem>(value: final TodoItem created):
        setState(() {
          _isSubmitting = false;
        });
        popOwnModalRoute<TodoItem>(context, created);
      case Error<TodoItem>():
        final TodoException exception = TodoListViewModel.extractException(
          result,
        );
        setState(() {
          _isSubmitting = false;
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
          _isSubmitting = false;
        });
    }
  }

  Future<void> _requestClose() async {
    if (_isSubmitting) {
      return;
    }
    if (!_isDirty) {
      popOwnModalRoute<TodoItem>(context);
      return;
    }
    final bool discard = await showDiscardChangesDialog(
      context,
      title: 'Discard draft?',
      body: 'Your task draft will be lost if you close now.',
    );
    if (!mounted || !discard) {
      return;
    }
    popOwnModalRoute<TodoItem>(context);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final double keyboardInset = widget.isBottomSheet
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0;

    final int titleLength = _titleController.text.length;
    final int notesLength = _notesController.text.length;
    final String? titleCounter =
        titleLength >= TodoValidator.titleCounterThreshold
        ? '$titleLength/${TodoValidator.maxTitleLength}'
        : null;
    final String? notesCounter =
        notesLength >= TodoValidator.notesCounterThreshold
        ? '$notesLength/2,000'
        : null;

    return PopScope<TodoItem>(
      canPop: !_isDirty && !_isSubmitting,
      onPopInvokedWithResult: (bool didPop, TodoItem? _) async {
        if (didPop) {
          return;
        }
        await _requestClose();
      },
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          widget.isBottomSheet ? tokens.spaceMd : tokens.spaceLg,
          tokens.spaceLg,
          tokens.spaceLg + keyboardInset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (widget.isBottomSheet) ...<Widget>[
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(tokens.radiusPill),
                    ),
                  ),
                ),
              ),
              SizedBox(height: tokens.spaceMd),
            ],
            Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('New task', style: textTheme.titleMedium),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: _isSubmitting ? null : _requestClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (_bannerError != null) ...<Widget>[
              SizedBox(height: tokens.spaceSm),
              TodoInlineErrorBanner(
                message: _bannerError!,
                onDismiss: () {
                  setState(() {
                    _bannerError = null;
                  });
                },
              ),
            ],
            SizedBox(height: tokens.spaceMd),
            AppTextField(
              label: 'Title',
              hintText: 'What needs to be done?',
              controller: _titleController,
              focusNode: _titleFocusNode,
              autofocus: true,
              enabled: !_isSubmitting,
              helperText: titleCounter,
              errorText: _titleError,
              textInputAction: TextInputAction.done,
              inputFormatters: const <TextInputFormatter>[
                SingleLineTitleFormatter(),
              ],
              onChanged: (_) {
                setState(() {
                  if (_titleError != null) {
                    _titleError = null;
                  }
                });
              },
              onSubmitted: (_) => _handleSubmit(),
            ),
            SizedBox(height: tokens.spaceMd),
            AppTextField(
              label: 'Notes',
              hintText: 'Add details or notes (optional)',
              controller: _notesController,
              enabled: !_isSubmitting,
              minLines: 3,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              helperText: notesCounter,
              errorText: _notesError,
              onChanged: (_) {
                setState(() {
                  if (_notesError != null) {
                    _notesError = null;
                  }
                });
              },
            ),
            SizedBox(height: tokens.spaceLg),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceSm,
              children: <Widget>[
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.outline,
                  onPressed: _isSubmitting ? null : _requestClose,
                ),
                AppButton(
                  label: 'Add task',
                  icon: Icons.add,
                  variant: AppButtonVariant.primary,
                  isLoading: _isSubmitting,
                  onPressed: _handleSubmit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
