import 'dart:ui' show FlutterView;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/todo_error.dart';
import '../../../utils/modal_safety.dart';
import '../../core/themes/design_tokens.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/app_card.dart';

/// Sends a polite screen-reader announcement via [SemanticsService] without
/// relying on zero-sized live-region widgets.
void announceForAccessibility(BuildContext context, String message) {
  final FlutterView? view = View.maybeOf(context);
  if (view == null) {
    return;
  }
  final TextDirection direction = Directionality.of(context);
  SemanticsService.sendAnnouncement(view, message, direction);
}

/// Presents a confirmation dialog before clearing [count] completed tasks.
Future<bool> showClearCompletedDialog(
  BuildContext context, {
  required int count,
}) async {
  if (!canOpenModalFrom(context)) {
    return false;
  }
  final String noun = count == 1 ? 'task' : 'tasks';
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return _ConfirmActionDialog(
        title: 'Clear $count completed $noun?',
        body:
            'Completed tasks will be removed from your list. You can undo '
            'right after.',
        cancelLabel: 'Cancel',
        confirmLabel: 'Clear',
        destructive: true,
      );
    },
  );
  return confirmed ?? false;
}

/// Presents an explicit confirmation dialog before quarantining and resetting
/// unreadable local storage.
Future<bool> showResetStorageDialog(BuildContext context) async {
  if (!canOpenModalFrom(context)) {
    return false;
  }
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return const _ConfirmActionDialog(
        title: 'Reset local data?',
        body:
            'Your unreadable data will be backed up safely on this device and '
            'replaced with a fresh empty task list.',
        cancelLabel: 'Cancel',
        confirmLabel: 'Reset data',
        destructive: true,
      );
    },
  );
  return confirmed ?? false;
}

/// Presents a confirmation dialog protecting unsaved form edits or drafts.
Future<bool> showDiscardChangesDialog(
  BuildContext context, {
  String title = 'Discard unsaved changes?',
  String body = 'Your unsaved edits will be lost if you leave now.',
}) async {
  if (!canOpenModalFrom(context)) {
    return false;
  }
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return _ConfirmActionDialog(
        title: title,
        body: body,
        cancelLabel: 'Keep editing',
        confirmLabel: 'Discard',
        destructive: true,
      );
    },
  );
  return confirmed ?? false;
}

/// Inline high-contrast error banner pairing an explicit error icon with
/// canonical human-safe error copy.
final class const TodoInlineErrorBanner({
  /// Human-safe error message to display.
  required final String message,

  /// Optional dismiss callback.
  final VoidCallback? onDismiss,
  super.key,
}) extends StatelessWidget {
  /// Creates a [TodoInlineErrorBanner].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: scheme.error.withValues(alpha: 0.4),
          width: tokens.borderWidth > 0 ? tokens.borderWidth : 1.0,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(tokens.spaceSm + 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.error_outline,
                  size: 20,
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: Text(
                message,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
            if (onDismiss != null) ...<Widget>[
              SizedBox(width: tokens.spaceXs),
              IconButton(
                tooltip: 'Dismiss message',
                onPressed: onDismiss,
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: scheme.onErrorContainer,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Calm non-destructive recovery card shown whenever local storage returns
/// [TodoErrorCode.storageCorrupted].
final class const TodoCorruptedRecoveryCard({
  /// Retries reading local storage without modifying stored bytes.
  required final VoidCallback onRetry,

  /// Starts the confirmation-gated quarantine and reset flow.
  required final VoidCallback onResetRequested,

  /// Optional secondary action returning to `/` from a detail screen.
  final VoidCallback? onBackToTasks,

  /// Whether a retry or reset operation is currently running.
  final bool isBusy = false,
  super.key,
}) extends StatelessWidget {
  /// Creates a [TodoCorruptedRecoveryCard].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: AppCard(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.error_outline,
                    size: 26,
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
              SizedBox(height: tokens.spaceMd),
              Semantics(
                header: true,
                child: Text(
                  'Could not read saved tasks',
                  style: textTheme.titleMedium,
                ),
              ),
              SizedBox(height: tokens.spaceSm),
              Text(
                TodoErrorMessages.storageCorrupted,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: tokens.spaceLg),
              Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: <Widget>[
                  AppButton(
                    label: 'Retry',
                    icon: Icons.refresh,
                    variant: AppButtonVariant.primary,
                    isLoading: isBusy,
                    onPressed: onRetry,
                  ),
                  AppButton(
                    label: 'Reset local data',
                    variant: AppButtonVariant.outline,
                    onPressed: isBusy ? null : onResetRequested,
                  ),
                  if (onBackToTasks != null)
                    AppButton(
                      label: 'Back to tasks',
                      variant: AppButtonVariant.secondary,
                      onPressed: isBusy ? null : onBackToTasks,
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

/// Calm retryable error card shown when initial local loading encounters a
/// storage I/O failure.
final class const TodoStorageErrorCard({
  /// Human-safe error copy describing the read failure.
  required final String message,

  /// Retries loading local tasks.
  required final VoidCallback onRetry,

  /// Whether a retry operation is currently running.
  final bool isBusy = false,
  super.key,
}) extends StatelessWidget {
  /// Creates a [TodoStorageErrorCard].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AppCard(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(Icons.error_outline, size: 32, color: scheme.error),
              ),
              SizedBox(height: tokens.spaceMd),
              Semantics(
                header: true,
                child: Text(
                  'Unable to load tasks',
                  style: textTheme.titleMedium,
                ),
              ),
              SizedBox(height: tokens.spaceSm),
              Text(
                message,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: tokens.spaceLg),
              AppButton(
                label: 'Retry',
                icon: Icons.refresh,
                isLoading: isBusy,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class const _ConfirmActionDialog({
  required final String title,
  required final String body,
  required final String cancelLabel,
  required final String confirmLabel,
  required final bool destructive,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Dialog(
      insetPadding: EdgeInsets.all(tokens.spaceMd),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(title, style: textTheme.titleMedium),
              ),
              SizedBox(height: tokens.spaceSm),
              Text(
                body,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: tokens.spaceLg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: <Widget>[
                  AppButton(
                    label: cancelLabel,
                    variant: AppButtonVariant.outline,
                    onPressed: () => popOwnModalRoute<bool>(context, false),
                  ),
                  AppButton(
                    label: confirmLabel,
                    variant: destructive
                        ? AppButtonVariant.destructive
                        : AppButtonVariant.primary,
                    onPressed: () => popOwnModalRoute<bool>(context, true),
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
