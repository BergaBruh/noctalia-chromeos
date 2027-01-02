import type {
  ColorScheme,
  ColorSpecVersion,
  HctColor,
  RgbTuple,
  WcagContrastCheck,
} from "./types.ts";

const SRGB_TO_XYZ: readonly (readonly [number, number, number])[] = [
  [0.41233895, 0.35762064, 0.18051042],
  [0.2126, 0.7152, 0.0722],
  [0.01932141, 0.11916382, 0.95034478],
];

const XYZ_TO_SRGB: readonly (readonly [number, number, number])[] = [
  [3.2413774792388685, -1.5376652402851851, -0.49885366846268053],
  [-0.9691452513005321, 1.8758853451067872, 0.04156585616912061],
  [0.05562093689691305, -0.20395524564742123, 1.0571799111220335],
];

const WHITE_POINT_D65: readonly [number, number, number] = [95.047, 100.0, 108.883];

const XYZ_TO_CAM16RGB: readonly (readonly [number, number, number])[] = [
  [0.401288, 0.650173, -0.051461],
  [-0.250268, 1.204414, 0.045854],
  [-0.002079, 0.048952, 0.953127],
];

const CAM16RGB_TO_XYZ: readonly (readonly [number, number, number])[] = [
  [1.8620678, -1.0112547, 0.14918678],
  [0.38752654, 0.62144744, -0.00897398],
  [-0.0158415, -0.03412294, 1.0499644],
];

function matrixMul(
  v: readonly [number, number, number],
  m: readonly (readonly [number, number, number])[],
): [number, number, number] {
  return [
    v[0] * m[0][0] + v[1] * m[0][1] + v[2] * m[0][2],
    v[0] * m[1][0] + v[1] * m[1][1] + v[2] * m[1][2],
    v[0] * m[2][0] + v[1] * m[2][1] + v[2] * m[2][2],
  ];
}

function linearized(rgbComponent: number): number {
  const normalized = rgbComponent / 255.0;
  if (normalized <= 0.040449936) {
    return (normalized / 12.92) * 100.0;
  }
  return Math.pow((normalized + 0.055) / 1.055, 2.4) * 100.0;
}

function delinearized(rgbComponent: number): number {
  const normalized = rgbComponent / 100.0;
  const delin =
    normalized <= 0.0031308
      ? normalized * 12.92
      : 1.055 * Math.pow(normalized, 1.0 / 2.4) - 0.055;
  return Math.max(0, Math.min(255, Math.round(delin * 255.0)));
}

function labF(t: number): number {
  const e = 216.0 / 24389.0;
  const kappa = 24389.0 / 27.0;
  if (t > e) {
    return Math.cbrt(t);
  }
  return (kappa * t + 16.0) / 116.0;
}

function labInvF(ft: number): number {
  const e = 216.0 / 24389.0;
  const kappa = 24389.0 / 27.0;
  const ft3 = ft * ft * ft;
  if (ft3 > e) {
    return ft3;
  }
  return (116.0 * ft - 16.0) / kappa;
}

function yFromLstar(lstar: number): number {
  return 100.0 * labInvF((lstar + 16.0) / 116.0);
}

function lstarFromY(y: number): number {
  return labF(y / 100.0) * 116.0 - 16.0;
}

function lerp(a: number, b: number, t: number): number {
  return (1.0 - t) * a + t * b;
}

export function sanitizeDegrees(deg: number): number {
  let d = deg % 360.0;
  if (d < 0) d += 360.0;
  return d;
}

interface ViewingConditions {
  n: number;
  aw: number;
  nbb: number;
  ncb: number;
  c: number;
  nc: number;
  rgbD: [number, number, number];
  fl: number;
  z: number;
}

