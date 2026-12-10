import 'dart:io';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_app/ui/core/themes/app_theme.dart';
import 'package:todo_app/ui/core/themes/design_tokens.dart';
import 'package:todo_app/ui/core/themes/theme_presets.dart';
import 'package:todo_app/ui/core/ui/app_status_badge.dart';
import 'package:todo_app/ui/core/ui/launcher_icon_preview.dart';
import 'package:todo_app/ui/core/ui/todo_hero_preview.dart';

import 'helpers/screenshot_harness.dart';

const Size _kShowcaseLogicalSize = Size(1120, 780);
const String _kPreviewOutputRelativePath =
    '../../docs/specs/issue-1-create-new-flutter-application/theme-previews';

void main() {
  final bool captureEnabled =
      Platform.environment['CAPTURE_THEME_PREVIEWS'] == '1';

  testWidgets(
    captureEnabled
        ? 'captures all 10 Todo theme showcase PNG previews'
        : 'renders all 10 Todo theme showcase boards without overflow',
    (WidgetTester tester) async {
      final Directory outputDir = Directory(_kPreviewOutputRelativePath);

      if (captureEnabled) {
        for (int index = 0; index < kThemePresets.length; index++) {
          final DesignThemePreset preset = kThemePresets[index];
          final File saved = await captureWidgetScreenshot(
            tester: tester,
            outputDirectory: outputDir,
            spec: ScreenshotSpec(
              fileName: '${preset.id}.png',
              logicalSize: _kShowcaseLogicalSize,
              devicePixelRatio: 2.0,
              viewPadding: EdgeInsets.zero,
              platform: TargetPlatform.android,
            ),
            buildApp: (_) =>
                _ThemeShowcaseApp(preset: preset, number: index + 1),
          );

          check(saved.existsSync()).isTrue;
          check(saved.lengthSync()).isGreaterThan(0);
        }
        return;
      }

      final FlutterExceptionHandler? originalOnError = FlutterError.onError;
      try {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = _kShowcaseLogicalSize;
        tester.view.viewPadding = FakeViewPadding.zero;
        tester.view.padding = FakeViewPadding.zero;
        tester.view.viewInsets = FakeViewPadding.zero;

        for (int index = 0; index < kThemePresets.length; index++) {
          final DesignThemePreset preset = kThemePresets[index];
          final List<FlutterErrorDetails> errors = <FlutterErrorDetails>[];
          FlutterError.onError = errors.add;

          await tester.pumpWidget(
            _ThemeShowcaseApp(preset: preset, number: index + 1),
          );
          await tester.pumpAndSettle();

          check(tester.takeException()).isNull;
          check(
            because: 'Showcase board ${preset.id} had framework errors',
            errors,
          ).isEmpty;
          check(find.text(preset.name).evaluate()).isNotEmpty;
        }
      } finally {
        FlutterError.onError = originalOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewPadding();
        tester.view.resetPadding();
        tester.view.resetViewInsets();
      }
    },
  );
}

final class const _ThemeShowcaseApp({
  required final DesignThemePreset preset,
  required final int number,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ThemeData lightTheme = buildThemeData(
      preset: preset,
      brightness: Brightness.light,
      platform: TargetPlatform.android,
    );
    final ThemeData darkTheme = buildThemeData(
      preset: preset,
      brightness: Brightness.dark,
      platform: TargetPlatform.android,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      home: _ThemeShowcaseBoard(
        preset: preset,
        number: number,
        lightTheme: lightTheme,
        darkTheme: darkTheme,
      ),
    );
  }
}

final class const _ThemeShowcaseBoard({
  required final DesignThemePreset preset,
  required final int number,
  required final ThemeData lightTheme,
  required final ThemeData darkTheme,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme light = preset.lightScheme;
    final ColorScheme dark = preset.darkScheme;

    return Scaffold(
      backgroundColor: light.surfaceContainerLow,
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _ShowcaseIdentityBanner(
              preset: preset,
              number: number,
              light: light,
              dark: dark,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: _ModeShowcasePanel(
                      modeLabel: 'LIGHT MODE',
                      themeData: lightTheme,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _ModeShowcasePanel(
                      modeLabel: 'DARK MODE',
                      themeData: darkTheme,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class const _ShowcaseIdentityBanner({
  required final DesignThemePreset preset,
  required final int number,
  required final ColorScheme light,
  required final ColorScheme dark,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = preset.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String paddedIndex = number.toString().padLeft(2, '0');
    final double lightTextRatio = contrastRatio(light.onSurface, light.surface);
    final double lightPrimaryRatio = contrastRatio(
      light.onPrimary,
      light.primary,
    );
    final double darkTextRatio = contrastRatio(dark.onSurface, dark.surface);
    final double darkPrimaryRatio = contrastRatio(dark.onPrimary, dark.primary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: light.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        border: Border.all(
          color: tokens.borderWidth >= 1.5
              ? light.outline
              : light.outlineVariant,
          width: tokens.borderWidth >= 1.5 ? tokens.borderWidth : 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    AppStatusBadge(
                      label: '#$paddedIndex / 10',
                      tone: AppStatusTone.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        preset.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  preset.tagline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: light.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    AppStatusBadge(
                      label: 'Radius ${tokens.radiusMd.round()}px',
                    ),
                    AppStatusBadge(label: 'Border ${tokens.borderWidth}px'),
                    AppStatusBadge(
                      label:
                          'Density ${tokens.densityMultiplier.toStringAsFixed(2)}x',
                    ),
                    AppStatusBadge(
                      label: 'Elev ${tokens.cardElevation.toStringAsFixed(1)}',
                    ),
                    AppStatusBadge(
                      label: '${tokens.motionStandard.inMilliseconds}ms',
                    ),
                    AppStatusBadge(
                      label:
                          'Light AA ${lightTextRatio.toStringAsFixed(1)} / '
                          '${lightPrimaryRatio.toStringAsFixed(1)}',
                      tone: AppStatusTone.success,
                    ),
                    AppStatusBadge(
                      label:
                          'Dark AA ${darkTextRatio.toStringAsFixed(1)} / '
                          '${darkPrimaryRatio.toStringAsFixed(1)}',
                      tone: AppStatusTone.accent,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          const LauncherIconConceptPair(iconSize: 56, showLabels: true),
        ],
      ),
    );
  }
}

final class const _ModeShowcasePanel({
  required final String modeLabel,
  required final ThemeData themeData,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = themeData.colorScheme;
    final AppDesignTokens tokens =
        themeData.extension<AppDesignTokens>() ?? AppDesignTokens.fallback;
    final double strokeWidth = tokens.borderWidth >= 1.5
        ? tokens.borderWidth
        : 1.0;

    return Theme(
      data: themeData,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          border: Border.all(
            color: tokens.borderWidth >= 1.5
                ? scheme.outline
                : scheme.outlineVariant,
            width: strokeWidth,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      modeLabel,
                      style: themeData.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const Spacer(),
                    _ColorDot(color: scheme.primary, border: scheme.outline),
                    const SizedBox(width: 6),
                    _ColorDot(
                      color: scheme.primaryContainer,
                      border: scheme.outline,
                    ),
                    const SizedBox(width: 6),
                    _ColorDot(color: scheme.secondary, border: scheme.outline),
                    const SizedBox(width: 6),
                    _ColorDot(color: scheme.error, border: scheme.outline),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(height: 1, color: scheme.outlineVariant),
                const SizedBox(height: 14),
                const Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: TodoHeroPreview(compact: true),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class const _ColorDot({
  required final Color color,
  required final Color border,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: border.withValues(alpha: 0.4), width: 1),
      ),
    );
  }
}
