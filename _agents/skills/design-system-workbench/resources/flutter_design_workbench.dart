// Canonical zero-dependency Flutter 10-Theme & Component Workbench template.
// Copy and adapt into `apps/<app_name>/lib/ui/core/` during Milestone 0
// (`_agents/skills/design-system-workbench/SKILL.md`), exposing `/dev/design-system`
// strictly behind `if (kDebugMode)` in `app_router.dart`.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Structural non-color design tokens attached to [ThemeData.extensions].
///
/// Varying these axes alongside [ColorScheme] and [TextTheme] allows each of
/// the 10 candidate themes in the workbench to express a genuinely distinct
/// visual personality without external package dependencies.
@immutable
final class const AppDesignTokens({
  /// Small corner radius used for badges, chips, and compact controls.
  required final double radiusSm,

  /// Medium corner radius used for buttons, inputs, and standard cards.
  required final double radiusMd,

  /// Large corner radius used for sheets, dialogs, and hero containers.
  required final double radiusLg,

  /// Hairline or structural stroke width (`0.0` when relying purely on elevation).
  required final double borderWidth,

  /// Default Material surface elevation for primary cards.
  required final double cardElevation,

  /// Base spacing unit in logical pixels (e.g., `7.0` compact, `8.0` standard, `9.5` airy).
  required final double spacingUnit,

  /// Micro-interaction transition duration.
  required final Duration motionFast,

  /// Standard container and state transition duration.
  required final Duration motionStandard,
}) extends ThemeExtension<AppDesignTokens> {
  /// Creates an immutable set of structural design tokens.
  this;

  /// Resolves [AppDesignTokens] from the ambient [BuildContext], falling back
  /// to balanced defaults if no extension was registered.
  static AppDesignTokens of(BuildContext context) {
    return Theme.of(context).extension<AppDesignTokens>() ?? fallback;
  }

  /// Balanced fallback tokens used when no custom extension is mounted.
  static const AppDesignTokens fallback = AppDesignTokens(
    radiusSm: 6,
    radiusMd: 12,
    radiusLg: 20,
    borderWidth: 1,
    cardElevation: 0,
    spacingUnit: 8,
    motionFast: Duration(milliseconds: 140),
    motionStandard: Duration(milliseconds: 220),
  );

  @override
  AppDesignTokens copyWith({
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? borderWidth,
    double? cardElevation,
    double? spacingUnit,
    Duration? motionFast,
    Duration? motionStandard,
  }) {
    return AppDesignTokens(
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      borderWidth: borderWidth ?? this.borderWidth,
      cardElevation: cardElevation ?? this.cardElevation,
      spacingUnit: spacingUnit ?? this.spacingUnit,
      motionFast: motionFast ?? this.motionFast,
      motionStandard: motionStandard ?? this.motionStandard,
    );
  }

  @override
  AppDesignTokens lerp(ThemeExtension<AppDesignTokens>? other, double t) {
    if (other is! AppDesignTokens) {
      return this;
    }
    return AppDesignTokens(
      radiusSm: _lerp(from: radiusSm, to: other.radiusSm, t: t),
      radiusMd: _lerp(from: radiusMd, to: other.radiusMd, t: t),
      radiusLg: _lerp(from: radiusLg, to: other.radiusLg, t: t),
      borderWidth: _lerp(from: borderWidth, to: other.borderWidth, t: t),
      cardElevation: _lerp(from: cardElevation, to: other.cardElevation, t: t),
      spacingUnit: _lerp(from: spacingUnit, to: other.spacingUnit, t: t),
      motionFast: t < 0.5 ? motionFast : other.motionFast,
      motionStandard: t < 0.5 ? motionStandard : other.motionStandard,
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

/// Bundles one complete candidate theme direction (1 of 10 in the workbench).
@immutable
final class const DesignThemePreset({
  /// Stable slug identifier (e.g., `crisp-editorial`).
  required final String id,

  /// Human-readable display title shown in the 10-theme selector.
  required final String name,

  /// One-line summary of the preset's aesthetic character and density.
  required final String tagline,

  /// Semantic Material 3 light [ColorScheme].
  required final ColorScheme lightScheme,

  /// Semantic Material 3 dark [ColorScheme].
  required final ColorScheme darkScheme,

  /// Structural geometry, border, spacing, and motion tokens.
  required final AppDesignTokens tokens,

  /// Optional font family override applied across the preset's [TextTheme].
  final String? fontFamily,

  /// Weight applied to display, headline, and title roles.
  final FontWeight headingWeight = FontWeight.w700,

  /// Letter-spacing applied to display and headline roles.
  final double headingLetterSpacing = -0.3,
}) {
  /// Creates a named candidate theme preset spanning light and dark modes.
  this;

  /// Builds a complete Material 3 [ThemeData] for [brightness] and [platform].
  ThemeData buildThemeData({
    required Brightness brightness,
    TargetPlatform? platform,
  }) {
    final scheme = brightness == Brightness.dark ? darkScheme : lightScheme;
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      platform: platform,
    );
    final textTheme = base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: headingWeight,
        letterSpacing: headingLetterSpacing,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: headingWeight,
        letterSpacing: headingLetterSpacing * 0.5,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );
    final borderSide = tokens.borderWidth > 0
        ? BorderSide(color: scheme.outlineVariant, width: tokens.borderWidth)
        : BorderSide.none;

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[tokens],
      cardTheme: CardThemeData(
        elevation: tokens.cardElevation,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          side: borderSide,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: scheme.outline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
        ),
      ),
    );
  }
}

