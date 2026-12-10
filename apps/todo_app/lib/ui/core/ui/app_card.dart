import 'package:material_ui/material_ui.dart';

import '../themes/design_tokens.dart';

/// Standard or interactive themed surface container honoring [AppDesignTokens]
/// corner radius, hairline/structural border width, and surface elevation.
final class const AppCard({
  /// Content rendered inside the card surface.
  required final Widget child,

  /// Optional tap handler making the card interactive with ripple feedback.
  final VoidCallback? onTap,

  /// Highlights the card using `primaryContainer` tint and `primary` border.
  final bool isSelected = false,

  /// Optional inner padding override; defaults to `tokens.spaceMd`.
  final EdgeInsetsGeometry? padding,

  /// Optional explicit semantic button label when [onTap] is provided.
  final String? semanticLabel,

  /// Optional background color override; defaults to `surfaceContainerLowest`.
  final Color? backgroundColor,
  super.key,
}) extends StatelessWidget {
  /// Creates an [AppCard].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final BorderRadius borderRadius = BorderRadius.circular(tokens.radiusMd);
    final Color defaultFill = isSelected
        ? scheme.primaryContainer
        : scheme.surfaceContainerLowest;
    final Color fillColor = backgroundColor ?? defaultFill;

    final BorderSide side;
    if (isSelected) {
      final double selectedWidth = tokens.borderWidth >= 1.5
          ? tokens.borderWidth
          : 1.5;
      side = BorderSide(color: scheme.primary, width: selectedWidth);
    } else if (tokens.borderWidth > 0) {
      side = BorderSide(
        color: scheme.outlineVariant,
        width: tokens.borderWidth,
      );
    } else {
      side = BorderSide.none;
    }

    final Widget paddedChild = Padding(
      padding: padding ?? EdgeInsets.all(tokens.spaceMd),
      child: child,
    );

    final Widget interactiveChild = semanticLabel != null
        ? ExcludeSemantics(child: paddedChild)
        : paddedChild;
    final Widget surfaceChild = onTap == null
        ? paddedChild
        : InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: interactiveChild,
          );

    final Widget surface = Material(
      color: fillColor,
      elevation: tokens.cardElevation,
      shadowColor: scheme.shadow.withValues(alpha: 0.18),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: borderRadius, side: side),
      clipBehavior: Clip.antiAlias,
      child: surfaceChild,
    );

    if (onTap != null && semanticLabel != null) {
      return Semantics(
        container: true,
        button: true,
        selected: isSelected,
        label: semanticLabel,
        child: surface,
      );
    }
    return surface;
  }
}
