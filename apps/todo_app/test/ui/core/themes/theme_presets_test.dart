import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_app/ui/core/themes/app_theme.dart';
import 'package:todo_app/ui/core/themes/design_tokens.dart';
import 'package:todo_app/ui/core/themes/theme_presets.dart';

void main() {
  group('kThemePresets', () {
    test('defines exactly 10 unique multi-axis Todo theme presets', () {
      check(kThemePresets.length).equals(10);

      const List<String> expectedIds = <String>[
        '01-warm-sage-paper',
        '02-crisp-editorial',
        '03-nordic-calm',
        '04-precision-linear',
        '05-warm-terracotta',
        '06-botanical-studio',
        '07-high-contrast-brutalist',
        '08-playful-tactile',
        '09-clinical-clarity',
        '10-midnight-obsidian',
      ];

      final List<String> actualIds = kThemePresets
          .map((DesignThemePreset p) => p.id)
          .toList();
      check(actualIds).deepEquals(expectedIds);

      final Set<String> uniqueNames = kThemePresets
          .map((DesignThemePreset p) => p.name)
          .toSet();
      check(uniqueNames.length).equals(10);
    });

    test('spans genuinely distinct structural design axes across presets', () {
      final Set<double> radii = kThemePresets
          .map((DesignThemePreset p) => p.tokens.radiusMd)
          .toSet();
      final Set<double> borders = kThemePresets
          .map((DesignThemePreset p) => p.tokens.borderWidth)
          .toSet();
      final Set<double> densities = kThemePresets
          .map((DesignThemePreset p) => p.tokens.densityMultiplier)
          .toSet();
      final Set<int> motions = kThemePresets
          .map((DesignThemePreset p) => p.tokens.motionStandard.inMilliseconds)
          .toSet();

      check(radii.length).isGreaterOrEqual(8);
      check(radii.contains(0.0)).isTrue;
      check(radii.any((double r) => r >= 20.0)).isTrue;

      check(borders.length).isGreaterOrEqual(4);
      check(borders.contains(0.0)).isTrue;
      check(borders.contains(2.0)).isTrue;

      check(densities.length).isGreaterOrEqual(7);
      check(densities.any((double d) => d <= 0.88)).isTrue;
      check(densities.any((double d) => d >= 1.15)).isTrue;

      check(motions.length).isGreaterOrEqual(6);
    });

    test('passes WCAG 2.1 AA contrast ratios in Light and Dark modes', () {
      for (final DesignThemePreset preset in kThemePresets) {
        for (final Brightness brightness in Brightness.values) {
          final ColorScheme s = preset.schemeFor(brightness);
          final String ctx = '${preset.id} (${brightness.name})';

          _checkContrast('$ctx onSurface/surface', s.onSurface, s.surface, 4.5);
          _checkContrast(
            '$ctx onSurfaceVariant/surface',
            s.onSurfaceVariant,
            s.surface,
            4.5,
          );
          _checkContrast(
            '$ctx onSurface/surfaceContainerLowest',
            s.onSurface,
            s.surfaceContainerLowest,
            4.5,
          );
          _checkContrast('$ctx onPrimary/primary', s.onPrimary, s.primary, 4.5);
          _checkContrast(
            '$ctx onPrimaryContainer/primaryContainer',
            s.onPrimaryContainer,
            s.primaryContainer,
            4.5,
          );
          _checkContrast(
            '$ctx onSecondary/secondary',
            s.onSecondary,
            s.secondary,
            4.5,
          );
          _checkContrast('$ctx onError/error', s.onError, s.error, 4.5);
          _checkContrast(
            '$ctx onErrorContainer/errorContainer',
            s.onErrorContainer,
            s.errorContainer,
            4.5,
          );
          _checkContrast('$ctx outline/surface', s.outline, s.surface, 3.0);
        }
      }
    });

    test('buildThemeData attaches AppDesignTokens extension cleanly', () {
      for (final DesignThemePreset preset in kThemePresets) {
        final ThemeData lightTheme = buildThemeData(
          preset: preset,
          brightness: Brightness.light,
        );
        final ThemeData darkTheme = buildThemeData(
          preset: preset,
          brightness: Brightness.dark,
        );

        check(lightTheme.extension<AppDesignTokens>()).equals(preset.tokens);
        check(darkTheme.extension<AppDesignTokens>()).equals(preset.tokens);
        check(lightTheme.colorScheme.brightness).equals(Brightness.light);
        check(darkTheme.colorScheme.brightness).equals(Brightness.dark);
      }
    });

    test('AppDesignTokens lerp interpolates smoothly between presets', () {
      final AppDesignTokens a = kThemePresets.first.tokens;
      final AppDesignTokens b = kThemePresets[6].tokens; // Brutalist 0px
      final AppDesignTokens mid = a.lerp(b, 0.5);

      check(mid.radiusMd).equals((a.radiusMd + b.radiusMd) / 2);
      check(mid.borderWidth).equals((a.borderWidth + b.borderWidth) / 2);
    });
  });
}

void _checkContrast(
  String label,
  Color foreground,
  Color background,
  double minimumRatio,
) {
  final double ratio = contrastRatio(foreground, background);
  check(
    because:
        '$label contrast was ${ratio.toStringAsFixed(2)}:1 '
        '(required >= $minimumRatio:1)',
    ratio,
  ).isGreaterOrEqual(minimumRatio);
}
