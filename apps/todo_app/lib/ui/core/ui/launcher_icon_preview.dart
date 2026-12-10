import 'package:material_ui/material_ui.dart';

import '../themes/design_tokens.dart';

/// Displays two pure-Flutter, theme-matched launcher icon concepts for the
/// Todo application using only the active [ColorScheme] and [AppDesignTokens].
///
/// Concept A (*Checkmark Card*) pairs a primary backdrop with an elevated task
/// card and bold checkmark. Concept B (*Stacked List*) layers horizontal task
/// lines with a secondary accent marker inside a tonal container.
final class const LauncherIconConceptPair({
  /// Square edge dimension for each launcher icon tile in logical pixels.
  final double iconSize = 56,

  /// Whether to show short captions below each icon tile.
  final bool showLabels = true,
  super.key,
}) extends StatelessWidget {
  /// Creates a [LauncherIconConceptPair].
  this;

  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    return Wrap(
      spacing: tokens.spaceMd,
      runSpacing: tokens.spaceSm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        _IconTileWithCaption(
          caption: 'A: Check Card',
          showLabel: showLabels,
          child: _CheckCardLauncherIcon(size: iconSize),
        ),
        _IconTileWithCaption(
          caption: 'B: Stacked Ritual',
          showLabel: showLabels,
          child: _StackedListLauncherIcon(size: iconSize),
        ),
      ],
    );
  }
}

final class const _IconTileWithCaption({
  required final String caption,
  required final bool showLabel,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        child,
        if (showLabel) ...<Widget>[
          const SizedBox(height: 6),
          Text(caption, style: Theme.of(context).textTheme.labelSmall),
        ],
      ],
    );
  }
}

final class const _CheckCardLauncherIcon({required final double size})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final double corner = tokens.radiusMd == 0
        ? 0
        : (tokens.radiusMd * 1.15).clamp(6.0, size * 0.34);

    return Semantics(
      label: 'Launcher icon concept A: Checkmark Card',
      child: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(corner),
            border: tokens.borderWidth >= 1.5
                ? Border.all(color: scheme.onSurface, width: tokens.borderWidth)
                : null,
          ),
          alignment: Alignment.center,
          child: Container(
            width: size * 0.62,
            height: size * 0.62,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular((corner * 0.55).clamp(0, 12)),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.check_rounded,
              size: size * 0.38,
              color: scheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

final class const _StackedListLauncherIcon({required final double size})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final double corner = tokens.radiusMd == 0
        ? 0
        : (tokens.radiusMd * 1.15).clamp(6.0, size * 0.34);
    final double lineRadius = tokens.radiusSm == 0 ? 0 : 99;

    return Semantics(
      label: 'Launcher icon concept B: Stacked Ritual',
      child: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.19),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(corner),
            border: Border.all(
              color: tokens.borderWidth >= 1.5
                  ? scheme.onPrimaryContainer
                  : scheme.primary.withValues(alpha: 0.45),
              width: tokens.borderWidth >= 1.5 ? tokens.borderWidth : 1.25,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: size * 0.16,
                    height: size * 0.16,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(
                        tokens.radiusSm == 0 ? 0 : 99,
                      ),
                    ),
                    child: Icon(
                      Icons.check,
                      size: size * 0.11,
                      color: scheme.onPrimary,
                    ),
                  ),
                  SizedBox(width: size * 0.08),
                  Expanded(
                    child: Container(
                      height: size * 0.09,
                      decoration: BoxDecoration(
                        color: scheme.onPrimaryContainer,
                        borderRadius: BorderRadius.circular(lineRadius),
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: <Widget>[
                  Container(
                    width: size * 0.16,
                    height: size * 0.16,
                    decoration: BoxDecoration(
                      color: scheme.secondary,
                      borderRadius: BorderRadius.circular(
                        tokens.radiusSm == 0 ? 0 : 99,
                      ),
                    ),
                  ),
                  SizedBox(width: size * 0.08),
                  Expanded(
                    child: Container(
                      height: size * 0.09,
                      decoration: BoxDecoration(
                        color: scheme.onPrimaryContainer.withValues(
                          alpha: 0.55,
                        ),
                        borderRadius: BorderRadius.circular(lineRadius),
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: <Widget>[
                  Container(
                    width: size * 0.16,
                    height: size * 0.16,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        tokens.radiusSm == 0 ? 0 : 99,
                      ),
                      border: Border.all(
                        color: scheme.onPrimaryContainer,
                        width: 1.5,
                      ),
                    ),
                  ),
                  SizedBox(width: size * 0.08),
                  Expanded(
                    child: Container(
                      height: size * 0.09,
                      decoration: BoxDecoration(
                        color: scheme.onPrimaryContainer.withValues(
                          alpha: 0.35,
                        ),
                        borderRadius: BorderRadius.circular(lineRadius),
                      ),
                    ),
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
