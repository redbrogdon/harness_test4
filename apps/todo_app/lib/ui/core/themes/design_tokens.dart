import 'package:material_ui/material_ui.dart';

/// Structural non-color design tokens attached to [ThemeData.extensions].
///
/// Varying spacing density, corner radii, border strokes, elevation, and motion
/// alongside [ColorScheme] and [TextTheme] allows each theme preset to express
/// a genuinely distinct visual architecture.
@immutable
final class const AppDesignTokens({
  /// Density scale factor (`< 1.0` compact, `1.0` comfortable, `> 1.0` airy).
  required final double densityMultiplier,

  /// Extra-small spacing token (baseline `4dp`).
  required final double spaceXs,

  /// Small spacing token (baseline `8dp`).
  required final double spaceSm,

  /// Medium spacing token (baseline `16dp`).
  required final double spaceMd,

  /// Large spacing token (baseline `24dp`).
  required final double spaceLg,

  /// Extra-large spacing token (baseline `32dp`).
  required final double spaceXl,

  /// Small corner radius used for checkboxes, chips, and compact tags.
  required final double radiusSm,

  /// Medium corner radius used for cards, inputs, and buttons.
  required final double radiusMd,

  /// Large corner radius used for dialogs, sheets, and showcase surfaces.
  required final double radiusLg,

  /// Pill radius used for segmented controls and status badges (`0` when sharp).
  required final double radiusPill,

  /// Structural hairline or border stroke width (`0.0` for borderless tonal).
  required final double borderWidth,

  /// Default surface elevation for cards and containers.
  required final double cardElevation,

  /// Micro-interaction duration (hover, press, checkbox toggle).
  required final Duration motionFast,

  /// Standard container, filter, and state transition duration.
  required final Duration motionStandard,

  /// Gentle modal and layout transition duration.
  required final Duration motionGentle,

  /// Standard easing curve applied to non-reduced-motion transitions.
  required final Curve motionCurve,
}) extends ThemeExtension<AppDesignTokens> {
  /// Creates an immutable [AppDesignTokens] instance.
  this;

  /// Resolves [AppDesignTokens] from the ambient [BuildContext], falling back
  /// to [fallback] if no extension is registered on the active [ThemeData].
  static AppDesignTokens of(BuildContext context) {
    return Theme.of(context).extension<AppDesignTokens>() ?? fallback;
  }

  /// Balanced Warm Sage Paper baseline tokens used as a safe fallback.
  static const AppDesignTokens fallback = AppDesignTokens(
    densityMultiplier: 1.0,
    spaceXs: 4,
    spaceSm: 8,
    spaceMd: 16,
    spaceLg: 24,
    spaceXl: 32,
    radiusSm: 8,
    radiusMd: 14,
    radiusLg: 20,
    radiusPill: 999,
    borderWidth: 1,
    cardElevation: 0,
    motionFast: Duration(milliseconds: 120),
    motionStandard: Duration(milliseconds: 200),
    motionGentle: Duration(milliseconds: 260),
    motionCurve: Curves.easeOutCubic,
  );

  /// Returns [duration], or [Duration.zero] when reduced motion is active.
  Duration resolveMotion(BuildContext context, Duration duration) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
  }

  @override
  AppDesignTokens copyWith({
    double? densityMultiplier,
    double? spaceXs,
    double? spaceSm,
    double? spaceMd,
    double? spaceLg,
    double? spaceXl,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusPill,
    double? borderWidth,
    double? cardElevation,
    Duration? motionFast,
    Duration? motionStandard,
    Duration? motionGentle,
    Curve? motionCurve,
  }) {
    return AppDesignTokens(
      densityMultiplier: densityMultiplier ?? this.densityMultiplier,
      spaceXs: spaceXs ?? this.spaceXs,
      spaceSm: spaceSm ?? this.spaceSm,
      spaceMd: spaceMd ?? this.spaceMd,
      spaceLg: spaceLg ?? this.spaceLg,
      spaceXl: spaceXl ?? this.spaceXl,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusPill: radiusPill ?? this.radiusPill,
      borderWidth: borderWidth ?? this.borderWidth,
      cardElevation: cardElevation ?? this.cardElevation,
      motionFast: motionFast ?? this.motionFast,
      motionStandard: motionStandard ?? this.motionStandard,
      motionGentle: motionGentle ?? this.motionGentle,
      motionCurve: motionCurve ?? this.motionCurve,
    );
  }

  @override
  AppDesignTokens lerp(ThemeExtension<AppDesignTokens>? other, double t) {
    if (other is! AppDesignTokens) {
      return this;
    }
    return AppDesignTokens(
      densityMultiplier: _lerp(
        from: densityMultiplier,
        to: other.densityMultiplier,
        t: t,
      ),
      spaceXs: _lerp(from: spaceXs, to: other.spaceXs, t: t),
      spaceSm: _lerp(from: spaceSm, to: other.spaceSm, t: t),
      spaceMd: _lerp(from: spaceMd, to: other.spaceMd, t: t),
      spaceLg: _lerp(from: spaceLg, to: other.spaceLg, t: t),
      spaceXl: _lerp(from: spaceXl, to: other.spaceXl, t: t),
      radiusSm: _lerp(from: radiusSm, to: other.radiusSm, t: t),
      radiusMd: _lerp(from: radiusMd, to: other.radiusMd, t: t),
      radiusLg: _lerp(from: radiusLg, to: other.radiusLg, t: t),
      radiusPill: _lerp(from: radiusPill, to: other.radiusPill, t: t),
      borderWidth: _lerp(from: borderWidth, to: other.borderWidth, t: t),
      cardElevation: _lerp(from: cardElevation, to: other.cardElevation, t: t),
      motionFast: t < 0.5 ? motionFast : other.motionFast,
      motionStandard: t < 0.5 ? motionStandard : other.motionStandard,
      motionGentle: t < 0.5 ? motionGentle : other.motionGentle,
      motionCurve: t < 0.5 ? motionCurve : other.motionCurve,
    );
  }

  static double _lerp({
    required double from,
    required double to,
    required double t,
  }) {
    return from + (to - from) * t;
  }
}
