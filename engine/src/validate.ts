import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import type { ChromeOSThemeConfig, ValidationIssue, ValidationResult } from "./types.ts";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_PLUGIN_SHELL_DIR = path.resolve(__dirname, "..", "..", "chromeos-shell");

const HEX6_RE = /^#[0-9a-fA-F]{6}$/;

const VALID_PRESETS = new Set([
  "authentic-dark",
  "authentic-light",
  "vibrant-dark",
  "expressive-dark",
  "neutral-dark",
  "static-blue",
  "opaque-performance",
  "compact-dark",
  "authentic_dark",
  "authentic_light",
  "vibrant_dark",
  "expressive_dark",
  "neutral_dark",
  "static_blue",
  "opaque_performance",
  "compact_dark",
  "custom",
]);

const VALID_MODES = new Set(["dark", "light", "auto"]);
const VALID_SOURCES = new Set(["wallpaper", "static"]);
const VALID_SCHEMES = new Set(["tonal_spot", "vibrant", "neutral", "expressive", "static"]);
const VALID_SHADOWS = new Set(["none", "elevation_4", "elevation_12", "elevation_24"]);
const VALID_POSITIONS = new Set(["bottom", "left", "right"]);
const VALID_DENSITIES = new Set(["dense", "semi_dense", "comfortable"]);
const VALID_STYLES = new Set(["docked", "floating"]);

