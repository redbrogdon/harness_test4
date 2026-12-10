import 'package:material_ui/material_ui.dart';

import '../../../utils/modal_safety.dart';
import '../themes/app_theme.dart';
import '../themes/design_tokens.dart';
import '../themes/theme_presets.dart';
import '../ui/app_button.dart';
import '../ui/app_card.dart';
import '../ui/app_status_badge.dart';
import '../ui/app_text_field.dart';
import '../ui/launcher_icon_preview.dart';
import '../ui/todo_hero_preview.dart';

/// Interactive component state simulated across the design system workbench.
enum WorkbenchComponentState {
  /// Standard resting interactive state.
  idle('Idle'),

  /// In-flight loading / skeleton placeholder state.
  loading('Loading'),

  /// Non-interactive disabled state.
  disabled('Disabled'),

  /// Inline validation and banner error state.
  error('Error'),

  /// Degraded / offline cached indicator state.
  offline('Offline');

  const WorkbenchComponentState(this.label);

  /// Short human-readable label displayed in the inspector bar.
  final String label;
}

/// Interactive zero-dependency `/dev/design-system` workbench allowing live
/// comparison of all 10 multi-axis Todo themes across Light/Dark brightness,
/// UX states, `100%`–`200%` text scaling, viewport frames, and platforms.
final class const DesignSystemWorkbenchScreen({
  /// Candidate theme presets exposed in the switcher (defaults to all 10).
  final List<DesignThemePreset> presets = kThemePresets,

  /// Initial preset index displayed on open.
  final int initialPresetIndex = 0,
  super.key,
}) extends StatefulWidget {
  /// Creates a [DesignSystemWorkbenchScreen].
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
  bool _switchValue = true;
  bool _checkboxValue = true;
  int _selectedFilterIndex = 0;

  @override
  void initState() {
    super.initState();
    assert(
      widget.presets.isNotEmpty,
      'DesignSystemWorkbenchScreen requires at least one DesignThemePreset.',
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

  Future<void> _openPreviewDialog(BuildContext dialogHostContext) async {
    if (!canOpenModalFrom(dialogHostContext)) {
      return;
    }
    await showDialog<void>(
      context: dialogHostContext,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Clear completed tasks?'),
          content: const Text(
            'This removes 2 completed tasks from your list. '
            'You can restore them immediately with Undo.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => popOwnModalRoute<void>(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => popOwnModalRoute<void>(dialogContext),
              child: const Text('Clear'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openPreviewBottomSheet(BuildContext sheetHostContext) async {
    if (!canOpenModalFrom(sheetHostContext)) {
      return;
    }
    await showModalBottomSheet<void>(
      context: sheetHostContext,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        final AppDesignTokens tokens = AppDesignTokens.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceMd,
              tokens.spaceLg,
              tokens.spaceMd,
              tokens.spaceLg + MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'New task',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                SizedBox(height: tokens.spaceMd),
                const AppTextField(
                  label: 'Task title',
                  hintText: 'What needs to be done?',
                ),
                SizedBox(height: tokens.spaceMd),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: tokens.spaceSm,
                  runSpacing: tokens.spaceSm,
                  children: <Widget>[
                    AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.outline,
                      onPressed: () => popOwnModalRoute<void>(sheetContext),
                    ),
                    AppButton(
                      label: 'Add task',
                      icon: Icons.add,
                      variant: AppButtonVariant.primary,
                      onPressed: () => popOwnModalRoute<void>(sheetContext),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final DesignThemePreset preset = widget.presets[_presetIndex];
    final ThemeData previewTheme = buildThemeData(
      preset: preset,
      brightness: _brightness,
      platform: _platform,
    );
    final MediaQueryData scaledMediaQuery = MediaQuery.of(context)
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
            padding: EdgeInsets.all(preset.tokens.spaceMd),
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
              SizedBox(height: preset.tokens.spaceMd),
              MediaQuery(
                data: scaledMediaQuery,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: _maxViewportWidth ?? 960,
                    ),
                    child: Builder(
                      builder: (BuildContext previewContext) {
                        return _WorkbenchCatalogBody(
                          preset: preset,
                          simulatedState: _componentState,
                          switchValue: _switchValue,
                          checkboxValue: _checkboxValue,
                          selectedFilterIndex: _selectedFilterIndex,
                          onSwitchChanged: (bool value) =>
                              setState(() => _switchValue = value),
                          onCheckboxChanged: (bool value) =>
                              setState(() => _checkboxValue = value),
                          onFilterSelected: (int index) =>
                              setState(() => _selectedFilterIndex = index),
                          onOpenDialog: () =>
                              _openPreviewDialog(previewContext),
                          onOpenBottomSheet: () =>
                              _openPreviewBottomSheet(previewContext),
                        );
                      },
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
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return AppCard(
      backgroundColor: scheme.surfaceContainerLow,
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceMd,
        vertical: tokens.spaceSm + 4,
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: DropdownButton<int>(
              isExpanded: true,
              value: selectedIndex,
              onChanged: (int? index) {
                if (index != null) {
                  onPresetChanged(index);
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
            constraints: const BoxConstraints(maxWidth: 175),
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
                    (WorkbenchComponentState state) =>
                        DropdownMenuItem<WorkbenchComponentState>(
                          value: state,
                          child: Text(
                            'State: ${state.label}',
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
                  child: Text('Width: 390px', overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem<double?>(
                  value: 768,
                  child: Text('Width: 768px', overflow: TextOverflow.ellipsis),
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
                  child: Text('Platform: iOS', overflow: TextOverflow.ellipsis),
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
                constraints: const BoxConstraints(maxWidth: 150),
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
    );
  }
}

final class const _WorkbenchCatalogBody({
  required final DesignThemePreset preset,
  required final WorkbenchComponentState simulatedState,
  required final bool switchValue,
  required final bool checkboxValue,
  required final int selectedFilterIndex,
  required final ValueChanged<bool> onSwitchChanged,
  required final ValueChanged<bool> onCheckboxChanged,
  required final ValueChanged<int> onFilterSelected,
  required final VoidCallback onOpenDialog,
  required final VoidCallback onOpenBottomSheet,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final bool isDisabled = simulatedState == WorkbenchComponentState.disabled;
    final bool isLoading = simulatedState == WorkbenchComponentState.loading;
    final bool isError = simulatedState == WorkbenchComponentState.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _PresetOverviewCard(preset: preset),
        SizedBox(height: tokens.spaceLg),
        _PaletteTypographyIconsSection(preset: preset),
        SizedBox(height: tokens.spaceLg),
        _ButtonsActionsSection(isDisabled: isDisabled, isLoading: isLoading),
        SizedBox(height: tokens.spaceLg),
        _InputsControlsSection(
          isDisabled: isDisabled,
          isError: isError,
          switchValue: switchValue,
          checkboxValue: checkboxValue,
          selectedFilterIndex: selectedFilterIndex,
          onSwitchChanged: onSwitchChanged,
          onCheckboxChanged: onCheckboxChanged,
          onFilterSelected: onFilterSelected,
        ),
        SizedBox(height: tokens.spaceLg),
        const _SurfacesCardsBadgesSection(),
        SizedBox(height: tokens.spaceLg),
        _FeedbackStatesSection(
          simulatedState: simulatedState,
          onOpenDialog: onOpenDialog,
          onOpenBottomSheet: onOpenBottomSheet,
        ),
        SizedBox(height: tokens.spaceLg),
        const _AdaptiveNavigationSection(),
        SizedBox(height: tokens.spaceLg),
        _DomainHeroSection(
          isDisabled: isDisabled,
          isLoading: isLoading,
          isError: isError,
        ),
      ],
    );
  }
}

final class const _SectionHeader({
  required final String indexLabel,
  required final String title,
  required final String subtitle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Semantics(
      header: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppStatusBadge(label: indexLabel, tone: AppStatusTone.primary),
          const SizedBox(height: 6),
          Text(title, style: textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(subtitle, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}

final class const _PresetOverviewCard({required final DesignThemePreset preset})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = preset.tokens;
    final double surfaceRatio = contrastRatio(scheme.onSurface, scheme.surface);
    final double primaryRatio = contrastRatio(scheme.onPrimary, scheme.primary);
    final double outlineRatio = contrastRatio(scheme.outline, scheme.surface);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(preset.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(preset.tagline, style: Theme.of(context).textTheme.bodyMedium),
          SizedBox(height: tokens.spaceMd),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: <Widget>[
              AppStatusBadge(label: 'Radius: ${tokens.radiusMd.round()}px'),
              AppStatusBadge(label: 'Border: ${tokens.borderWidth}px'),
              AppStatusBadge(
                label:
                    'Density: ${tokens.densityMultiplier.toStringAsFixed(2)}x',
              ),
              AppStatusBadge(
                label: 'Motion: ${tokens.motionStandard.inMilliseconds}ms',
              ),
              AppStatusBadge(
                label: 'Text ${surfaceRatio.toStringAsFixed(1)}:1 AA',
                tone: surfaceRatio >= 4.5
                    ? AppStatusTone.success
                    : AppStatusTone.error,
              ),
              AppStatusBadge(
                label: 'CTA ${primaryRatio.toStringAsFixed(1)}:1 AA',
                tone: primaryRatio >= 4.5
                    ? AppStatusTone.primary
                    : AppStatusTone.error,
              ),
              AppStatusBadge(
                label: 'Border ${outlineRatio.toStringAsFixed(1)}:1 UI',
                tone: outlineRatio >= 3.0
                    ? AppStatusTone.accent
                    : AppStatusTone.error,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final class const _PaletteTypographyIconsSection({
  required final DesignThemePreset preset,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SectionHeader(
          indexLabel: 'Section 1',
          title: 'Palette, Typography & Launcher Icons',
          subtitle:
              'Semantic color roles with live WCAG 2.1 AA contrast ratios, '
              'type hierarchy, and theme-matched Todo icon concepts.',
        ),
        SizedBox(height: tokens.spaceMd),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: <Widget>[
                  _ColorSwatchTile(
                    name: 'Primary',
                    background: scheme.primary,
                    foreground: scheme.onPrimary,
                  ),
                  _ColorSwatchTile(
                    name: 'Primary Ctnr',
                    background: scheme.primaryContainer,
                    foreground: scheme.onPrimaryContainer,
                  ),
                  _ColorSwatchTile(
                    name: 'Secondary',
                    background: scheme.secondary,
                    foreground: scheme.onSecondary,
                  ),
                  _ColorSwatchTile(
                    name: 'Surface',
                    background: scheme.surface,
                    foreground: scheme.onSurface,
                  ),
                  _ColorSwatchTile(
                    name: 'Card',
                    background: scheme.surfaceContainerLowest,
                    foreground: scheme.onSurface,
                  ),
                  _ColorSwatchTile(
                    name: 'Error',
                    background: scheme.error,
                    foreground: scheme.onError,
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
              const Divider(),
              SizedBox(height: tokens.spaceSm),
              Text(preset.typographySummary, style: textTheme.labelLarge),
              const SizedBox(height: 6),
              Text('Headline Small — Todo', style: textTheme.headlineSmall),
              Text('Title Medium — Task Details', style: textTheme.titleMedium),
              Text(
                'Body Large — Pick up sourdough & fresh herbs',
                style: textTheme.bodyLarge,
              ),
              Text(
                'Body Medium — Milk, eggs, and basil from the market.',
                style: textTheme.bodyMedium,
              ),
              Text(
                'Body Small — Updated 5 min ago • 3 tasks remaining',
                style: textTheme.bodySmall,
              ),
              SizedBox(height: tokens.spaceMd),
              const Divider(),
              SizedBox(height: tokens.spaceSm),
              Text('Launcher Icon Concepts', style: textTheme.titleMedium),
              SizedBox(height: tokens.spaceSm),
              const LauncherIconConceptPair(iconSize: 60),
            ],
          ),
        ),
      ],
    );
  }
}

final class const _ColorSwatchTile({
  required final String name,
  required final Color background,
  required final Color foreground,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final double ratio = contrastRatio(foreground, background);
    final String badge = ratio >= 4.5 ? 'AA' : 'Check';

    return Container(
      width: 132,
      padding: EdgeInsets.all(tokens.spaceSm + 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: foreground, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            '${ratio.toStringAsFixed(1)}:1 $badge',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}

final class const _ButtonsActionsSection({
  required final bool isDisabled,
  required final bool isLoading,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final VoidCallback? onTap = isDisabled ? null : () {};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SectionHeader(
          indexLabel: 'Section 2',
          title: 'Buttons & Actions',
          subtitle:
              'Primary, secondary, outline, destructive, and 48x48dp icon '
              'actions honoring Idle, Loading, and Disabled states.',
        ),
        SizedBox(height: tokens.spaceMd),
        AppCard(
          child: Wrap(
            spacing: tokens.spaceSm + 2,
            runSpacing: tokens.spaceSm + 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              AppButton(
                label: 'New task',
                icon: Icons.add,
                variant: AppButtonVariant.primary,
                isLoading: isLoading,
                onPressed: onTap,
              ),
              AppButton(
                label: 'Save changes',
                variant: AppButtonVariant.secondary,
                isLoading: isLoading,
                onPressed: onTap,
              ),
              AppButton(
                label: 'Cancel',
                variant: AppButtonVariant.outline,
                onPressed: onTap,
              ),
              AppButton(
                label: 'Delete task',
                icon: Icons.delete_outline,
                variant: AppButtonVariant.destructive,
                onPressed: onTap,
              ),
              IconButton.filledTonal(
                tooltip: 'Add task',
                onPressed: onTap,
                icon: const Icon(Icons.add_task),
              ),
              IconButton(
                tooltip: 'Delete task',
                onPressed: onTap,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class const _InputsControlsSection({
  required final bool isDisabled,
  required final bool isError,
  required final bool switchValue,
  required final bool checkboxValue,
  required final int selectedFilterIndex,
  required final ValueChanged<bool> onSwitchChanged,
  required final ValueChanged<bool> onCheckboxChanged,
  required final ValueChanged<int> onFilterSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    const List<String> filters = <String>[
      'All (5)',
      'Active (3)',
      'Completed (2)',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SectionHeader(
          indexLabel: 'Section 3',
          title: 'Inputs & Selection Controls',
          subtitle:
              'Accessible outline borders (>= 3:1 contrast), filter chips, '
              'checkboxes, and switches.',
        ),
        SizedBox(height: tokens.spaceMd),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppTextField(
                label: 'Task title',
                hintText: 'What needs to be done?',
                helperText: 'Up to 120 characters.',
                errorText: isError
                    ? 'Enter a title up to 120 characters.'
                    : null,
                prefixIcon: Icons.edit_note,
                enabled: !isDisabled,
              ),
              SizedBox(height: tokens.spaceMd),
              AppTextField(
                label: 'Search tasks',
                hintText: 'Filter by title or notes',
                prefixIcon: Icons.search,
                enabled: !isDisabled,
              ),
              SizedBox(height: tokens.spaceMd),
              Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: List<Widget>.generate(filters.length, (int index) {
                  return FilterChip(
                    label: Text(filters[index]),
                    selected: selectedFilterIndex == index,
                    onSelected: isDisabled
                        ? null
                        : (_) => onFilterSelected(index),
                  );
                }),
              ),
              SizedBox(height: tokens.spaceSm),
              Wrap(
                spacing: tokens.spaceMd,
                runSpacing: tokens.spaceSm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Checkbox(
                        value: checkboxValue,
                        onChanged: isDisabled
                            ? null
                            : (bool? value) =>
                                  onCheckboxChanged(value ?? false),
                      ),
                      const Text('Completed'),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Switch(
                        value: switchValue,
                        onChanged: isDisabled ? null : onSwitchChanged,
                      ),
                      const Text('Show notes'),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class const _SurfacesCardsBadgesSection() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SectionHeader(
          indexLabel: 'Section 4',
          title: 'Surfaces, Cards & Badges',
          subtitle:
              'Standard cards, selected interactive cards, semantic badges, '
              'and key-value metadata rows.',
        ),
        SizedBox(height: tokens.spaceMd),
        AppCard(
          onTap: () {},
          isSelected: true,
          semanticLabel: 'Selected task card preview',
          child: Row(
            children: <Widget>[
              const Icon(Icons.task_alt),
              SizedBox(width: tokens.spaceSm + 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Selected Task Card', style: textTheme.titleMedium),
                    Text(
                      'Highlights active detail selection in wide layouts.',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceSm + 2),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: const <Widget>[
                  AppStatusBadge(label: 'Neutral', tone: AppStatusTone.neutral),
                  AppStatusBadge(
                    label: 'Active',
                    tone: AppStatusTone.primary,
                    icon: Icons.radio_button_unchecked,
                  ),
                  AppStatusBadge(
                    label: 'Completed',
                    tone: AppStatusTone.success,
                    icon: Icons.check_circle_outline,
                  ),
                  AppStatusBadge(
                    label: 'Highlight',
                    tone: AppStatusTone.accent,
                  ),
                  AppStatusBadge(
                    label: 'Attention',
                    tone: AppStatusTone.error,
                    icon: Icons.error_outline,
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
              const Divider(),
              SizedBox(height: tokens.spaceSm),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: tokens.spaceMd,
                runSpacing: tokens.spaceXs,
                children: <Widget>[
                  Text('Created', style: textTheme.bodySmall),
                  Text('Today at 9:30 AM', style: textTheme.bodyMedium),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class const _FeedbackStatesSection({
  required final WorkbenchComponentState simulatedState,
  required final VoidCallback onOpenDialog,
  required final VoidCallback onOpenBottomSheet,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SectionHeader(
          indexLabel: 'Section 5',
          title: 'All 5 UX Feedback States & Modals',
          subtitle:
              'Skeleton loading, empty first-run CTA, retryable error banner, '
              'offline/degraded notice, and route-safe dialog/sheet triggers.',
        ),
        SizedBox(height: tokens.spaceMd),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Loading Skeleton', style: textTheme.titleMedium),
              SizedBox(height: tokens.spaceSm),
              _SkeletonBar(widthFactor: 0.72, color: scheme.surfaceContainer),
              SizedBox(height: tokens.spaceXs + 2),
              _SkeletonBar(widthFactor: 0.48, color: scheme.surfaceContainer),
              SizedBox(height: tokens.spaceMd),
              const Divider(),
              SizedBox(height: tokens.spaceMd),
              Column(
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      Icons.checklist_rounded,
                      size: 36,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Plan your day with ease',
                    style: textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Capture tasks as they come to mind and check them off '
                    'at your own pace.',
                    style: textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: tokens.spaceSm + 4),
                  AppButton(
                    label: 'Add your first task',
                    icon: Icons.add,
                    onPressed: () {},
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
              AppCard(
                backgroundColor: scheme.errorContainer,
                padding: EdgeInsets.all(tokens.spaceSm + 4),
                child: Wrap(
                  spacing: tokens.spaceSm,
                  runSpacing: tokens.spaceSm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Icon(Icons.error_outline, color: scheme.onErrorContainer),
                    Text(
                      'Could not save changes on this device. Please try again.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ],
                ),
              ),
              if (simulatedState == WorkbenchComponentState.offline ||
                  simulatedState == WorkbenchComponentState.idle) ...<Widget>[
                SizedBox(height: tokens.spaceSm + 2),
                AppCard(
                  backgroundColor: scheme.secondaryContainer,
                  padding: EdgeInsets.all(tokens.spaceSm + 4),
                  child: Wrap(
                    spacing: tokens.spaceSm,
                    runSpacing: tokens.spaceSm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.offline_pin_outlined,
                        color: scheme.onSecondaryContainer,
                      ),
                      Text(
                        'Offline / local recovery preview: all edits stay safe '
                        'on this device.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: tokens.spaceMd),
              Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: <Widget>[
                  AppButton(
                    label: 'Preview Dialog',
                    variant: AppButtonVariant.secondary,
                    onPressed: onOpenDialog,
                  ),
                  AppButton(
                    label: 'Preview Bottom Sheet',
                    variant: AppButtonVariant.outline,
                    onPressed: onOpenBottomSheet,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class const _SkeletonBar({
  required final double widthFactor,
  required final Color color,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: 14,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
      ),
    );
  }
}

final class const _AdaptiveNavigationSection() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SectionHeader(
          indexLabel: 'Section 6',
          title: 'Adaptive Navigation Preview',
          subtitle:
              'Compact mobile destinations alongside medium/expanded '
              'navigation rail surfaces.',
        ),
        SizedBox(height: tokens.spaceMd),
        AppCard(
          padding: EdgeInsets.all(tokens.spaceSm + 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(tokens.radiusSm),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceSm,
                    vertical: tokens.spaceSm,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceAround,
                    spacing: tokens.spaceSm,
                    runSpacing: tokens.spaceSm,
                    children: const <Widget>[
                      _NavDestinationPreview(
                        icon: Icons.inbox_rounded,
                        label: 'All',
                        selected: true,
                      ),
                      _NavDestinationPreview(
                        icon: Icons.radio_button_unchecked,
                        label: 'Active',
                        selected: false,
                      ),
                      _NavDestinationPreview(
                        icon: Icons.check_circle_outline,
                        label: 'Completed',
                        selected: false,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class const _NavDestinationPreview({
  required final IconData icon,
  required final String label,
  required final bool selected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final Color fg = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceMd,
        vertical: tokens.spaceXs + 4,
      ),
      decoration: BoxDecoration(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(tokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}

final class const _DomainHeroSection({
  required final bool isDisabled,
  required final bool isLoading,
  required final bool isError,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SectionHeader(
          indexLabel: 'Section 7',
          title: 'Domain Hero Slice — Todo App',
          subtitle:
              'Authentic miniature Todo workspace combining active tasks, '
              'completed strikethrough, filter pills, quick add, and CTAs.',
        ),
        SizedBox(height: tokens.spaceMd),
        AppCard(
          backgroundColor: Theme.of(context).colorScheme.surface,
          child: TodoHeroPreview(
            disabled: isDisabled,
            loading: isLoading,
            showValidationError: isError,
          ),
        ),
      ],
    );
  }
}
