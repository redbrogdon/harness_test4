/**
 * Canonical zero-dependency React + TypeScript 10-Theme & Component Workbench.
 * Copy and adapt into `apps/<app_name>/src/shared/workbench/` during Milestone 0
 * (`_agents/skills/design-system-workbench/SKILL.md`), mounting `/dev/design-system`
 * strictly behind `import.meta.env.DEV` (Vite) or `process.env.NODE_ENV === 'development'` (Next.js).
 */

import React, { useState, type CSSProperties, type ReactNode } from 'react';

/** Brightness mode toggled inside the workbench inspector. */
export type ThemeBrightness = 'light' | 'dark';

/** Simulated interactive state broadcast to all catalog showcase items. */
export type WorkbenchComponentState =
  | 'idle'
  | 'loading'
  | 'disabled'
  | 'error'
  | 'offline';

/** Semantic color roles required by both light and dark palettes. */
export interface SemanticPalette {
  readonly background: string;
  readonly surface: string;
  readonly surfaceAlt: string;
  readonly text: string;
  readonly textMuted: string;
  readonly primary: string;
  readonly onPrimary: string;
  readonly secondary: string;
  readonly border: string;
  readonly error: string;
  readonly onError: string;
}

/** Structural geometry, typography, spacing, and motion tokens for a theme. */
export interface DesignStructureTokens {
  readonly headingFont: string;
  readonly bodyFont: string;
  readonly headingWeight: number;
  readonly headingTracking: string;
  readonly radiusSmPx: number;
  readonly radiusMdPx: number;
  readonly radiusLgPx: number;
  readonly borderWidthPx: number;
  readonly shadowCss: string;
  readonly spaceUnitPx: number;
  readonly motionStandardMs: number;
}

/** Complete candidate theme definition (1 of 10 in the workbench lineup). */
export interface DesignThemePreset {
  readonly id: string;
  readonly name: string;
  readonly tagline: string;
  readonly light: SemanticPalette;
  readonly dark: SemanticPalette;
  readonly structure: DesignStructureTokens;
}

/** Props passed to the application-specific catalog showcase render function. */
export interface CatalogRenderContext {
  readonly preset: DesignThemePreset;
  readonly palette: SemanticPalette;
  readonly brightness: ThemeBrightness;
  readonly simulatedState: WorkbenchComponentState;
}

/** Props accepted by {@link DesignSystemWorkbench}. */
export interface DesignSystemWorkbenchProps {
  readonly presets: readonly DesignThemePreset[];
  readonly initialPresetIndex?: number;
  readonly renderCatalog: (ctx: CatalogRenderContext) => ReactNode;
}

function parseHexChannel(hex: string, offset: number): number {
  const value = Number.parseInt(hex.slice(offset, offset + 2), 16) / 255;
  return value <= 0.03928 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
}

/**
 * Computes the WCAG 2.1 contrast ratio (`1.0` to `21.0`) between two `#RRGGBB` hex colors.
 */
export function wcagContrastRatio(foregroundHex: string, backgroundHex: string): number {
  const fg = foregroundHex.replace('#', '');
  const bg = backgroundHex.replace('#', '');
  if (fg.length !== 6 || bg.length !== 6) {
    return 1;
  }
  const lumFg =
    0.2126 * parseHexChannel(fg, 0) +
    0.7152 * parseHexChannel(fg, 2) +
    0.0722 * parseHexChannel(fg, 4);
  const lumBg =
    0.2126 * parseHexChannel(bg, 0) +
    0.7152 * parseHexChannel(bg, 2) +
    0.0722 * parseHexChannel(bg, 4);
  const lighter = Math.max(lumFg, lumBg);
  const darker = Math.min(lumFg, lumBg);
  return (lighter + 0.05) / (darker + 0.05);
}

/**
 * Converts a {@link DesignThemePreset} and brightness mode into scoped `--ds-*` CSS variables.
 */