function isPlainObject(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function checkAllowedKeys(
  obj: Record<string, unknown>,
  allowed: readonly string[],
  basePath: string,
  errors: ValidationIssue[],
): void {
  const set = new Set(allowed);
  for (const key of Object.keys(obj)) {
    if (!set.has(key)) {
      errors.push({
        path: basePath ? `${basePath}.${key}` : key,
        message: `Unknown property "${key}"`,
      });
    }
  }
}

function checkNumber(
  value: unknown,
  path: string,
  min: number,
  max: number,
  integer: boolean,
  errors: ValidationIssue[],
): void {
  if (typeof value !== "number" || !Number.isFinite(value)) {
    errors.push({ path, message: `Expected ${integer ? "integer" : "number"}` });
    return;
  }
  if (integer && !Number.isInteger(value)) {
    errors.push({ path, message: `Expected integer, got ${value}` });
  }
  if (value < min || value > max) {
    errors.push({ path, message: `Value ${value} out of range [${min}, ${max}]` });
  }
}

function checkBoolean(value: unknown, path: string, errors: ValidationIssue[]): void {
  if (typeof value !== "boolean") {
    errors.push({ path, message: "Expected boolean" });
  }
}

function checkEnum(
  value: unknown,
  allowed: ReadonlySet<string>,
  path: string,
  errors: ValidationIssue[],
): void {
  if (typeof value !== "string" || !allowed.has(value)) {
    errors.push({
      path,
      message: `Expected one of [${Array.from(allowed).join(", ")}]`,
    });
  }
}

/**
 * Validates a parsed JSON object strictly against `schema/chromeos-theme.schema.json`.
 */
export function validateThemeConfig(input: unknown): ValidationResult {
  const errors: ValidationIssue[] = [];
  if (!isPlainObject(input)) {
    return { valid: false, errors: [{ path: "$", message: "Root must be a JSON object" }] };
  }

  checkAllowedKeys(
    input,
    [
      "schemaVersion",
      "name",
      "description",
      "preset",
      "color",
      "material",
      "geometry",
      "shelf",
      "quickSettings",
      "typography",
      "motion",
      "resolvedTokens",
    ],
    "",
    errors,
  );

  if (input.schemaVersion !== 1) {
    errors.push({ path: "schemaVersion", message: "Must equal 1" });
  }
  if (input.name !== undefined) {
    if (typeof input.name !== "string" || input.name.length < 1 || input.name.length > 80) {
      errors.push({ path: "name", message: "Expected string of length 1..80" });
    }
  }
  if (input.description !== undefined) {
    if (typeof input.description !== "string" || input.description.length > 240) {
      errors.push({ path: "description", message: "Expected string of length <= 240" });
    }
  }
  if (input.preset !== undefined) {
    checkEnum(input.preset, VALID_PRESETS, "preset", errors);
  }

  // color
  if (!isPlainObject(input.color)) {
    errors.push({ path: "color", message: "Required object" });
  } else {
    checkAllowedKeys(
      input.color,
      ["mode", "source", "seedColor", "scheme", "specVersion", "harmonizeStatus"],
      "color",
      errors,
    );
    checkEnum(input.color.mode, VALID_MODES, "color.mode", errors);
    checkEnum(input.color.source, VALID_SOURCES, "color.source", errors);
    if (typeof input.color.seedColor !== "string" || !HEX6_RE.test(input.color.seedColor)) {
      errors.push({ path: "color.seedColor", message: "Expected 6-digit hex (#RRGGBB)" });
    }
    checkEnum(input.color.scheme, VALID_SCHEMES, "color.scheme", errors);
    if (input.color.specVersion !== undefined) {
      checkEnum(input.color.specVersion, new Set(["2021", "2025", "2026"]), "color.specVersion", errors);
    }
    checkBoolean(input.color.harmonizeStatus, "color.harmonizeStatus", errors);
  }

  // material
  if (!isPlainObject(input.material)) {
    errors.push({ path: "material", message: "Required object" });
  } else {
    checkAllowedKeys(
      input.material,
      [
        "blurEnabled",
        "blurSigma",
        "blurQuality",
        "surfaceOpacity",
        "toastOpacity",
        "highlightBorder",
        "bubbleShadow",
      ],
      "material",
      errors,
    );
    checkBoolean(input.material.blurEnabled, "material.blurEnabled", errors);
    checkNumber(input.material.blurSigma, "material.blurSigma", 0, 60, false, errors);
    checkNumber(input.material.blurQuality, "material.blurQuality", 0.1, 1.0, false, errors);
    checkNumber(input.material.surfaceOpacity, "material.surfaceOpacity", 0.65, 1.0, false, errors);
    checkNumber(input.material.toastOpacity, "material.toastOpacity", 0.65, 1.0, false, errors);
    if (!isPlainObject(input.material.highlightBorder)) {
      errors.push({ path: "material.highlightBorder", message: "Required object" });
    } else {
      checkAllowedKeys(
        input.material.highlightBorder,
        ["enabled", "innerOpacityScale"],
        "material.highlightBorder",
        errors,
      );
      checkBoolean(
        input.material.highlightBorder.enabled,
        "material.highlightBorder.enabled",
        errors,
      );
      checkNumber(
        input.material.highlightBorder.innerOpacityScale,
        "material.highlightBorder.innerOpacityScale",
        0.0,
        2.0,
        false,
        errors,
      );
    }
    checkEnum(input.material.bubbleShadow, VALID_SHADOWS, "material.bubbleShadow", errors);
  }

  // geometry
  if (!isPlainObject(input.geometry)) {
    errors.push({ path: "geometry", message: "Required object" });
  } else {
    checkAllowedKeys(
      input.geometry,
      [
        "radiusScale",
        "bubbleRadius",
        "launcherRadius",
        "cardRadius",
        "stackedInnerRadius",
        "windowCornerRadius",
        "workAreaPadding",
      ],
      "geometry",
      errors,
    );
    checkNumber(input.geometry.radiusScale, "geometry.radiusScale", 0.0, 1.5, false, errors);
    checkNumber(input.geometry.bubbleRadius, "geometry.bubbleRadius", 8, 32, true, errors);
    checkNumber(input.geometry.launcherRadius, "geometry.launcherRadius", 8, 28, true, errors);
    checkNumber(input.geometry.cardRadius, "geometry.cardRadius", 4, 24, true, errors);
    checkNumber(
      input.geometry.stackedInnerRadius,
      "geometry.stackedInnerRadius",
      0,
      12,
      true,
      errors,
    );
    checkNumber(
      input.geometry.windowCornerRadius,
      "geometry.windowCornerRadius",
      0,
      20,
      true,
      errors,
    );
    checkNumber(input.geometry.workAreaPadding, "geometry.workAreaPadding", 0, 24, true, errors);
  }

  // shelf
  if (!isPlainObject(input.shelf)) {
    errors.push({ path: "shelf", message: "Required object" });
  } else {
    checkAllowedKeys(
      input.shelf,
      ["position", "density", "style", "opaqueOnMaximized", "showDatePill", "autoHide"],
      "shelf",
      errors,
    );
    checkEnum(input.shelf.position, VALID_POSITIONS, "shelf.position", errors);
    checkEnum(input.shelf.density, VALID_DENSITIES, "shelf.density", errors);
    checkEnum(input.shelf.style, VALID_STYLES, "shelf.style", errors);
    checkBoolean(input.shelf.opaqueOnMaximized, "shelf.opaqueOnMaximized", errors);
    checkBoolean(input.shelf.showDatePill, "shelf.showDatePill", errors);
    checkBoolean(input.shelf.autoHide, "shelf.autoHide", errors);
  }

  // quickSettings
  if (!isPlainObject(input.quickSettings)) {
    errors.push({ path: "quickSettings", message: "Required object" });
  } else {
    checkAllowedKeys(
      input.quickSettings,
      ["width", "detailedViewHeight", "showMediaPlayer", "showBatteryPill"],
      "quickSettings",
      errors,
    );
    checkNumber(input.quickSettings.width, "quickSettings.width", 360, 440, true, errors);
    checkNumber(
      input.quickSettings.detailedViewHeight,
      "quickSettings.detailedViewHeight",
      380,
      560,
      true,
      errors,
    );
    checkBoolean(input.quickSettings.showMediaPlayer, "quickSettings.showMediaPlayer", errors);
    checkBoolean(input.quickSettings.showBatteryPill, "quickSettings.showBatteryPill", errors);
  }

  // typography
  if (!isPlainObject(input.typography)) {
    errors.push({ path: "typography", message: "Required object" });
  } else {
    checkAllowedKeys(
      input.typography,
      ["displayFamily", "uiFamily", "fallbackStack", "scale"],
      "typography",
      errors,
    );
    if (typeof input.typography.displayFamily !== "string" || input.typography.displayFamily.length === 0) {
      errors.push({ path: "typography.displayFamily", message: "Expected non-empty string" });
    }
    if (typeof input.typography.uiFamily !== "string" || input.typography.uiFamily.length === 0) {
      errors.push({ path: "typography.uiFamily", message: "Expected non-empty string" });
    }
    if (
      !Array.isArray(input.typography.fallbackStack) ||
      !input.typography.fallbackStack.every((f) => typeof f === "string" && f.length > 0)
    ) {
      errors.push({
        path: "typography.fallbackStack",
        message: "Expected array of non-empty font strings",
      });
    }
    checkNumber(input.typography.scale, "typography.scale", 0.85, 1.25, false, errors);
  }

  // motion
  if (!isPlainObject(input.motion)) {
    errors.push({ path: "motion", message: "Required object" });
  } else {
    checkAllowedKeys(input.motion, ["enabled", "durationScale"], "motion", errors);
    checkBoolean(input.motion.enabled, "motion.enabled", errors);
    checkNumber(input.motion.durationScale, "motion.durationScale", 0.5, 1.5, false, errors);
  }

  return { valid: errors.length === 0, errors };
}

export function assertValidThemeConfig(input: unknown): ChromeOSThemeConfig {
  const result = validateThemeConfig(input);
  if (!result.valid) {
    const details = result.errors.map((e) => `  - ${e.path}: ${e.message}`).join("\n");
    throw new Error(`Invalid chromeos-theme.json:\n${details}`);
  }
  return input as ChromeOSThemeConfig;
}

export interface NoctaliaValidateResult {
  ok: boolean;
  exitCode: number;
  stdout: string;
  stderr: string;
  warnings: string[];
  errors: string[];
}

export interface NoctaliaValidateOptions {
  pluginShellDir?: string;
}

/**
 * Runs `noctalia config validate` in an isolated `/tmp` environment without touching
 * `~/.config/noctalia`, `~/.local/state/noctalia`, or `~/.local/share/noctalia`.
 * When `chromeos-shell/` is present, links it into temp `NOCTALIA_DATA_HOME/noctalia/plugins/chromeos-shell`
 * with a companion `00-plugins.toml` enabling `bergabruh/chromeos-shell` so `bergabruh/chromeos-shell:shelf-status`
 * validates cleanly with 0 errors and 0 warnings.
 */
export function runNoctaliaConfigValidate(
  tomlPath: string,
  options: NoctaliaValidateOptions = {},
): NoctaliaValidateResult {
  const pluginDir = options.pluginShellDir ?? REPO_PLUGIN_SHELL_DIR;
  const hasPlugin = fs.existsSync(path.join(pluginDir, "plugin.toml"));
  const sandboxDir = fs.mkdtempSync(path.join(os.tmpdir(), "noctalia-chromeos-cfgval-"));

  try {
    const dataHome = path.join(sandboxDir, "data");
    const stateHome = path.join(sandboxDir, "state");
    const cfgDir = path.join(sandboxDir, "cfg");
    fs.mkdirSync(dataHome, { recursive: true });
    fs.mkdirSync(stateHome, { recursive: true });
    fs.mkdirSync(cfgDir, { recursive: true });

    let validateTarget = tomlPath;
    if (hasPlugin) {
      const pluginsDir = path.join(dataHome, "noctalia", "plugins");
      fs.mkdirSync(pluginsDir, { recursive: true });
      fs.symlinkSync(pluginDir, path.join(pluginsDir, "chromeos-shell"));
      fs.writeFileSync(
        path.join(cfgDir, "00-plugins.toml"),
        '[plugins]\nenabled = ["bergabruh/chromeos-shell"]\n',
        "utf8",
      );
      fs.copyFileSync(tomlPath, path.join(cfgDir, "90-chromeos.toml"));
      validateTarget = cfgDir;
    }

    const childEnv: NodeJS.ProcessEnv = {
      ...process.env,
      NOCTALIA_DATA_HOME: dataHome,
      NOCTALIA_STATE_HOME: stateHome,
    };

    try {
      const stdout = execFileSync("noctalia", ["config", "validate", validateTarget], {
        env: childEnv,
        encoding: "utf8",
        stdio: ["ignore", "pipe", "pipe"],
      });
      const combined = stdout.split(/\r?\n/).filter(Boolean);
      const warnings = combined.filter((l) => /\[WRN\]|\bWARN\b|warning/i.test(l));
      return { ok: true, exitCode: 0, stdout, stderr: "", warnings, errors: [] };
    } catch (err: unknown) {
      const e = err as { status?: number; stdout?: string; stderr?: string; message?: string };
      const stdout = typeof e.stdout === "string" ? e.stdout : "";
      const stderr = typeof e.stderr === "string" ? e.stderr : (e.message ?? "");
      const lines = `${stdout}\n${stderr}`.split(/\r?\n/).filter(Boolean);
      const warnings = lines.filter((l) => /\[WRN\]|\bWARN\b|warning/i.test(l));
      const errors = lines.filter((l) => /\[ERR\]|\bERR\b|error/i.test(l));
      return {
        ok: false,
        exitCode: typeof e.status === "number" ? e.status : 1,
        stdout,
        stderr,
        warnings,
        errors: errors.length > 0 ? errors : [stderr.trim() || "noctalia config validate failed"],
      };
    }
  } finally {
    fs.rmSync(sandboxDir, { recursive: true, force: true });
  }
}
