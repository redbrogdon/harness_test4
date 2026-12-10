import 'package:material_ui/material_ui.dart';

import '../themes/design_tokens.dart';
import 'app_button.dart';
import 'app_card.dart';
import 'app_status_badge.dart';
import 'app_text_field.dart';

/// Realistic miniature Todo application hero slice used in both the live
/// `/dev/design-system` workbench and the 10-theme side-by-side PNG showcase
/// generator so every candidate theme is judged on authentic Todo UI.
final class const TodoHeroPreview({
  /// Renders slightly tighter vertical spacing for side-by-side showcase cards.
  final bool compact = false,

  /// Simulates disabled interactive controls when toggled in the workbench.
  final bool disabled = false,

  /// Simulates an in-flight submit state on the primary CTA button.
  final bool loading = false,

  /// Simulates an inline validation error on the quick-add input.
  final bool showValidationError = false,

  /// Optional interactive toggle callback for live preview experimentation.
  final VoidCallback? onNewTaskPressed,
  super.key,
}) extends StatelessWidget {
  /// Creates a [TodoHeroPreview].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final double gap = compact
        ? (tokens.spaceSm * 0.95).clamp(6.0, 12.0)
        : tokens.spaceSm + 4;
    final EdgeInsets cardPadding = compact
        ? EdgeInsets.symmetric(
            horizontal: (tokens.spaceMd * 0.85).clamp(11.0, 16.0),
            vertical: (tokens.spaceSm * 0.95).clamp(6.0, 11.0),
          )
        : EdgeInsets.symmetric(
            horizontal: tokens.spaceMd,
            vertical: tokens.spaceSm + 4,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceXs,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'Todo',
                  style: compact
                      ? textTheme.titleLarge
                      : textTheme.headlineSmall,
                ),
                Text('3 tasks remaining', style: textTheme.bodySmall),
              ],
            ),
            AppStatusBadge(
              label: '2 done',
              tone: AppStatusTone.accent,
              icon: Icons.check_circle_outline,
            ),
          ],
        ),
        SizedBox(height: gap),
        Wrap(
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceXs,
          children: <Widget>[
            _PreviewFilterPill(
              label: 'All (5)',
              selected: true,
              compact: compact,
            ),
            _PreviewFilterPill(
              label: 'Active (3)',
              selected: false,
              compact: compact,
            ),
            _PreviewFilterPill(
              label: 'Completed (2)',
              selected: false,
              compact: compact,
            ),
          ],
        ),
        SizedBox(height: gap),
        _PreviewTaskRow(
          title: 'Pick up sourdough & fresh herbs',
          notes: 'Milk, eggs, and basil from the corner market',
          isCompleted: false,
          isHighlighted: true,
          padding: cardPadding,
          compact: compact,
        ),
        SizedBox(height: compact ? gap * 0.7 : gap * 0.8),
        _PreviewTaskRow(
          title: 'Review weekend hiking route',
          notes: 'Check trailhead parking and Saturday weather',
          isCompleted: false,
          isHighlighted: false,
          padding: cardPadding,
          compact: compact,
        ),
        SizedBox(height: compact ? gap * 0.7 : gap * 0.8),
        _PreviewTaskRow(
          title: 'Pay monthly utility bill',
          notes: null,
          isCompleted: true,
          isHighlighted: false,
          padding: cardPadding,
          compact: compact,
        ),
        SizedBox(height: gap),
        AppTextField(
          label: 'Quick add task',
          hintText: 'What needs to be done?',
          prefixIcon: Icons.add_task_outlined,
          enabled: !disabled,
          readOnly: compact,
          errorText: showValidationError
              ? 'Enter a title up to 120 characters.'
              : null,
        ),
        SizedBox(height: gap),
        Wrap(
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceSm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            AppButton(
              label: 'New task',
              icon: Icons.add,
              variant: AppButtonVariant.primary,
              isLoading: loading,
              dense: compact,
              onPressed: disabled ? null : (onNewTaskPressed ?? () {}),
            ),
            AppButton(
              label: 'Clear done',
              variant: AppButtonVariant.outline,
              dense: compact,
              onPressed: disabled ? null : () {},
            ),
            if (!compact)
              Text(
                'Private on-device',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

final class const _PreviewFilterPill({
  required final String label,
  required final bool selected,
  required final bool compact,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final Color bg = selected
        ? scheme.primaryContainer
        : scheme.surfaceContainerLow;
    final Color fg = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final Color borderColor;
    final double borderWidth;
    if (selected) {
      borderColor = scheme.primary;
      borderWidth = tokens.borderWidth >= 1.5 ? tokens.borderWidth : 1.25;
    } else if (tokens.borderWidth > 0) {
      borderColor = scheme.outlineVariant;
      borderWidth = tokens.borderWidth;
    } else {
      borderColor = Colors.transparent;
      borderWidth = 0;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? tokens.spaceSm + 2 : tokens.spaceSm + 6,
          vertical: compact ? tokens.spaceXs + 1 : tokens.spaceXs + 3,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: fg,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

final class const _PreviewTaskRow({
  required final String title,
  required final String? notes,
  required final bool isCompleted,
  required final bool isHighlighted,
  required final EdgeInsets padding,
  required final bool compact,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final double checkRadius = tokens.radiusSm == 0
        ? 0
        : (tokens.radiusSm * 0.55).clamp(3.0, 10.0);

    return AppCard(
      padding: padding,
      backgroundColor: isCompleted
          ? scheme.surfaceContainerLow
          : scheme.surfaceContainerLowest,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: isCompleted ? scheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(checkRadius),
              border: Border.all(
                color: isCompleted ? scheme.primary : scheme.outline,
                width: tokens.borderWidth >= 1.5 ? tokens.borderWidth : 1.75,
              ),
            ),
            alignment: Alignment.center,
            child: isCompleted
                ? Icon(Icons.check, size: 15, color: scheme.onPrimary)
                : null,
          ),
          SizedBox(width: tokens.spaceSm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (compact ? textTheme.bodyMedium : textTheme.bodyLarge)
                      ?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: isCompleted
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                        decoration: isCompleted
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                      ),
                ),
                if (notes != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    notes!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Icon(
            isHighlighted ? Icons.chevron_right : Icons.delete_outline,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
