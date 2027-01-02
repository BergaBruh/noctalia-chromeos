import {
  alphaBlend,
  generateCorePalettes,
  generateHarmonizedPalettes,
  generateSparklePalettes,
  hexToRgb,
  normalizeSeedColor,
  rgbToHct,
  rgbToHex,
  rgbToHexAlpha,
  rgbToHsvHue,
  rgbToRgbaString,
  TonalPalette,
  wcagCheck,
} from "./hct.ts";
import type {
  ChromeOSThemeConfig,
  CrosRefPalettes,
  HighlightBorderStrokes,
  NoctaliaPaletteV2,
  NoctaliaPaletteV2Mode,
  ResolvedColorMode,
  RgbTuple,
  ShelfDensity,
  TokensJsonOutput,
  ToneScale,
  WcagContrastCheck,
} from "./types.ts";

const STANDARD_TONES = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95, 99, 100];
const SECONDARY_TONES = [0, 10, 12, 15, 20, 30, 40, 50, 60, 70, 80, 90, 95, 99, 100];
const NEUTRAL_TONES = [0, 8, 10, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 95, 99, 100];

const BLACK: RgbTuple = [0, 0, 0];

function buildToneScale(palette: TonalPalette, tones: readonly number[]): ToneScale {
  const scale: ToneScale = {};
  for (const t of tones) {
    scale[String(t)] = palette.toneHex(t);
  }
  return scale;
}

export function resolveShelfHeight(density: ShelfDensity): number {
  switch (density) {
    case "dense":
      return 48;
    case "semi_dense":
      return 52;
    case "comfortable":
      return 56;
  }
}

export function resolveActiveMode(mode: ChromeOSThemeConfig["color"]["mode"]): ResolvedColorMode {
  return mode === "light" ? "light" : "dark";
}

/**
 * Spec §3.6.2 (BlurredBackgroundShield rule):
 * Backdrop blur is active only when blurEnabled is true, surfaceOpacity < 1.0, and blurSigma > 0.
 * Otherwise the shell falls back to opaque surfaces and blurSigma = 0.
 */
export function resolveEffectiveBlur(config: ChromeOSThemeConfig): boolean {
  return (
    config.material.blurEnabled &&
    config.material.surfaceOpacity < 1.0 &&
    config.material.blurSigma > 0
  );
}

function clampAlpha(value: number): number {
  return Math.max(0, Math.min(1, value));
}

export interface ComputedTokensBundle {
  palette: NoctaliaPaletteV2;
  tokens: TokensJsonOutput;
  resolvedTheme: ChromeOSThemeConfig;
}

