export type ColorMode = "dark" | "light" | "auto";
export type ResolvedColorMode = "dark" | "light";
export type ColorSource = "wallpaper" | "static";
export type ColorScheme =
  | "tonal_spot"
  | "vibrant"
  | "neutral"
  | "expressive"
  | "static";
export type ColorSpecVersion = "2021" | "2025" | "2026";
export type BubbleShadow = "none" | "elevation_4" | "elevation_12" | "elevation_24";
export type ShelfPosition = "bottom" | "left" | "right";
export type ShelfDensity = "dense" | "semi_dense" | "comfortable";
export type ShelfStyle = "docked" | "floating";

export interface HighlightBorderConfig {
  enabled: boolean;
  innerOpacityScale: number;
}

export interface ChromeOSThemeConfig {
  schemaVersion: 1;
  name?: string;
  description?: string;
  preset?: string;
  color: {
    mode: ColorMode;
    source: ColorSource;
    seedColor: string;
    scheme: ColorScheme;
    specVersion?: ColorSpecVersion;
    harmonizeStatus: boolean;
  };
  material: {
    blurEnabled: boolean;
    blurSigma: number;
    blurQuality: number;
    surfaceOpacity: number;
    toastOpacity: number;
    highlightBorder: HighlightBorderConfig;
    bubbleShadow: BubbleShadow;
  };
  geometry: {
    radiusScale: number;
    bubbleRadius: number;
    launcherRadius: number;
    cardRadius: number;
    stackedInnerRadius: number;
    windowCornerRadius: number;
    workAreaPadding: number;
  };
  shelf: {
    position: ShelfPosition;
    density: ShelfDensity;
    style: ShelfStyle;
    opaqueOnMaximized: boolean;
    showDatePill: boolean;
    autoHide: boolean;
  };
  quickSettings: {
    width: number;
    detailedViewHeight: number;
    showMediaPlayer: boolean;
    showBatteryPill: boolean;
  };
  typography: {
    displayFamily: string;
    uiFamily: string;
    fallbackStack: string[];
    scale: number;
  };
  motion: {
    enabled: boolean;
    durationScale: number;
  };
  resolvedTokens?: {
    activeMode: ResolvedColorMode;
    colors: Record<string, string>;
    noctaliaPaletteV2?: {
      dark: Record<string, string>;
      light: Record<string, string>;
    };
  };
}

export type RgbTuple = readonly [number, number, number];

export interface HctColor {
  hue: number;
  chroma: number;
  tone: number;
}

export type ToneScale = Record<string, string>;

export interface CrosRefPalettes {
  primary: ToneScale;
  secondary: ToneScale;
  tertiary: ToneScale;
  neutral: ToneScale;
  neutralvariant: ToneScale;
  error: ToneScale;
  green: ToneScale;
  yellow: ToneScale;
  red: ToneScale;
  blue: ToneScale;
  sparkle: {
    analog: ToneScale;
    muted: ToneScale;
    complement: ToneScale;
  };
}

export interface HighlightBorderStrokes {
  enabled: boolean;
  outerHex: string;
  outerRgba: string;
  outerOnShadowHex: string;
  outerOnShadowRgba: string;
  innerHex: string;
  innerRgba: string;
}

export interface WcagContrastCheck {
  ratio: number;
  aa: boolean;
  aaa: boolean;
  aaLarge: boolean;
}

export interface NoctaliaTerminalPalette {
  background: string;
  foreground: string;
  cursor: string;
  cursor_text: string;
  selection_bg: string;
  selection_fg: string;
  normal: {
    black: string;
    red: string;
    green: string;
    yellow: string;
    blue: string;
    magenta: string;
    cyan: string;
    white: string;
  };
  bright: {
    black: string;
    red: string;
    green: string;
    yellow: string;
    blue: string;
    magenta: string;
    cyan: string;
    white: string;
  };
}

export interface NoctaliaPaletteV2Mode {
  primary: string;
  on_primary: string;
  secondary: string;
  on_secondary: string;
  tertiary: string;
  on_tertiary: string;
  error: string;
  on_error: string;
  surface: string;
  on_surface: string;
  surface_container: string;
  on_surface_variant: string;
  outline_variant: string;
  hover: string;
  on_hover: string;
  terminal: NoctaliaTerminalPalette;
}

export interface NoctaliaPaletteV2 {
  version: 2;
  base: "ChromeOS";
  dark: NoctaliaPaletteV2Mode;
  light: NoctaliaPaletteV2Mode;
}

export interface TokensJsonOutput {
  dark: Record<string, string>;
  light: Record<string, string>;
  chromeos: {
    metadata: {
      schemaVersion: 1;
      preset: string;
      seedColor: string;
      effectiveSeedColor: string;
      seedHct: HctColor;
      seedHsvHue: number;
      scheme: ColorScheme;
      mode: ColorMode;
      activeMode: ResolvedColorMode;
      blurEnabled: boolean;
      blurSigma: number;
      surfaceOpacity: number;
      toastOpacity: number;
      shelfHeight: number;
      effectiveRadii: {
        bubble: number;
        launcher: number;
        card: number;
        stackedInner: number;
        windowCorner: number;
      };
    };
    ref: CrosRefPalettes;
    light: Record<string, string>;
    dark: Record<string, string>;
    highlightBorder: {
      light: HighlightBorderStrokes;
      dark: HighlightBorderStrokes;
    };
    contrast: {
      light: Record<string, WcagContrastCheck>;
      dark: Record<string, WcagContrastCheck>;
    };
  };
}

export interface CompiledBundle {
  palette: NoctaliaPaletteV2;
  tokens: TokensJsonOutput;
  noctaliaToml: string;
  niriKdl: string;
  resolvedTheme: ChromeOSThemeConfig;
}

export interface ValidationIssue {
  path: string;
  message: string;
}

export interface ValidationResult {
  valid: boolean;
  errors: ValidationIssue[];
}

export interface PresetSummary {
  id: string;
  file: string;
  name: string;
  description: string;
  mode: ColorMode;
  scheme: ColorScheme;
  seedColor: string;
  blurEnabled: boolean;
}
