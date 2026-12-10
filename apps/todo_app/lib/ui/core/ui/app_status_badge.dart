import 'package:material_ui/material_ui.dart';

import '../themes/design_tokens.dart';

/// Semantic color tone variants for [AppStatusBadge].
enum AppStatusTone {
  /// Neutral informational pill (`surfaceContainer` / `onSurface`).
  neutral,

  /// Brand-accented status pill (`primaryContainer` / `onPrimaryContainer`).
  primary,

  /// Warm secondary/highlight pill (`secondaryContainer` / `onSecondaryContainer`).
  accent,

  /// Positive or completed pill (`tertiaryContainer` / `onTertiaryContainer`).
  success,

  /// Destructive or failure status pill (`errorContainer` / `onErrorContainer`).
  error,
}

/// Compact semantic badge/chip displaying status or contrast telemetry using
/// the active theme's [ColorScheme] and `radiusPill` geometry.
final class const AppStatusBadge({
  /// Concise label shown inside the badge.
  required final String label,

  /// Semantic tone selecting high-contrast container/foreground pairs.
  final AppStatusTone tone = AppStatusTone.neutral,

  /// Optional leading icon pairing non-color meaning with [label].
  final IconData? icon,
  super.key,
}) extends StatelessWidget {
  /// Creates an [AppStatusBadge].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final (Color bg, Color fg) = switch (tone) {
      AppStatusTone.neutral => (scheme.surfaceContainer, scheme.onSurface),
      AppStatusTone.primary => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      AppStatusTone.accent => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      AppStatusTone.success => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      AppStatusTone.error => (scheme.errorContainer, scheme.onErrorContainer),
    };

    final double borderStroke = tokens.borderWidth >= 1.5 ? 1.5 : 1.0;
    final BoxBorder? badgeBorder = tokens.borderWidth > 0
        ? Border.all(color: fg.withValues(alpha: 0.25), width: borderStroke)
        : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        border: badgeBorder,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceSm + 2,
          vertical: tokens.spaceXs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: fg, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