export function computeChromeOSTokens(config: ChromeOSThemeConfig): ComputedTokensBundle {
  const effectiveSeed = normalizeSeedColor(config.color.seedColor);
  const seedRgb = hexToRgb(effectiveSeed);
  const seedHct = rgbToHct(seedRgb);
  const seedHsvHue = Number(rgbToHsvHue(seedRgb).toFixed(2));

  const core = generateCorePalettes(
    effectiveSeed,
    config.color.scheme,
    config.color.specVersion ?? "2021",
  );
  const harm = generateHarmonizedPalettes(effectiveSeed, config.color.harmonizeStatus);
  const sparkle = generateSparklePalettes(effectiveSeed);

  const ref: CrosRefPalettes = {
    primary: buildToneScale(core.primary, STANDARD_TONES),
    secondary: buildToneScale(core.secondary, SECONDARY_TONES),
    tertiary: buildToneScale(core.tertiary, STANDARD_TONES),
    neutral: buildToneScale(core.neutral, NEUTRAL_TONES),
    neutralvariant: buildToneScale(core.neutralvariant, STANDARD_TONES),
    error: buildToneScale(core.error, STANDARD_TONES),
    green: buildToneScale(harm.green, STANDARD_TONES),
    yellow: buildToneScale(harm.yellow, STANDARD_TONES),
    red: buildToneScale(harm.red, STANDARD_TONES),
    blue: buildToneScale(harm.blue, STANDARD_TONES),
    sparkle: {
      analog: buildToneScale(sparkle.analog, STANDARD_TONES),
      muted: buildToneScale(sparkle.muted, STANDARD_TONES),
      complement: buildToneScale(sparkle.complement, STANDARD_TONES),
    },
  };

  const p = core.primary;
  const s = core.secondary;
  const t = core.tertiary;
  const n = core.neutral;
  const nv = core.neutralvariant;
  const err = core.error;
  const g = harm.green;
  const y = harm.yellow;
  const r = harm.red;
  const b = harm.blue;

  const effectiveBlur = resolveEffectiveBlur(config);
  const surfaceOpacity = effectiveBlur ? config.material.surfaceOpacity : 1.0;
  const toastOpacity = effectiveBlur ? config.material.toastOpacity : 1.0;
  const hbScale = config.material.highlightBorder.enabled
    ? config.material.highlightBorder.innerOpacityScale
    : 0;

  const specVersion = config.color.specVersion ?? "2021";
  const is2025 = specVersion === "2025";
  const is2026 = specVersion === "2026";

  // Compute Light & Dark cros.sys.* tokens (matching docs/design/chromeos-tokens-spec.md for 2021,
  // Material 3 Expressive shifts for 2025, and Material Color Spec 2026 CMF surfaces/contrast for 2026)
  const buildMode = (mode: ResolvedColorMode) => {
    const isLight = mode === "light";

    const surfBase = is2026
      ? isLight
        ? n.toneRgb(98)
        : n.toneRgb(4)
      : is2025
        ? isLight
          ? n.toneRgb(96)
          : n.toneRgb(6)
        : isLight
          ? n.toneRgb(99)
          : n.toneRgb(10);
    const tintSrc = isLight ? p.toneRgb(40) : p.toneRgb(80);
    const surface1 = is2026
      ? alphaBlend(nv.toneRgb(isLight ? 96 : 6), 0.36, n.toneRgb(isLight ? 96 : 6))
      : alphaBlend(tintSrc, is2025 ? (isLight ? 0.09 : 0.07) : 0.05, surfBase);
    const surface2 = is2026
      ? alphaBlend(nv.toneRgb(isLight ? 94 : 9), 0.57, n.toneRgb(isLight ? 94 : 9))
      : alphaBlend(tintSrc, is2025 ? (isLight ? 0.14 : 0.11) : 0.08, surfBase);
    const surface3 = is2026
      ? alphaBlend(nv.toneRgb(isLight ? 92 : 12), 0.71, n.toneRgb(isLight ? 92 : 12))
      : alphaBlend(tintSrc, is2025 ? (isLight ? 0.20 : 0.16) : 0.11, surfBase);
    const surface4 = is2026
      ? nv.toneRgb(isLight ? 90 : 15)
      : alphaBlend(tintSrc, is2025 ? (isLight ? 0.23 : 0.19) : 0.12, surfBase);
    const surface5 = is2026
      ? nv.toneRgb(isLight ? 87 : 18)
      : alphaBlend(tintSrc, is2025 ? (isLight ? 0.26 : 0.22) : 0.14, surfBase);

    const primaryContainer = is2026
      ? isLight
        ? p.toneRgb(82)
        : p.toneRgb(35)
      : is2025
        ? isLight
          ? p.toneRgb(80)
          : p.toneRgb(30)
        : isLight
          ? p.toneRgb(90)
          : alphaBlend(p.toneRgb(30), 0.08, s.toneRgb(30));

    const baseElevated = isLight
      ? nv.toneRgb(100)
      : alphaBlend(p.toneRgb(80), 0.11, alphaBlend(n.toneRgb(80), 0.02, n.toneRgb(10)));

    const header = isLight ? s.toneRgb(90) : s.toneRgb(12);
    const headerUnfocused = isLight
      ? alphaBlend(s.toneRgb(90), 0.28, nv.toneRgb(90))
      : alphaBlend(s.toneRgb(12), 0.6, n.toneRgb(25));

    const onSurface = is2026
      ? isLight
        ? nv.toneRgb(12)
        : nv.toneRgb(95)
      : isLight
        ? n.toneRgb(10)
        : n.toneRgb(90);
    const onSurfaceVariant = isLight ? nv.toneRgb(30) : nv.toneRgb(80);
    const shadowBase = isLight ? n.toneRgb(30) : n.toneRgb(0);

    const successContainer = isLight
      ? g.toneRgb(95)
      : alphaBlend(g.toneRgb(95), 0.2, BLACK);
    const warningContainer = isLight
      ? y.toneRgb(90)
      : alphaBlend(y.toneRgb(90), 0.2, BLACK);
    const errorContainer = isLight
      ? r.toneRgb(90)
      : alphaBlend(r.toneRgb(80), 0.2, BLACK);
    const progressContainer = isLight
      ? b.toneRgb(90)
      : alphaBlend(b.toneRgb(80), 0.2, BLACK);

    const sysHighlightAlpha = clampAlpha((isLight ? 0.16 : 0.06) * hbScale);
    const sysBorderAlpha = config.material.highlightBorder.enabled ? 0.08 : 0;
    const sysBorder1Alpha = config.material.highlightBorder.enabled
      ? isLight
        ? 0.06
        : 0.08
      : 0;

    const systemOnBaseRgb = is2026
      ? isLight
        ? nv.toneRgb(94)
        : nv.toneRgb(20)
      : is2025
        ? isLight
          ? nv.toneRgb(92)
          : nv.toneRgb(24)
        : isLight
          ? nv.toneRgb(99)
          : nv.toneRgb(40);
    const systemOnBaseAlpha = effectiveBlur
      ? isLight
        ? is2026
          ? 0.7
          : is2025
            ? 0.65
            : 0.6
        : is2026
          ? 0.65
          : is2025
            ? 0.6
            : 0.5
      : 1.0;
    const systemOnBaseOpaqueHex = rgbToHex(
      is2026
        ? isLight
          ? nv.toneRgb(90)
          : nv.toneRgb(18)
        : is2025
          ? isLight
            ? nv.toneRgb(88)
            : nv.toneRgb(22)
          : isLight
            ? nv.toneRgb(95)
            : nv.toneRgb(30),
    );
    const surface3Hex = rgbToHex(surface3);

    const sysColors: Record<string, string> = {
      // Accents & containers
      primary: rgbToHex(isLight ? p.toneRgb(40) : p.toneRgb(80)),
      onPrimary: rgbToHex(isLight ? p.toneRgb(100) : p.toneRgb(is2026 ? 15 : 20)),
      primaryContainer: rgbToHex(primaryContainer),
      onPrimaryContainer: rgbToHex(isLight ? p.toneRgb(10) : p.toneRgb(is2026 ? 95 : 90)),
      systemPrimaryContainer: rgbToHex(
        p.toneRgb(is2026 ? (isLight ? 72 : 82) : is2025 && isLight ? 70 : 80),
      ),
      systemOnPrimaryContainer: rgbToHex(p.toneRgb(10)),
      secondary: rgbToHex(isLight ? s.toneRgb(40) : s.toneRgb(80)),
      onSecondary: rgbToHex(isLight ? s.toneRgb(100) : s.toneRgb(20)),
      secondaryContainer: rgbToHex(isLight ? s.toneRgb(90) : s.toneRgb(30)),
      onSecondaryContainer: rgbToHex(isLight ? s.toneRgb(10) : s.toneRgb(90)),
      tertiary: rgbToHex(isLight ? t.toneRgb(40) : t.toneRgb(80)),
      onTertiary: rgbToHex(isLight ? t.toneRgb(100) : t.toneRgb(20)),
      tertiaryContainer: rgbToHex(isLight ? t.toneRgb(90) : t.toneRgb(30)),
      onTertiaryContainer: rgbToHex(isLight ? t.toneRgb(10) : t.toneRgb(90)),

      // Tonal elevation surfaces
      surface: rgbToHex(surfBase),
      surface1: rgbToHex(surface1),
      surface2: rgbToHex(surface2),
      surface3: rgbToHex(surface3),
      surface4: rgbToHex(surface4),
      surface5: rgbToHex(surface5),

      // Shell surfaces (blur + opaque fallbacks)
      systemBase: rgbToHex(isLight ? nv.toneRgb(90) : nv.toneRgb(0)),
      systemBaseElevated: effectiveBlur
        ? rgbToHexAlpha(surface3, surfaceOpacity)
        : surface3Hex,
      systemBaseElevatedOpaque: surface3Hex,
      toastShield80: effectiveBlur
        ? rgbToHexAlpha(surface3, toastOpacity)
        : surface3Hex,
      systemOnBase: effectiveBlur
        ? rgbToHexAlpha(systemOnBaseRgb, systemOnBaseAlpha)
        : systemOnBaseOpaqueHex,
      systemOnBaseOpaque: systemOnBaseOpaqueHex,
      systemOnBase1: rgbToHexAlpha(
        isLight ? n.toneRgb(10) : n.toneRgb(99),
        isLight ? 0.06 : 0.1,
      ),

      // App & window chrome
      appBase: rgbToHex(is2026 ? (isLight ? n.toneRgb(98) : n.toneRgb(4)) : isLight ? n.toneRgb(99) : n.toneRgb(8)),
      appBaseShaded: rgbToHex(isLight ? nv.toneRgb(95) : n.toneRgb(0)),
      baseElevated: rgbToHex(baseElevated),
      header: rgbToHex(header),
      headerUnfocused: rgbToHex(headerUnfocused),

      // Content, borders & scrims
      onSurface: rgbToHex(onSurface),
      onSurfaceVariant: rgbToHex(onSurfaceVariant),
      outline: rgbToHex(isLight ? nv.toneRgb(50) : nv.toneRgb(60)),
      separator: rgbToHexAlpha(isLight ? n.toneRgb(10) : n.toneRgb(90), 0.14),
      disabled: rgbToHexAlpha(onSurface, 0.38),
      disabledOpaque: rgbToHex(isLight ? nv.toneRgb(80) : nv.toneRgb(30)),
      disabledContainer: rgbToHexAlpha(onSurface, 0.12),
      scrim: rgbToHexAlpha(isLight ? nv.toneRgb(60) : nv.toneRgb(0), 0.6),
      scrim2: rgbToHexAlpha(
        isLight ? s.toneRgb(90) : s.toneRgb(30),
        isLight ? 0.6 : 0.48,
      ),

      // HighlightBorder & shadow
      systemHighlight: rgbToHexAlpha(n.toneRgb(100), sysHighlightAlpha),
      systemBorder: rgbToHexAlpha(n.toneRgb(0), sysBorderAlpha),
      systemBorder1: rgbToHexAlpha(n.toneRgb(0), sysBorder1Alpha),
      shadow: rgbToHex(shadowBase),
      shadowKey: rgbToHexAlpha(shadowBase, 0.2),
      shadowAmbient: rgbToHexAlpha(shadowBase, 0.1),

      // State layers & focus
      hoverOnProminent: rgbToHexAlpha(
        isLight ? n.toneRgb(99) : n.toneRgb(10),
        isLight ? 0.1 : 0.06,
      ),
      hoverOnSubtle: rgbToHexAlpha(
        isLight ? n.toneRgb(10) : n.toneRgb(99),
        isLight ? 0.06 : 0.1,
      ),
      ripplePrimary: rgbToHexAlpha(isLight ? p.toneRgb(70) : p.toneRgb(60), 0.32),
      rippleNeutralOnProminent: rgbToHexAlpha(
        isLight ? n.toneRgb(99) : n.toneRgb(10),
        isLight ? 0.16 : 0.08,
      ),
      rippleNeutralOnSubtle: rgbToHexAlpha(
        isLight ? n.toneRgb(10) : n.toneRgb(90),
        isLight ? 0.12 : 0.16,
      ),
      focusRing: rgbToHex(isLight ? p.toneRgb(40) : p.toneRgb(80)),
      focusRingOnPrimaryContainer: rgbToHex(p.toneRgb(40)),
      highlightShape: rgbToHexAlpha(p.toneRgb(70), 0.3),
      highlightText: rgbToHexAlpha(p.toneRgb(70), 0.6),

      // Harmonized status + fixed privacy indicator
      success: rgbToHex(isLight ? g.toneRgb(50) : g.toneRgb(80)),
      successContainer: rgbToHex(successContainer),
      onSuccessContainer: rgbToHex(isLight ? g.toneRgb(30) : g.toneRgb(90)),
      warning: rgbToHex(isLight ? y.toneRgb(50) : y.toneRgb(80)),
      warningContainer: rgbToHex(warningContainer),
      onWarningContainer: rgbToHex(isLight ? y.toneRgb(30) : y.toneRgb(80)),
      systemWarningContainer: rgbToHex(y.toneRgb(80)),
      systemOnWarningContainer: rgbToHex(y.toneRgb(10)),
      error: rgbToHex(isLight ? r.toneRgb(50) : r.toneRgb(80)),
      errorContainer: rgbToHex(errorContainer),
      onErrorContainer: rgbToHex(isLight ? r.toneRgb(30) : r.toneRgb(80)),
      systemErrorContainer: rgbToHex(r.toneRgb(80)),
      systemOnErrorContainer: rgbToHex(r.toneRgb(10)),
      progress: rgbToHex(isLight ? b.toneRgb(50) : b.toneRgb(80)),
      progressContainer: rgbToHex(progressContainer),
      onProgressContainer: rgbToHex(isLight ? b.toneRgb(30) : b.toneRgb(80)),
      privacyIndicator: isLight ? "#146c2e" : "#37be5f",

      // Sparkle accents
      sparkleAnalog: rgbToHex(isLight ? sparkle.analog.toneRgb(40) : sparkle.analog.toneRgb(80)),
      sparkleMuted: rgbToHex(isLight ? sparkle.muted.toneRgb(40) : sparkle.muted.toneRgb(80)),
      sparkleComplement: rgbToHex(
        isLight ? sparkle.complement.toneRgb(40) : sparkle.complement.toneRgb(80),
      ),
    };

    const highlightBorder: HighlightBorderStrokes = {
      enabled: config.material.highlightBorder.enabled,
      outerHex: rgbToHexAlpha(n.toneRgb(0), sysBorderAlpha),
      outerRgba: rgbToRgbaString(n.toneRgb(0), sysBorderAlpha),
      outerOnShadowHex: rgbToHexAlpha(n.toneRgb(0), sysBorder1Alpha),
      outerOnShadowRgba: rgbToRgbaString(n.toneRgb(0), sysBorder1Alpha),
      innerHex: rgbToHexAlpha(n.toneRgb(100), sysHighlightAlpha),
      innerRgba: rgbToRgbaString(n.toneRgb(100), sysHighlightAlpha),
    };

    const contrast: Record<string, WcagContrastCheck> = {
      onSurfaceVsSurface3: wcagCheck(sysColors.onSurface, sysColors.surface3),
      onSurfaceVariantVsSurface3: wcagCheck(sysColors.onSurfaceVariant, sysColors.surface3),
      onPrimaryVsPrimary: wcagCheck(sysColors.onPrimary, sysColors.primary),
      systemOnPrimaryContainerVsContainer: wcagCheck(
        sysColors.systemOnPrimaryContainer,
        sysColors.systemPrimaryContainer,
      ),
      onSuccessContainerVsContainer: wcagCheck(
        sysColors.onSuccessContainer,
        sysColors.successContainer,
      ),
      systemOnWarningContainerVsContainer: wcagCheck(
        sysColors.systemOnWarningContainer,
        sysColors.systemWarningContainer,
      ),
      systemOnErrorContainerVsContainer: wcagCheck(
        sysColors.systemOnErrorContainer,
        sysColors.systemErrorContainer,
      ),
    };

    // Noctalia Palette Format 2 (strict 6-digit #RRGGBB, 15 explicit roles + terminal)
    const paletteMode: NoctaliaPaletteV2Mode = {
      primary: sysColors.primary,
      on_primary: sysColors.onPrimary,
      secondary: sysColors.secondary,
      on_secondary: sysColors.onSecondary,
      tertiary: sysColors.tertiary,
      on_tertiary: sysColors.onTertiary,
      error: sysColors.error,
      on_error: isLight ? "#ffffff" : sysColors.systemOnErrorContainer,
      surface: sysColors.surface,
      on_surface: sysColors.onSurface,
      surface_container: sysColors.surface3,
      on_surface_variant: sysColors.onSurfaceVariant,
      outline_variant: isLight ? nv.toneHex(80) : nv.toneHex(30),
      hover: isLight ? sysColors.systemBase : n.toneHex(25),
      on_hover: sysColors.onSurface,
      terminal: isLight
        ? {
            background: sysColors.appBase,
            foreground: sysColors.onSurface,
            cursor: sysColors.primary,
            cursor_text: sysColors.appBase,
            selection_bg: sysColors.primaryContainer,
            selection_fg: sysColors.onPrimaryContainer,
            normal: {
              black: n.toneHex(15),
              red: r.toneHex(40),
              green: g.toneHex(40),
              yellow: y.toneHex(40),
              blue: b.toneHex(40),
              magenta: sparkle.analog.toneHex(40),
              cyan: t.toneHex(40),
              white: n.toneHex(35),
            },
            bright: {
              black: n.toneHex(40),
              red: r.toneHex(30),
              green: g.toneHex(30),
              yellow: y.toneHex(30),
              blue: b.toneHex(30),
              magenta: sparkle.analog.toneHex(30),
              cyan: t.toneHex(30),
              white: n.toneHex(20),
            },
          }
        : {
            background: sysColors.appBase,
            foreground: sysColors.onSurface,
            cursor: sysColors.primary,
            cursor_text: sysColors.appBase,
            selection_bg: sysColors.primaryContainer,
            selection_fg: sysColors.onPrimaryContainer,
            normal: {
              black: n.toneHex(55),
              red: r.toneHex(80),
              green: g.toneHex(80),
              yellow: y.toneHex(80),
              blue: b.toneHex(80),
              magenta: sparkle.analog.toneHex(80),
              cyan: t.toneHex(80),
              white: nv.toneHex(80),
            },
            bright: {
              black: nv.toneHex(70),
              red: r.toneHex(90),
              green: g.toneHex(90),
              yellow: y.toneHex(90),
              blue: b.toneHex(90),
              magenta: sparkle.analog.toneHex(90),
              cyan: t.toneHex(90),
              white: n.toneHex(99),
            },
          },
    };

    // Full 74-key Noctalia `noctalia theme --theme-json` map (52 M3 + 22 terminal tokens)
    const noctaliaThemeMap: Record<string, string> = {
      source_color: effectiveSeed,
      primary: sysColors.primary,
      on_primary: sysColors.onPrimary,
      primary_container: sysColors.primaryContainer,
      on_primary_container: sysColors.onPrimaryContainer,
      primary_fixed: p.toneHex(90),
      primary_fixed_dim: p.toneHex(80),
      on_primary_fixed: p.toneHex(10),
      on_primary_fixed_variant: p.toneHex(30),
      surface_tint: sysColors.primary,
      secondary: sysColors.secondary,
      on_secondary: sysColors.onSecondary,
      secondary_container: sysColors.secondaryContainer,
      on_secondary_container: sysColors.onSecondaryContainer,
      secondary_fixed: s.toneHex(90),
      secondary_fixed_dim: s.toneHex(80),
      on_secondary_fixed: s.toneHex(10),
      on_secondary_fixed_variant: s.toneHex(30),
      tertiary: sysColors.tertiary,
      on_tertiary: sysColors.onTertiary,
      tertiary_container: sysColors.tertiaryContainer,
      on_tertiary_container: sysColors.onTertiaryContainer,
      tertiary_fixed: t.toneHex(90),
      tertiary_fixed_dim: t.toneHex(80),
      on_tertiary_fixed: t.toneHex(10),
      on_tertiary_fixed_variant: t.toneHex(30),
      error: isLight ? err.toneHex(40) : err.toneHex(80),
      on_error: isLight ? err.toneHex(100) : err.toneHex(20),
      error_container: isLight ? err.toneHex(90) : err.toneHex(30),
      on_error_container: isLight ? err.toneHex(10) : err.toneHex(90),
      surface: sysColors.surface,
      on_surface: sysColors.onSurface,
      surface_variant: isLight ? nv.toneHex(90) : nv.toneHex(30),
      on_surface_variant: sysColors.onSurfaceVariant,
      surface_dim: isLight ? nv.toneHex(90) : n.toneHex(8),
      surface_bright: isLight ? n.toneHex(99) : n.toneHex(25),
      surface_container_lowest: isLight ? n.toneHex(100) : n.toneHex(0),
      surface_container_low: sysColors.surface1,
      surface_container: sysColors.surface3,
      surface_container_high: sysColors.surface4,
      surface_container_highest: sysColors.surface5,
      outline: sysColors.outline,
      outline_variant: paletteMode.outline_variant,
      shadow: sysColors.shadow,
      hover: paletteMode.hover,
      on_hover: paletteMode.on_hover,
      scrim: "#000000",
      inverse_surface: isLight ? n.toneHex(20) : n.toneHex(90),
      inverse_on_surface: isLight ? n.toneHex(95) : n.toneHex(20),
      inverse_primary: isLight ? p.toneHex(80) : p.toneHex(40),
      background: sysColors.appBase,
      on_background: sysColors.onSurface,
      terminal_foreground: paletteMode.terminal.foreground,
      terminal_background: paletteMode.terminal.background,
      terminal_cursor: paletteMode.terminal.cursor,
      terminal_cursor_text: paletteMode.terminal.cursor_text,
      terminal_selection_fg: paletteMode.terminal.selection_fg,
      terminal_selection_bg: paletteMode.terminal.selection_bg,
      terminal_normal_black: paletteMode.terminal.normal.black,
      terminal_normal_red: paletteMode.terminal.normal.red,
      terminal_normal_green: paletteMode.terminal.normal.green,
      terminal_normal_yellow: paletteMode.terminal.normal.yellow,
      terminal_normal_blue: paletteMode.terminal.normal.blue,
      terminal_normal_magenta: paletteMode.terminal.normal.magenta,
      terminal_normal_cyan: paletteMode.terminal.normal.cyan,
      terminal_normal_white: paletteMode.terminal.normal.white,
      terminal_bright_black: paletteMode.terminal.bright.black,
      terminal_bright_red: paletteMode.terminal.bright.red,
      terminal_bright_green: paletteMode.terminal.bright.green,
      terminal_bright_yellow: paletteMode.terminal.bright.yellow,
      terminal_bright_blue: paletteMode.terminal.bright.blue,
      terminal_bright_magenta: paletteMode.terminal.bright.magenta,
      terminal_bright_cyan: paletteMode.terminal.bright.cyan,
      terminal_bright_white: paletteMode.terminal.bright.white,
    };

    return { sysColors, highlightBorder, contrast, paletteMode, noctaliaThemeMap };
  };

  const light = buildMode("light");
  const dark = buildMode("dark");
  const activeMode = resolveActiveMode(config.color.mode);
  const scaleRadius = (rPx: number) => Math.round(rPx * config.geometry.radiusScale);

  const palette: NoctaliaPaletteV2 = {
    version: 2,
    base: "ChromeOS",
    dark: dark.paletteMode,
    light: light.paletteMode,
  };

  const tokens: TokensJsonOutput = {
    dark: dark.noctaliaThemeMap,
    light: light.noctaliaThemeMap,
    chromeos: {
      metadata: {
        schemaVersion: 1,
        preset: config.preset ?? "custom",
        seedColor: config.color.seedColor.toLowerCase(),
        effectiveSeedColor: effectiveSeed,
        seedHct: {
          hue: Number(seedHct.hue.toFixed(4)),
          chroma: Number(seedHct.chroma.toFixed(4)),
          tone: Number(seedHct.tone.toFixed(4)),
        },
        seedHsvHue,
        scheme: config.color.scheme,
        mode: config.color.mode,
        activeMode,
        blurEnabled: effectiveBlur,
        blurSigma: effectiveBlur ? config.material.blurSigma : 0,
        surfaceOpacity,
        toastOpacity,
        shelfHeight: resolveShelfHeight(config.shelf.density),
        effectiveRadii: {
          bubble: scaleRadius(config.geometry.bubbleRadius),
          launcher: scaleRadius(config.geometry.launcherRadius),
          card: scaleRadius(config.geometry.cardRadius),
          stackedInner: scaleRadius(config.geometry.stackedInnerRadius),
          windowCorner: scaleRadius(config.geometry.windowCornerRadius),
        },
      },
      ref,
      light: light.sysColors,
      dark: dark.sysColors,
      highlightBorder: {
        light: light.highlightBorder,
        dark: dark.highlightBorder,
      },
      contrast: {
        light: light.contrast,
        dark: dark.contrast,
      },
    },
  };

  const stripTerminal = (modeObj: NoctaliaPaletteV2Mode): Record<string, string> => {
    const out: Record<string, string> = {};
    for (const [k, v] of Object.entries(modeObj)) {
      if (k !== "terminal" && typeof v === "string") {
        out[k] = v;
      }
    }
    return out;
  };

  const resolvedTheme: ChromeOSThemeConfig = {
    ...config,
    resolvedTokens: {
      activeMode,
      colors: activeMode === "light" ? light.sysColors : dark.sysColors,
      noctaliaPaletteV2: {
        dark: stripTerminal(dark.paletteMode),
        light: stripTerminal(light.paletteMode),
      },
    },
  };

  return { palette, tokens, resolvedTheme };
}
