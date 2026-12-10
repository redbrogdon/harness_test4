import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';
import 'theme_presets.dart';

/// Builds a complete Material 3 [ThemeData] for [preset] and [brightness],
/// applying semantic [ColorScheme], scaled [TextTheme], [AppDesignTokens], and
/// accessible component themes.
ThemeData buildThemeData({
  required DesignThemePreset preset,
  required Brightness brightness,
  TargetPlatform? platform,
}) {
  final ColorScheme scheme = preset.schemeFor(brightness);
  final AppDesignTokens tokens = preset.tokens;
  final ThemeData base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: preset.fontFamily,
    platform: platform,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );

  final TextTheme textTheme = _buildTextTheme(
    base: base.textTheme,
    preset: preset,
    scheme: scheme,
  );

  final BorderSide cardBorder = tokens.borderWidth > 0
      ? BorderSide(color: scheme.outlineVariant, width: tokens.borderWidth)
      : BorderSide.none;
  final double buttonRadius = preset.pillButtons
      ? tokens.radiusPill
      : tokens.radiusMd;
  final double inputBorderWidth = tokens.borderWidth >= 1.5
      ? tokens.borderWidth
      : 1.0;

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    focusColor: scheme.primary.withValues(alpha: 0.24),
    textTheme: textTheme,
    extensions: <ThemeExtension<dynamic>>[tokens],
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: textTheme.titleLarge,
    ),
    cardTheme: CardThemeData(
      elevation: tokens.cardElevation,
      color: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        side: cardBorder,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      contentPadding: EdgeInsets.symmetric(
        horizontal: tokens.spaceMd,
        vertical: tokens.spaceSm + 4,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        borderSide: BorderSide(color: scheme.outline, width: inputBorderWidth),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        borderSide: BorderSide(color: scheme.outline, width: inputBorderWidth),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        borderSide: BorderSide(
          color: scheme.primary,
          width: inputBorderWidth + 1.0,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        borderSide: BorderSide(color: scheme.error, width: inputBorderWidth),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        borderSide: BorderSide(
          color: scheme.error,
          width: inputBorderWidth + 1.0,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceMd,
          vertical: tokens.spaceSm + 2,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceMd,
          vertical: tokens.spaceSm + 2,
        ),
        side: BorderSide(color: scheme.outline, width: inputBorderWidth),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: scheme.surfaceContainerLow,
      selectedColor: scheme.primaryContainer,
      labelStyle: textTheme.labelLarge?.copyWith(color: scheme.onSurface),
      secondaryLabelStyle: textTheme.labelLarge?.copyWith(
        color: scheme.onPrimaryContainer,
      ),
      side: WidgetStateBorderSide.resolveWith((Set<WidgetState> states) {
        final bool isSelected = states.contains(WidgetState.selected);
        return BorderSide(
          color: isSelected ? scheme.primary : scheme.outline,
          width: isSelected ? inputBorderWidth + 0.5 : inputBorderWidth,
        );
      }),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusPill),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusSm / 2),
      ),
      side: BorderSide(color: scheme.outline, width: 1.75),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: cardBorder,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusLg),
        ),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: tokens.borderWidth > 0 ? tokens.borderWidth : 1.0,
    ),
  );
}

TextTheme _buildTextTheme({
  required TextTheme base,
  required DesignThemePreset preset,
  required ColorScheme scheme,
}) {
  final double scale = preset.headingScale;
  return base.copyWith(
    displaySmall: base.displaySmall?.copyWith(
      fontSize: (base.displaySmall?.fontSize ?? 36) * scale,
      fontWeight: preset.headingWeight,
      letterSpacing: preset.headingLetterSpacing,
      color: scheme.onSurface,
    ),
    headlineMedium: base.headlineMedium?.copyWith(
      fontSize: (base.headlineMedium?.fontSize ?? 28) * scale,
      fontWeight: preset.headingWeight,
      letterSpacing: preset.headingLetterSpacing,
      color: scheme.onSurface,
    ),
    headlineSmall: base.headlineSmall?.copyWith(
      fontSize: (base.headlineSmall?.fontSize ?? 24) * scale,
      fontWeight: preset.headingWeight,
      letterSpacing: preset.headingLetterSpacing * 0.75,
      color: scheme.onSurface,
    ),
    titleLarge: base.titleLarge?.copyWith(
      fontSize: (base.titleLarge?.fontSize ?? 22) * scale,
      fontWeight: preset.headingWeight,
      letterSpacing: preset.headingLetterSpacing * 0.5,
      color: scheme.onSurface,
    ),
    titleMedium: base.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: preset.headingLetterSpacing * 0.25,
      color: scheme.onSurface,
    ),
    bodyLarge: base.bodyLarge?.copyWith(
      fontWeight: FontWeight.w500,
      letterSpacing: preset.bodyLetterSpacing,
      color: scheme.onSurface,
    ),
    bodyMedium: base.bodyMedium?.copyWith(
      letterSpacing: preset.bodyLetterSpacing,
      color: scheme.onSurface,
    ),
    bodySmall: base.bodySmall?.copyWith(
      letterSpacing: preset.bodyLetterSpacing,
      color: scheme.onSurfaceVariant,
    ),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );
}

/// Default application themes built from the locked `01-warm-sage-paper`
/// (`Warm Sage Paper`) preset documented in `docs/design-system.md`.
abstract final class AppTheme {
  /// Currently active default [DesignThemePreset].
  static DesignThemePreset get defaultPreset => kThemePresets.first;

  /// Default Material 3 light theme.
  static ThemeData get light =>
      buildThemeData(preset: defaultPreset, brightness: Brightness.light);

  /// Default Material 3 dark theme.
  static ThemeData get dark =>
      buildThemeData(preset: defaultPreset, brightness: Brightness.dark);
}
