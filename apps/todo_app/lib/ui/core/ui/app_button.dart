import 'package:material_ui/material_ui.dart';

import '../themes/design_tokens.dart';

/// Visual hierarchy variants supported by [AppButton].
enum AppButtonVariant {
  /// High-emphasis primary call to action (`ColorScheme.primary`).
  primary,

  /// Medium-emphasis tonal action (`ColorScheme.primaryContainer`).
  secondary,

  /// Low-emphasis bordered secondary action (`ColorScheme.outline`).
  outline,

  /// High-emphasis destructive confirmation action (`ColorScheme.error`).
  destructive,
}

/// Accessible themed action button supporting loading, disabled, and icon
/// states while enforcing a minimum `48x48dp` touch target.
final class const AppButton({
  /// Visible button label.
  required final String label,

  /// Callback invoked on tap; pass `null` to render disabled.
  required final VoidCallback? onPressed,

  /// Semantic style variant controlling fill and border treatment.
  final AppButtonVariant variant = AppButtonVariant.primary,

  /// Optional leading icon rendered beside [label].
  final IconData? icon,

  /// When `true`, displays an inline `16dp` spinner and disables duplicate taps.
  final bool isLoading = false,

  /// When `true`, expands horizontally to fill available width.
  final bool expand = false,

  /// Optional compact padding override for dense preview surfaces.
  final bool dense = false,
  super.key,
}) extends StatelessWidget {
  /// Creates an [AppButton].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final VoidCallback? effectiveOnPressed = isLoading ? null : onPressed;
    final Size minSize = Size(expand ? double.infinity : 48, 48);
    final EdgeInsetsGeometry padding = EdgeInsets.symmetric(
      horizontal: dense ? tokens.spaceSm + 4 : tokens.spaceMd,
      vertical: dense ? tokens.spaceXs + 4 : tokens.spaceSm + 2,
    );
    final double radius = tokens.radiusMd >= 20
        ? tokens.radiusPill
        : tokens.radiusMd;
    final OutlinedBorder shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );

    final Widget child = _AppButtonContent(
      label: label,
      icon: icon,
      isLoading: isLoading,
      spinnerColor: switch (variant) {
        AppButtonVariant.primary => scheme.onPrimary,
        AppButtonVariant.secondary => scheme.onPrimaryContainer,
        AppButtonVariant.outline => scheme.primary,
        AppButtonVariant.destructive => scheme.onError,
      },
    );

    return switch (variant) {
      AppButtonVariant.primary => FilledButton(
        onPressed: effectiveOnPressed,
        style: FilledButton.styleFrom(
          minimumSize: minSize,
          padding: padding,
          shape: shape,
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
        ),
        child: child,
      ),
      AppButtonVariant.secondary => FilledButton.tonal(
        onPressed: effectiveOnPressed,
        style: FilledButton.styleFrom(
          minimumSize: minSize,
          padding: padding,
          shape: shape,
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
        ),
        child: child,
      ),
      AppButtonVariant.outline => OutlinedButton(
        onPressed: effectiveOnPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: minSize,
          padding: padding,
          shape: shape,
          foregroundColor: scheme.onSurface,
          side: BorderSide(
            color: effectiveOnPressed == null
                ? scheme.outlineVariant
                : scheme.outline,
            width: tokens.borderWidth >= 1.5 ? tokens.borderWidth : 1.0,
          ),
        ),
        child: child,
      ),
      AppButtonVariant.destructive => FilledButton(
        onPressed: effectiveOnPressed,
        style: FilledButton.styleFrom(
          minimumSize: minSize,
          padding: padding,
          shape: shape,
          backgroundColor: scheme.error,
          foregroundColor: scheme.onError,
        ),
        child: child,
      ),
    };
  }
}

final class const _AppButtonContent({
  required final String label,
  required final IconData? icon,
  required final bool isLoading,
  required final Color spinnerColor,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (isLoading) ...<Widget>[
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: spinnerColor,
            ),
          ),
          const SizedBox(width: 8),
        ] else if (icon != null) ...<Widget>[
          Icon(icon, size: 18),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}