function makeDefaultViewingConditions(): ViewingConditions {
  const whitePoint = WHITE_POINT_D65;
  const adaptingLuminance = ((200.0 / Math.PI) * yFromLstar(50.0)) / 100.0;
  const backgroundLstar = 50.0;
  const surround = 2.0;
  const f = 0.8 + surround / 10.0;
  const c = lerp(0.59, 0.69, (f - 0.9) * 10.0);
  const nc = f;
  const rgbW = matrixMul(whitePoint, XYZ_TO_CAM16RGB);
  let d = f * (1.0 - (1.0 / 3.6) * Math.exp((-adaptingLuminance - 42.0) / 92.0));
  d = Math.max(0.0, Math.min(1.0, d));
  const rgbD: [number, number, number] = [
    d * (100.0 / rgbW[0]) + 1.0 - d,
    d * (100.0 / rgbW[1]) + 1.0 - d,
    d * (100.0 / rgbW[2]) + 1.0 - d,
  ];
  const k = 1.0 / (5.0 * adaptingLuminance + 1.0);
  const k4 = k * k * k * k;
  const k4f = 1.0 - k4;
  const fl =
    k4 * adaptingLuminance +
    0.1 * k4f * k4f * Math.cbrt(5.0 * adaptingLuminance);
  const n = yFromLstar(backgroundLstar) / whitePoint[1];
  const z = 1.48 + Math.sqrt(n);
  const nbb = 0.725 / Math.pow(n, 0.2);
  const ncb = nbb;
  const rgbAf = rgbW.map((rw, i) => Math.pow((fl * rgbD[i] * rw) / 100.0, 0.42));
  const rgbA = rgbAf.map((x) => (400.0 * x) / (x + 27.13));
  const aw = (2.0 * rgbA[0] + rgbA[1] + 0.05 * rgbA[2]) * nbb;
  return { n, aw, nbb, ncb, c, nc, rgbD, fl, z };
}

const VC = makeDefaultViewingConditions();