export function buildThemeCssVariables(options: {
  readonly preset: DesignThemePreset;
  readonly brightness: ThemeBrightness;
  readonly fontScale: number;
}): CSSProperties {
  const { preset, brightness, fontScale } = options;
  const palette = brightness === 'dark' ? preset.dark : preset.light;
  const s = preset.structure;

  return {
    '--ds-bg': palette.background,
    '--ds-surface': palette.surface,
    '--ds-surface-alt': palette.surfaceAlt,
    '--ds-text': palette.text,
    '--ds-text-muted': palette.textMuted,
    '--ds-primary': palette.primary,
    '--ds-on-primary': palette.onPrimary,
    '--ds-secondary': palette.secondary,
    '--ds-border': palette.border,
    '--ds-error': palette.error,
    '--ds-on-error': palette.onError,
    '--ds-font-heading': s.headingFont,
    '--ds-font-body': s.bodyFont,
    '--ds-heading-weight': String(s.headingWeight),
    '--ds-heading-tracking': s.headingTracking,
    '--ds-radius-sm': `${s.radiusSmPx}px`,
    '--ds-radius-md': `${s.radiusMdPx}px`,
    '--ds-radius-lg': `${s.radiusLgPx}px`,
    '--ds-border-width': `${s.borderWidthPx}px`,
    '--ds-shadow': s.shadowCss,
    '--ds-space': `${s.spaceUnitPx}px`,
    '--ds-motion-ms': `${s.motionStandardMs}ms`,
    backgroundColor: palette.background,
    color: palette.text,
    fontFamily: s.bodyFont,
    fontSize: `${Math.round(fontScale * 100)}%`,
    minHeight: '100vh',
    transition: `background-color ${s.motionStandardMs}ms ease, color ${s.motionStandardMs}ms ease`,
  } as CSSProperties;
}

interface WorkbenchInspectorHeaderProps {
  readonly presets: readonly DesignThemePreset[];
  readonly presetIndex: number;
  readonly palette: SemanticPalette;
  readonly brightness: ThemeBrightness;
  readonly simulatedState: WorkbenchComponentState;
  readonly fontScale: number;
  readonly viewportWidth: string;
  readonly onStepPreset: (delta: number) => void;
  readonly onSelectPreset: (index: number) => void;
  readonly onToggleBrightness: () => void;
  readonly onSelectState: (state: WorkbenchComponentState) => void;
  readonly onSelectViewport: (width: string) => void;
  readonly onChangeFontScale: (scale: number) => void;
}

function WorkbenchInspectorHeader(props: WorkbenchInspectorHeaderProps): React.JSX.Element {
  const {
    presets,
    presetIndex,
    palette,
    brightness,
    simulatedState,
    fontScale,
    viewportWidth,
    onStepPreset,
    onSelectPreset,
    onToggleBrightness,
    onSelectState,
    onSelectViewport,
    onChangeFontScale,
  } = props;

  return (
    <header
      aria-label="Design workbench inspector"
      style={{
        position: 'sticky',
        top: 0,
        zIndex: 20,
        backgroundColor: palette.surfaceAlt,
        borderBottom: `1px solid ${palette.border}`,
        padding: '12px 16px',
        display: 'flex',
        flexWrap: 'wrap',
        gap: '12px',
        alignItems: 'center',
      }}
    >
      <strong>
        Workbench ({presetIndex + 1}/{presets.length})
      </strong>
      <button
        type="button"
        aria-label="Previous theme"
        onClick={() => onStepPreset(-1)}
        style={{ minWidth: 44, minHeight: 44 }}
      >
        &larr;
      </button>
      <label>
        <span style={{ marginRight: 6 }}>Theme:</span>
        <select
          value={presetIndex}
          onChange={(e) => onSelectPreset(Number(e.target.value))}
          style={{ minHeight: 44 }}
        >
          {presets.map((p, idx) => (
            <option key={p.id} value={idx}>
              {idx + 1}. {p.name}
            </option>
          ))}
        </select>
      </label>
      <button
        type="button"
        aria-label="Next theme"
        onClick={() => onStepPreset(1)}
        style={{ minWidth: 44, minHeight: 44 }}
      >
        &rarr;
      </button>
      <button
        type="button"
        onClick={onToggleBrightness}
        style={{ minHeight: 44, padding: '0 12px' }}
      >
        Mode: {brightness === 'light' ? 'Light' : 'Dark'}
      </button>
      <label>
        <span style={{ marginRight: 6 }}>State:</span>
        <select
          value={simulatedState}
          onChange={(e) => onSelectState(e.target.value as WorkbenchComponentState)}
          style={{ minHeight: 44 }}
        >
          <option value="idle">Idle</option>
          <option value="loading">Loading</option>
          <option value="disabled">Disabled</option>
          <option value="error">Error</option>
          <option value="offline">Offline</option>
        </select>
      </label>
      <label>
        <span style={{ marginRight: 6 }}>Viewport:</span>
        <select
          value={viewportWidth}
          onChange={(e) => onSelectViewport(e.target.value)}
          style={{ minHeight: 44 }}
        >
          <option value="100%">Full Width</option>
          <option value="390px">Mobile (390px)</option>
          <option value="768px">Tablet (768px)</option>
        </select>
      </label>
      <label style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
        <span>Text {Math.round(fontScale * 100)}%</span>
        <input
          type="range"
          min={1.0}
          max={2.0}
          step={0.25}
          value={fontScale}
          onChange={(e) => onChangeFontScale(Number(e.target.value))}
        />
      </label>
    </header>
  );
}