/// Interactive component state simulated across the workbench catalog.
enum WorkbenchComponentState {
  /// Standard interactive resting state.
  idle('Idle'),

  /// In-flight async or skeleton loading state.
  loading('Loading'),

  /// Non-interactive disabled state.
  disabled('Disabled'),

  /// Validation or submission failure state.
  error('Error'),

  /// Degraded offline / cached connectivity state.
  offline('Offline');

  const WorkbenchComponentState(this.label);

  /// Short label displayed in the inspector segmented selector.
  final String label;
}

/// Computes the WCAG 2.1 contrast ratio (`1.0` to `21.0`) between two colors.
double wcagContrastRatio(Color foreground, Color background) {
  final lumA = _relativeLuminance(foreground);
  final lumB = _relativeLuminance(background);
  final lighter = math.max(lumA, lumB);
  final darker = math.min(lumA, lumB);
  return (lighter + 0.05) / (darker + 0.05);
}

double _relativeLuminance(Color color) {
  double linearize(double channel) {
    if (channel <= 0.03928) {
      return channel / 12.92;
    }
    return math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linearize(color.r) +
      0.7152 * linearize(color.g) +
      0.0722 * linearize(color.b);
}

/// Signature for building the catalog body inside [DesignSystemWorkbenchScreen].
typedef WorkbenchCatalogBuilder = Widget Function({
  required BuildContext context,
  required DesignThemePreset activePreset,
  required WorkbenchComponentState simulatedState,
});

/// Zero-dependency interactive workbench screen for comparing 10 theme presets
/// and judging the shared component catalog across states, text scales,
/// brightness modes, viewport widths, and target platforms.
final class const DesignSystemWorkbenchScreen({
  /// Candidate theme presets available in the live switcher (target: 10).
  required final List<DesignThemePreset> presets,

  /// Builder rendering the 7-section component catalog under the active theme.
  required final WorkbenchCatalogBuilder catalogBuilder,

  /// Index of the initially selected theme preset.
  final int initialPresetIndex = 0,
  super.key,
}) extends StatefulWidget {
  /// Creates a [DesignSystemWorkbenchScreen] requiring at least one preset
  /// (typically 10 distinct presets during Milestone 0 theme exploration).
  this;

  @override
  State<DesignSystemWorkbenchScreen> createState() =>
      _DesignSystemWorkbenchScreenState();
}

class _DesignSystemWorkbenchScreenState
    extends State<DesignSystemWorkbenchScreen> {
  late int _presetIndex;
  Brightness _brightness = Brightness.light;
  WorkbenchComponentState _componentState = WorkbenchComponentState.idle;
  double _textScale = 1.0;
  double? _maxViewportWidth;
  TargetPlatform _platform = TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    assert(
      widget.presets.isNotEmpty,
      'Provide at least one DesignThemePreset.',
    );
    _presetIndex = widget.initialPresetIndex.clamp(
      0,
      widget.presets.length - 1,
    );
  }

  void _stepPreset(int delta) {
    setState(() {
      _presetIndex =
          (_presetIndex + delta + widget.presets.length) %
          widget.presets.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final preset = widget.presets[_presetIndex];
    final previewTheme = preset.buildThemeData(
      brightness: _brightness,
      platform: _platform,
    );
    final mediaQuery = MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(_textScale));

    return Theme(
      data: previewTheme,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            '${_presetIndex + 1}/${widget.presets.length}: ${preset.name}',
            overflow: TextOverflow.ellipsis,
          ),
          actions: <Widget>[
            IconButton(
              tooltip: 'Previous theme',
              onPressed: () => _stepPreset(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Next theme',
              onPressed: () => _stepPreset(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: EdgeInsets.all(preset.tokens.spacingUnit * 2),
            children: <Widget>[
              _WorkbenchInspectorBar(
                presets: widget.presets,
                selectedIndex: _presetIndex,
                brightness: _brightness,
                componentState: _componentState,
                textScale: _textScale,
                maxViewportWidth: _maxViewportWidth,
                platform: _platform,
                onPresetChanged: (int index) =>
                    setState(() => _presetIndex = index),
                onBrightnessChanged: (Brightness next) =>
                    setState(() => _brightness = next),
                onStateChanged: (WorkbenchComponentState next) =>
                    setState(() => _componentState = next),
                onTextScaleChanged: (double next) =>
                    setState(() => _textScale = next),
                onViewportChanged: (double? width) =>
                    setState(() => _maxViewportWidth = width),
                onPlatformChanged: (TargetPlatform next) =>
                    setState(() => _platform = next),
              ),
              SizedBox(height: preset.tokens.spacingUnit * 2),
              MediaQuery(
                data: mediaQuery,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: _maxViewportWidth ?? 960,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _PresetSummaryCard(preset: preset),
                        SizedBox(height: preset.tokens.spacingUnit * 2),
                        // Use Builder so catalogBuilder receives a BuildContext
                        // below both Theme(previewTheme) and MediaQuery(mediaQuery).
                        Builder(
                          builder: (BuildContext previewContext) =>
                              widget.catalogBuilder(
                                context: previewContext,
                                activePreset: preset,
                                simulatedState: _componentState,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class const _WorkbenchInspectorBar({
  required final List<DesignThemePreset> presets,
  required final int selectedIndex,
  required final Brightness brightness,
  required final WorkbenchComponentState componentState,
  required final double textScale,
  required final double? maxViewportWidth,
  required final TargetPlatform platform,
  required final ValueChanged<int> onPresetChanged,
  required final ValueChanged<Brightness> onBrightnessChanged,
  required final ValueChanged<WorkbenchComponentState> onStateChanged,
  required final ValueChanged<double> onTextScaleChanged,
  required final ValueChanged<double?> onViewportChanged,
  required final ValueChanged<TargetPlatform> onPlatformChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = AppDesignTokens.of(context);
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 210),
              child: DropdownButton<int>(
                isExpanded: true,
                value: selectedIndex,
                onChanged: (int? idx) {
                  if (idx != null) {
                    onPresetChanged(idx);
                  }
                },
                items: List<DropdownMenuItem<int>>.generate(
                  presets.length,
                  (int i) => DropdownMenuItem<int>(
                    value: i,
                    child: Text(
                      '${i + 1}. ${presets[i].name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('Light'),
                  selected: brightness == Brightness.light,
                  onSelected: (bool selected) {
                    if (selected) {
                      onBrightnessChanged(Brightness.light);
                    }
                  },
                ),
                ChoiceChip(
                  label: const Text('Dark'),
                  selected: brightness == Brightness.dark,
                  onSelected: (bool selected) {
                    if (selected) {
                      onBrightnessChanged(Brightness.dark);
                    }
                  },
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: DropdownButton<WorkbenchComponentState>(
                isExpanded: true,
                value: componentState,
                onChanged: (WorkbenchComponentState? next) {
                  if (next != null) {
                    onStateChanged(next);
                  }
                },
                items: WorkbenchComponentState.values
                    .map(
                      (WorkbenchComponentState s) =>
                          DropdownMenuItem<WorkbenchComponentState>(
                            value: s,
                            child: Text(
                              'State: ${s.label}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                    )
                    .toList(),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 165),
              child: DropdownButton<double?>(
                isExpanded: true,
                value: maxViewportWidth,
                onChanged: onViewportChanged,
                items: const <DropdownMenuItem<double?>>[
                  DropdownMenuItem<double?>(
                    value: null,
                    child: Text('Width: Full', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem<double?>(
                    value: 390,
                    child: Text(
                      'Width: 390px',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem<double?>(
                    value: 768,
                    child: Text(
                      'Width: 768px',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 185),
              child: DropdownButton<TargetPlatform>(
                isExpanded: true,
                value: platform,
                onChanged: (TargetPlatform? next) {
                  if (next != null) {
                    onPlatformChanged(next);
                  }
                },
                items: const <DropdownMenuItem<TargetPlatform>>[
                  DropdownMenuItem<TargetPlatform>(
                    value: TargetPlatform.iOS,
                    child: Text(
                      'Platform: iOS',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem<TargetPlatform>(
                    value: TargetPlatform.android,
                    child: Text(
                      'Platform: Android',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem<TargetPlatform>(
                    value: TargetPlatform.macOS,
                    child: Text(
                      'Platform: macOS',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text('Text ${(textScale * 100).round()}%'),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Slider(
                    value: textScale,
                    min: 1.0,
                    max: 2.0,
                    divisions: 4,
                    label: '${(textScale * 100).round()}%',
                    onChanged: onTextScaleChanged,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

final class const _PresetSummaryCard({required final DesignThemePreset preset})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textRatio = wcagContrastRatio(scheme.onSurface, scheme.surface);
    final primaryRatio = wcagContrastRatio(scheme.onPrimary, scheme.primary);
    final tokens = preset.tokens;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(tokens.spacingUnit * 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(preset.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(preset.tagline, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Chip(label: Text('Radius: ${tokens.radiusMd.round()}px')),
                Chip(label: Text('Border: ${tokens.borderWidth}px')),
                Chip(label: Text('Spacing: ${tokens.spacingUnit}px')),
                Chip(
                  label: Text(
                    'Surface Contrast: ${textRatio.toStringAsFixed(1)}:1 '
                    '(${textRatio >= 4.5 ? "AA Pass" : "Check"})',
                  ),
                ),
                Chip(
                  label: Text(
                    'Primary CTA: ${primaryRatio.toStringAsFixed(1)}:1 '
                    '(${primaryRatio >= 4.5 ? "AA Pass" : "Check"})',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
