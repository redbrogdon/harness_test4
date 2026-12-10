import 'package:material_ui/material_ui.dart';

import '../../../domain/models/todo_error.dart';
import '../../core/themes/design_tokens.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/app_card.dart';

/// Calm recovery screen shown for unknown routes or missing/invalid task IDs.
final class const NotFoundScreen({
  /// Navigates cleanly back to the root Todo workspace (`/`).
  required final VoidCallback onBackToTasks,
  super.key,
}) extends StatelessWidget {
  /// Creates a [NotFoundScreen].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(tokens.spaceMd),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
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
                          Icons.explore_outlined,
                          size: 28,
                          color: scheme.secondary,
                        ),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}