export function hexToRgb(hex: string): RgbTuple {
  const clean = hex.trim().replace(/^#/, "");
  if (!/^[0-9a-fA-F]{6}$/.test(clean)) {
    throw new Error(`Invalid 6-digit hex color: "${hex}"`);
  }
  return [
    Number.parseInt(clean.slice(0, 2), 16),
    Number.parseInt(clean.slice(2, 4), 16),
    Number.parseInt(clean.slice(4, 6), 16),
  ];
}

export function rgbToHex(rgb: RgbTuple): string {
  const clamp = (v: number) => Math.max(0, Math.min(255, Math.round(v)));
  return (
    "#" +
    clamp(rgb[0]).toString(16).padStart(2, "0") +
    clamp(rgb[1]).toString(16).padStart(2, "0") +
    clamp(rgb[2]).toString(16).padStart(2, "0")
  );
}

export function rgbToHexAlpha(rgb: RgbTuple, alpha: number): string {
  const a = Math.max(0, Math.min(255, Math.round(alpha * 255)));
  return rgbToHex(rgb) + a.toString(16).padStart(2, "0");
}

export function rgbToRgbaString(rgb: RgbTuple, alpha: number): string {
  const clamped = Math.max(0, Math.min(1, alpha));
  const rounded = Number(clamped.toFixed(3));
  return `rgba(${rgb[0]}, ${rgb[1]}, ${rgb[2]}, ${rounded})`;
}

export function alphaBlend(fg: RgbTuple, alpha: number, bg: RgbTuple): RgbTuple {
  const a = Math.max(0, Math.min(1, alpha));
  const r = Math.round(fg[0] * a + bg[0] * (1.0 - a));
  const g = Math.round(fg[1] * a + bg[1] * (1.0 - a));
  const b = Math.round(fg[2] * a + bg[2] * (1.0 - a));
  return [
    Math.max(0, Math.min(255, r)),
    Math.max(0, Math.min(255, g)),
    Math.max(0, Math.min(255, b)),
  ];
}

/**
 * Chromium crbug.com/1457314: if seed is #000000, substitute #010101 so libmonet
 * produces neutral blue rather than pink.
 */
export function normalizeSeedColor(hex: string): string {
  const rgb = hexToRgb(hex);
  if (rgb[0] === 0 && rgb[1] === 0 && rgb[2] === 0) {
    return "#010101";
  }
  return rgbToHex(rgb);
}

export function rgbToHsvHue(rgb: RgbTuple): number {
  const r = rgb[0] / 255;
  const g = rgb[1] / 255;
  const b = rgb[2] / 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const delta = max - min;
  if (delta === 0) return 0;
  let h = 0;
  if (max === r) {
    h = ((g - b) / delta) % 6;
  } else if (max === g) {
    h = (b - r) / delta + 2;
  } else {
    h = (r - g) / delta + 4;
  }
  return sanitizeDegrees(h * 60);
}

export function rgbToHct(rgb: RgbTuple): HctColor {
  const rl = linearized(rgb[0]);
  const gl = linearized(rgb[1]);
  const bl = linearized(rgb[2]);
  const [x, y, z] = matrixMul([rl, gl, bl], SRGB_TO_XYZ);
  const [rT, gT, bT] = matrixMul([x, y, z], XYZ_TO_CAM16RGB);
  const rD = VC.rgbD[0] * rT;
  const gD = VC.rgbD[1] * gT;
  const bD = VC.rgbD[2] * bT;
  const rAf = Math.pow((VC.fl * Math.abs(rD)) / 100.0, 0.42);
  const gAf = Math.pow((VC.fl * Math.abs(gD)) / 100.0, 0.42);
  const bAf = Math.pow((VC.fl * Math.abs(bD)) / 100.0, 0.42);
  const rA = Math.sign(rD) * ((400.0 * rAf) / (rAf + 27.13));
  const gA = Math.sign(gD) * ((400.0 * gAf) / (gAf + 27.13));
  const bA = Math.sign(bD) * ((400.0 * bAf) / (bAf + 27.13));
  const a = (11.0 * rA - 12.0 * gA + bA) / 11.0;
  const bC = (rA + gA - 2.0 * bA) / 9.0;
  const u = (20.0 * rA + 20.0 * gA + 21.0 * bA) / 20.0;
  const p2 = (40.0 * rA + 20.0 * gA + bA) / 20.0;
  const hue = sanitizeDegrees((Math.atan2(bC, a) * 180.0) / Math.PI);
  const ac = p2 * VC.nbb;
  const j = ac <= 0 ? 0 : 100.0 * Math.pow(ac / VC.aw, VC.c * VC.z);
  const huePrime = hue < 20.14 ? hue + 360.0 : hue;
  const eHue = 0.25 * (Math.cos((huePrime * Math.PI) / 180.0 + 2.0) + 3.8);
  const p1 = (50000.0 / 13.0) * eHue * VC.nc * VC.ncb;
  const t = (p1 * Math.hypot(a, bC)) / (u + 0.305);
  const alpha =
    t <= 0 ? 0 : Math.pow(t, 0.9) * Math.pow(1.64 - Math.pow(0.29, VC.n), 0.73);
  const chroma = alpha * Math.sqrt(j / 100.0);
  const tone = lstarFromY(y);
  return { hue, chroma, tone };
}

function cam16JchToRgbLinear(
  j: number,
  chroma: number,
  hue: number,
): readonly [number, number, number, number] | null {
  const alpha = chroma === 0 || j === 0 ? 0 : chroma / Math.sqrt(j / 100.0);
  const t =
    alpha > 0
      ? Math.pow(alpha / Math.pow(1.64 - Math.pow(0.29, VC.n), 0.73), 1.0 / 0.9)
      : 0;
  const hRad = (hue * Math.PI) / 180.0;
  const eHue = 0.25 * (Math.cos(hRad + 2.0) + 3.8);
  const ac = VC.aw * Math.pow(j / 100.0, 1.0 / VC.c / VC.z);
  const p1 = eHue * (50000.0 / 13.0) * VC.nc * VC.ncb;
  const p2 = ac / VC.nbb;
  const hSin = Math.sin(hRad);
  const hCos = Math.cos(hRad);
  const gamma =
    (23.0 * (p2 + 0.305) * t) /
    (23.0 * p1 + 11.0 * t * hCos + 108.0 * t * hSin);
  const a = gamma * hCos;
  const b = gamma * hSin;
  const rA = (460.0 * p2 + 451.0 * a + 288.0 * b) / 1403.0;
  const gA = (460.0 * p2 - 891.0 * a - 261.0 * b) / 1403.0;
  const bA = (460.0 * p2 - 220.0 * a - 6300.0 * b) / 1403.0;

  const invAdapt = (val: number, rd: number): number | null => {
    if (Math.abs(val) >= 399.999) return null;
    const base = (27.13 * Math.abs(val)) / (400.0 - Math.abs(val));
    return (Math.sign(val) * (100.0 / VC.fl) * Math.pow(base, 1.0 / 0.42)) / rd;
  };

  const rF = invAdapt(rA, VC.rgbD[0]);
  const gF = invAdapt(gA, VC.rgbD[1]);
  const bF = invAdapt(bA, VC.rgbD[2]);
  if (rF === null || gF === null || bF === null) return null;
  const [x, y, z] = matrixMul([rF, gF, bF], CAM16RGB_TO_XYZ);
  const [rl, gl, bl] = matrixMul([x, y, z], XYZ_TO_SRGB);
  return [rl, gl, bl, y];
}

export function hctToRgb(hue: number, chroma: number, tone: number): RgbTuple {
  if (tone <= 0.0001) return [0, 0, 0];
  if (tone >= 99.9999) return [255, 255, 255];

  const targetY = yFromLstar(tone);

  const inGamut = (
    res: readonly [number, number, number, number] | null,
  ): boolean => {
    if (res === null) return false;
    const [rl, gl, bl] = res;
    const eps = -1e-4;
    return (
      rl >= eps &&
      rl <= 100.0 + 1e-4 &&
      gl >= eps &&
      gl <= 100.0 + 1e-4 &&
      bl >= eps &&
      bl <= 100.0 + 1e-4
    );
  };

  const findJForChroma = (
    c: number,
  ): readonly [number, number, number, number] | null => {
    let low = 0.0;
    let high = 100.0;
    let best: readonly [number, number, number, number] | null = null;
    for (let i = 0; i < 55; i++) {
      const mid = (low + high) / 2.0;
      const res = cam16JchToRgbLinear(mid, c, hue);
      if (res === null) {
        high = mid;
        continue;
      }
      if (res[3] < targetY) {
        low = mid;
      } else {
        high = mid;
      }
      best = res;
    }
    if (best === null || Math.abs(best[3] - targetY) > 0.05) {
      return null;
    }
    return best;
  };

  let res = findJForChroma(chroma);
  if (!inGamut(res)) {
    let cLow = 0.0;
    let cHigh = chroma;
    res = findJForChroma(0.0);
    for (let i = 0; i < 55; i++) {
      const cMid = (cLow + cHigh) / 2.0;
      const r2 = findJForChroma(cMid);
      if (inGamut(r2)) {
        cLow = cMid;
        res = r2;
      } else {
        cHigh = cMid;
      }
    }
  }
  if (res === null) return [128, 128, 128];
  return [delinearized(res[0]), delinearized(res[1]), delinearized(res[2])];
}

export class TonalPalette {
  readonly hue: number;
  readonly chroma: number;
  private readonly cache = new Map<number, RgbTuple>();

  constructor(hue: number, chroma: number) {
    this.hue = sanitizeDegrees(hue);
    this.chroma = Math.max(0, chroma);
  }

  toneRgb(tone: number): RgbTuple {
    const cached = this.cache.get(tone);
    if (cached) return cached;
    const rgb = hctToRgb(this.hue, this.chroma, tone);
    this.cache.set(tone, rgb);
    return rgb;
  }

  toneHex(tone: number): string {
    return rgbToHex(this.toneRgb(tone));
  }
}

function getRotatedHue(
  sourceHue: number,
  table: readonly (readonly [number, number])[],
): number {
  for (const [limit, delta] of table) {
    if (limit >= sourceHue) {
      return sanitizeDegrees(sourceHue + delta);
    }
  }
  return sourceHue;
}

function getAdjustedChroma(
  sourceHue: number,
  table: readonly (readonly [number, number])[],
): number {
  for (const [limit, chroma] of table) {
    if (limit >= sourceHue) {
      return chroma;
    }
  }
  return table[0][1];
}

const VIBRANT_SECONDARY_ROTATIONS: readonly (readonly [number, number])[] = [
  [0, 18],
  [41, 15],
  [61, 10],
  [101, 12],
  [131, 15],
  [181, 18],
  [251, 15],
  [301, 12],
  [360, 12],
];

const VIBRANT_TERTIARY_ROTATIONS: readonly (readonly [number, number])[] = [
  [0, 35],
  [41, 30],
  [61, 20],
  [101, 25],
  [131, 30],
  [181, 35],
  [251, 30],
  [301, 25],
  [360, 25],
];

const NEUTRAL_PRIMARY_CHROMA: readonly (readonly [number, number])[] = [
  [0, 12.0],
  [260, 12.0],
  [315, 20.0],
  [360, 12.0],
];

const EXPRESSIVE_SECONDARY_ROTATIONS: readonly (readonly [number, number])[] = [
  [0, 45],
  [21, 95],
  [51, 45],
  [121, 20],
  [151, 45],
  [191, 90],
  [271, 45],
  [321, 45],
  [360, 45],
];

const EXPRESSIVE_TERTIARY_ROTATIONS: readonly (readonly [number, number])[] = [
  [0, 120],
  [21, 120],
  [51, 20],
  [121, 45],
  [151, 20],
  [191, 15],
  [271, 20],
  [321, 120],
  [360, 120],
];

export interface CoreTonalPalettes {
  primary: TonalPalette;
  secondary: TonalPalette;
  tertiary: TonalPalette;
  neutral: TonalPalette;
  neutralvariant: TonalPalette;
  error: TonalPalette;
}

/**
 * Material Color Utilities 2026 CMF error hue table (`SchemeCmf.getErrorHue`).
 */
function getCmfErrorHue(primaryHue: number, tertiaryHue: number): number {
  if (primaryHue <= 8) {
    return tertiaryHue <= 24 ? 28 : tertiaryHue <= 32 ? 16 : 20;
  } else if (primaryHue <= 16) {
    return tertiaryHue <= 24 ? 32 : tertiaryHue <= 32 ? 20 : 24;
  } else if (primaryHue <= 20) {
    return tertiaryHue <= 28 ? 32 : tertiaryHue <= 32 ? 24 : 28;
  } else if (primaryHue <= 28) {
    return tertiaryHue <= 24 ? 32 : 16;
  } else if (primaryHue <= 32) {
    return tertiaryHue <= 20 ? 24 : tertiaryHue <= 28 ? 16 : 20;
  } else if (primaryHue <= 40) {
    return tertiaryHue > 20 && tertiaryHue <= 28 ? 16 : 24;
  } else if (primaryHue <= 152) {
    return tertiaryHue > 24 && tertiaryHue <= 36 ? 20 : 32;
  } else if (primaryHue <= 272) {
    return tertiaryHue > 20 && tertiaryHue <= 28 ? 16 : 24;
  }
  return tertiaryHue > 12 && tertiaryHue <= 28 ? 32 : 16;
}

/**
 * Exact implementation of Chromium ui::GeneratePalette (ui/color/dynamic_color/palette_factory.cc),
 * extended with Material 3 Expressive (`2025`) and Material Color Spec 2026 CMF (`2026`).
 */
export function generateCorePalettes(
  seedHex: string,
  scheme: ColorScheme,
  specVersion: ColorSpecVersion = "2021",
): CoreTonalPalettes {
  const effectiveSeed = normalizeSeedColor(seedHex);
  const { hue, chroma: seedChroma } = rgbToHct(hexToRgb(effectiveSeed));
  const error = new TonalPalette(25.0, 84.0);

  if (specVersion === "2026") {
    const errChroma = Math.max(seedChroma, 50.0);
    switch (scheme) {
      case "tonal_spot": {
        const tertiaryHue = sanitizeDegrees(hue + 60.0);
        return {
          primary: new TonalPalette(hue, seedChroma),
          secondary: new TonalPalette(hue, seedChroma * 0.5),
          tertiary: new TonalPalette(tertiaryHue, seedChroma * 0.75),
          neutral: new TonalPalette(hue, seedChroma * 0.2),
          neutralvariant: new TonalPalette(hue, seedChroma * 0.34),
          error: new TonalPalette(getCmfErrorHue(hue, tertiaryHue), errChroma),
        };
      }
      case "vibrant": {
        const secondaryHue = getRotatedHue(hue, VIBRANT_SECONDARY_ROTATIONS);
        const tertiaryHue = getRotatedHue(hue, VIBRANT_TERTIARY_ROTATIONS);
        return {
          primary: new TonalPalette(hue, 200.0),
          secondary: new TonalPalette(secondaryHue, Math.max(36.0, seedChroma * 0.65)),
          tertiary: new TonalPalette(tertiaryHue, Math.max(44.0, seedChroma * 0.85)),
          neutral: new TonalPalette(hue, Math.min(18.0, Math.max(10.0, seedChroma * 0.22))),
          neutralvariant: new TonalPalette(hue, Math.min(28.0, Math.max(16.0, seedChroma * 0.34))),
          error: new TonalPalette(getCmfErrorHue(hue, tertiaryHue), errChroma),
        };
      }
      case "neutral":
      case "static": {
        const baseNeutralChroma = getAdjustedChroma(hue, NEUTRAL_PRIMARY_CHROMA);
        return {
          primary: new TonalPalette(hue, Math.max(baseNeutralChroma + 4.0, seedChroma * 0.35)),
          secondary: new TonalPalette(hue, Math.max(10.0, seedChroma * 0.22)),
          tertiary: new TonalPalette(hue, Math.max(20.0, seedChroma * 0.35)),
          neutral: new TonalPalette(hue, Math.min(8.0, Math.max(4.0, seedChroma * 0.1))),
          neutralvariant: new TonalPalette(hue, Math.min(12.0, Math.max(6.0, seedChroma * 0.17))),
          error: new TonalPalette(getCmfErrorHue(hue, hue), errChroma),
        };
      }
      case "expressive": {
        const primaryHue = sanitizeDegrees(hue - 90.0);
        const secondaryHue = getRotatedHue(hue, EXPRESSIVE_SECONDARY_ROTATIONS);
        const tertiaryHue = getRotatedHue(hue, EXPRESSIVE_TERTIARY_ROTATIONS);
        return {
          primary: new TonalPalette(primaryHue, Math.max(52.0, seedChroma)),
          secondary: new TonalPalette(secondaryHue, Math.max(36.0, seedChroma * 0.65)),
          tertiary: new TonalPalette(tertiaryHue, Math.max(44.0, seedChroma * 0.85)),
          neutral: new TonalPalette(hue, Math.min(18.0, Math.max(10.0, seedChroma * 0.22))),
          neutralvariant: new TonalPalette(hue, Math.min(28.0, Math.max(16.0, seedChroma * 0.34))),
          error: new TonalPalette(getCmfErrorHue(primaryHue, tertiaryHue), errChroma),
        };
      }
    }
  }

  const expressive2025 = specVersion === "2025";

  switch (scheme) {
    case "tonal_spot":
      return {
        primary: new TonalPalette(hue, expressive2025 ? 48.0 : 40.0),
        secondary: new TonalPalette(hue, expressive2025 ? 20.0 : 16.0),
        tertiary: new TonalPalette(
          sanitizeDegrees(hue + 60.0),
          expressive2025 ? 30.0 : 24.0,
        ),
        neutral: new TonalPalette(hue, expressive2025 ? 8.0 : 6.0),
        neutralvariant: new TonalPalette(hue, expressive2025 ? 12.0 : 8.0),
        error,
      };
    case "vibrant":
      return {
        primary: new TonalPalette(hue, 200.0),
        secondary: new TonalPalette(
          getRotatedHue(hue, VIBRANT_SECONDARY_ROTATIONS),
          expressive2025 ? 32.0 : 24.0,
        ),
        tertiary: new TonalPalette(
          getRotatedHue(hue, VIBRANT_TERTIARY_ROTATIONS),
          expressive2025 ? 40.0 : 32.0,
        ),
        neutral: new TonalPalette(hue, expressive2025 ? 12.0 : 8.0),
        neutralvariant: new TonalPalette(hue, expressive2025 ? 16.0 : 12.0),
        error,
      };
    case "neutral":
    case "static": {
      const baseNeutralChroma = getAdjustedChroma(hue, NEUTRAL_PRIMARY_CHROMA);
      return {
        primary: new TonalPalette(
          hue,
          expressive2025 ? baseNeutralChroma + 4.0 : baseNeutralChroma,
        ),
        secondary: new TonalPalette(hue, expressive2025 ? 10.0 : 8.0),
        tertiary: new TonalPalette(hue, expressive2025 ? 20.0 : 16.0),
        neutral: new TonalPalette(hue, expressive2025 ? 4.0 : 2.0),
        neutralvariant: new TonalPalette(hue, expressive2025 ? 4.0 : 2.0),
        error,
      };
    }
    case "expressive":
      return {
        primary: new TonalPalette(
          sanitizeDegrees(hue - 90.0),
          expressive2025 ? 48.0 : 40.0,
        ),
        secondary: new TonalPalette(
          getRotatedHue(hue, EXPRESSIVE_SECONDARY_ROTATIONS),
          expressive2025 ? 32.0 : 24.0,
        ),
        tertiary: new TonalPalette(
          getRotatedHue(hue, EXPRESSIVE_TERTIARY_ROTATIONS),
          expressive2025 ? 40.0 : 32.0,
        ),
        neutral: new TonalPalette(hue, expressive2025 ? 12.0 : 8.0),
        neutralvariant: new TonalPalette(hue, expressive2025 ? 16.0 : 12.0),
        error,
      };
  }
}

export interface HarmonizedTonalPalettes {
  red: TonalPalette;
  green: TonalPalette;
  yellow: TonalPalette;
  blue: TonalPalette;
}

const HARMONIZED_SECTORS: readonly {
  maxAngle: number;
  red: string;
  green: string;
  yellow: string;
  blue: string;
}[] = [
  { maxAngle: 49, red: "#f95c45", green: "#5ba22f", yellow: "#ef9800", blue: "#3f5aa9" },
  { maxAngle: 159, red: "#ea7135", green: "#4fa834", yellow: "#fbbc04", blue: "#00829d" },
  { maxAngle: 219, red: "#ea6235", green: "#34a866", yellow: "#fbc104", blue: "#00829d" },
  { maxAngle: 360, red: "#ea3553", green: "#34a87a", yellow: "#fba904", blue: "#3f5aa9" },
];

/**
 * Exact implementation of ash/style/harmonized_colors.cc (4 HSV hue sectors).
 * When harmonizeStatus is false, pins to default Google Blue sector (index 2).
 */
export function generateHarmonizedPalettes(
  seedHex: string,
  harmonizeStatus: boolean,
): HarmonizedTonalPalettes {
  const effectiveSeed = normalizeSeedColor(seedHex);
  const hsvDeg = Math.round(rgbToHsvHue(hexToRgb(effectiveSeed)));
  const sector = harmonizeStatus
    ? (HARMONIZED_SECTORS.find((s) => hsvDeg <= s.maxAngle) ?? HARMONIZED_SECTORS[3])
    : HARMONIZED_SECTORS[2];

  const makeFromHex = (hx: string): TonalPalette => {
    const hct = rgbToHct(hexToRgb(hx));
    return new TonalPalette(hct.hue, hct.chroma);
  };

  return {
    red: makeFromHex(sector.red),
    green: makeFromHex(sector.green),
    yellow: makeFromHex(sector.yellow),
    blue: makeFromHex(sector.blue),
  };
}

export interface SparkleTonalPalettes {
  analog: TonalPalette;
  muted: TonalPalette;
  complement: TonalPalette;
}

/**
 * Exact implementation of ash/style/sparkle_colors.cc.
 */
export function generateSparklePalettes(seedHex: string): SparkleTonalPalettes {
  const effectiveSeed = normalizeSeedColor(seedHex);
  const { hue } = rgbToHct(hexToRgb(effectiveSeed));
  if (hue > 49.0 && hue < 121.0) {
    return {
      analog: new TonalPalette(283.0, 60.0),
      muted: new TonalPalette(273.0, 35.0),
      complement: new TonalPalette(170.0, 30.0),
    };
  }
  return {
    analog: new TonalPalette(303.0, 60.0),
    muted: new TonalPalette(293.0, 35.0),
    complement: new TonalPalette(150.0, 30.0),
  };
}

/**
 * WCAG 2.1 relative luminance and contrast helpers.
 */
export function relativeLuminance(rgb: RgbTuple): number {
  const channel = (c: number): number => {
    const s = c / 255.0;
    return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * channel(rgb[0]) + 0.7152 * channel(rgb[1]) + 0.0722 * channel(rgb[2]);
}

export function contrastRatio(hexA: string, hexB: string): number {
  const l1 = relativeLuminance(hexToRgb(hexA));
  const l2 = relativeLuminance(hexToRgb(hexB));
  const lighter = Math.max(l1, l2);
  const darker = Math.min(l1, l2);
  return Number(((lighter + 0.05) / (darker + 0.05)).toFixed(2));
}

export function wcagCheck(fgHex: string, bgHex: string): WcagContrastCheck {
  const ratio = contrastRatio(fgHex, bgHex);
  return {
    ratio,
    aa: ratio >= 4.5,
    aaa: ratio >= 7.0,
    aaLarge: ratio >= 3.0,
  };
}