function PresetSummaryBanner(props: {
  readonly preset: DesignThemePreset;
  readonly palette: SemanticPalette;
}): React.JSX.Element {
  const { preset, palette } = props;
  const textContrast = wcagContrastRatio(palette.text, palette.surface);
  const primaryContrast = wcagContrastRatio(palette.onPrimary, palette.primary);

  return (
    <section
      aria-label="Active theme summary"
      style={{
        backgroundColor: palette.surface,
        border: `${preset.structure.borderWidthPx}px solid ${palette.border}`,
        borderRadius: `${preset.structure.radiusMdPx}px`,
        boxShadow: preset.structure.shadowCss,
        padding: `${preset.structure.spaceUnitPx * 2}px`,
        marginBottom: `${preset.structure.spaceUnitPx * 2}px`,
      }}
    >
      <h1
        style={{
          margin: '0 0 6px 0',
          fontFamily: preset.structure.headingFont,
          fontWeight: preset.structure.headingWeight,
          letterSpacing: preset.structure.headingTracking,
        }}
      >
        {preset.name}
      </h1>
      <p style={{ margin: '0 0 12px 0', color: palette.textMuted }}>{preset.tagline}</p>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, fontSize: '0.875rem' }}>
        <span>Radius: {preset.structure.radiusMdPx}px</span>
        <span>&bull;</span>
        <span>Border: {preset.structure.borderWidthPx}px</span>
        <span>&bull;</span>
        <span>
          Text Contrast: {textContrast.toFixed(1)}:1 ({textContrast >= 4.5 ? 'AA Pass' : 'Check'})
        </span>
        <span>&bull;</span>
        <span>
          Primary CTA: {primaryContrast.toFixed(1)}:1 (
          {primaryContrast >= 4.5 ? 'AA Pass' : 'Check'})
        </span>
      </div>
    </section>
  );
}

/**
 * Zero-dependency interactive Design System Workbench allowing side-by-side
 * evaluation of 10 candidate themes across brightness, states, font scale, and viewports.
 */
export function DesignSystemWorkbench({
  presets,
  initialPresetIndex = 0,
  renderCatalog,
}: DesignSystemWorkbenchProps): React.JSX.Element {
  const safeInitial = Math.min(Math.max(initialPresetIndex, 0), Math.max(presets.length - 1, 0));
  const [presetIndex, setPresetIndex] = useState<number>(safeInitial);
  const [brightness, setBrightness] = useState<ThemeBrightness>('light');
  const [simulatedState, setSimulatedState] = useState<WorkbenchComponentState>('idle');
  const [fontScale, setFontScale] = useState<number>(1.0);
  const [viewportWidth, setViewportWidth] = useState<string>('100%');

  const activePreset = presets[presetIndex];
  if (!activePreset) {
    return <main style={{ padding: 24 }}>No design theme presets configured.</main>;
  }

  const palette = brightness === 'dark' ? activePreset.dark : activePreset.light;
  const stepPreset = (delta: number): void => {
    setPresetIndex((curr) => (curr + delta + presets.length) % presets.length);
  };

  return (
    <div style={buildThemeCssVariables({ preset: activePreset, brightness, fontScale })}>
      <WorkbenchInspectorHeader
        presets={presets}
        presetIndex={presetIndex}
        palette={palette}
        brightness={brightness}
        simulatedState={simulatedState}
        fontScale={fontScale}
        viewportWidth={viewportWidth}
        onStepPreset={stepPreset}
        onSelectPreset={setPresetIndex}
        onToggleBrightness={() => setBrightness((b) => (b === 'light' ? 'dark' : 'light'))}
        onSelectState={setSimulatedState}
        onSelectViewport={setViewportWidth}
        onChangeFontScale={setFontScale}
      />
      <main
        style={{
          maxWidth: viewportWidth,
          margin: '0 auto',
          padding: `${activePreset.structure.spaceUnitPx * 2}px`,
        }}
      >
        <PresetSummaryBanner preset={activePreset} palette={palette} />
        {renderCatalog({ preset: activePreset, palette, brightness, simulatedState })}
      </main>
    </div>
  );
}
