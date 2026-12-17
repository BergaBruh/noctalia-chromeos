import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { emitNiriKdl } from "./emit-niri-kdl.ts";
import { emitNoctaliaToml, resolveNoctaliaCornerRadiusScale } from "./emit-noctalia-toml.ts";
import { computeChromeOSTokens, resolveActiveMode, resolveEffectiveBlur } from "./tokens.ts";
import type {
  ChromeOSThemeConfig,
  CompiledBundle,
  PresetSummary,
} from "./types.ts";
import {
  assertValidThemeConfig,
  runNoctaliaConfigValidate,
  type NoctaliaValidateResult,
} from "./validate.ts";

export function readThemeFile(themePath: string): ChromeOSThemeConfig {
  const raw = fs.readFileSync(themePath, "utf8");
  const parsed: unknown = JSON.parse(raw);
  return assertValidThemeConfig(parsed);
}

export function compileTheme(config: ChromeOSThemeConfig): CompiledBundle {
  const validConfig = assertValidThemeConfig(config);
  const { palette, tokens, resolvedTheme } = computeChromeOSTokens(validConfig);
  const noctaliaToml = emitNoctaliaToml(validConfig);
  const niriKdl = emitNiriKdl(validConfig, tokens);
  return { palette, tokens, noctaliaToml, niriKdl, resolvedTheme };
}

export interface CompileToDirResult {
  outDir: string;
  files: {
    palette: string;
    tokens: string;
    noctaliaToml: string;
    niriKdl: string;
  };
  bundle: CompiledBundle;
}

export function compileThemeToDir(
  themePath: string,
  outDir: string,
): CompileToDirResult {
  const config = readThemeFile(themePath);
  const bundle = compileTheme(config);
  const resolvedOut = path.resolve(outDir);
  fs.mkdirSync(resolvedOut, { recursive: true });

  const palettePath = path.join(resolvedOut, "palette.json");
  const tokensPath = path.join(resolvedOut, "tokens.json");
  const tomlPath = path.join(resolvedOut, "90-chromeos.toml");
  const kdlPath = path.join(resolvedOut, "chromeos-blur.kdl");

  fs.writeFileSync(palettePath, JSON.stringify(bundle.palette, null, 2) + "\n", "utf8");
  fs.writeFileSync(tokensPath, JSON.stringify(bundle.tokens, null, 2) + "\n", "utf8");
  fs.writeFileSync(tomlPath, bundle.noctaliaToml, "utf8");
  fs.writeFileSync(kdlPath, bundle.niriKdl, "utf8");

  return {
    outDir: resolvedOut,
    files: {
      palette: palettePath,
      tokens: tokensPath,
      noctaliaToml: tomlPath,
      niriKdl: kdlPath,
    },
    bundle,
  };
}

export interface ApplyThemeOptions {
  configHome?: string;
  stateHome?: string;
  niriOut?: string;
  noReload?: boolean;
}

export interface ApplyThemeResult {
  configHome: string;
  writtenFiles: string[];
  reloaded: boolean;
  reloadCommands: string[];
  reloadWarnings: string[];
}

/**
 * Resolves the directory where Noctalia reads `*.toml` and `palettes/*.json`.
 * Noctalia v5.6.0 reads `$NOCTALIA_CONFIG_HOME/noctalia/*.toml`, so when
 * `--config-home` is omitted and `NOCTALIA_CONFIG_HOME` is set, append `noctalia`
 * unless the path already ends with `noctalia`.
 */
export function resolveNoctaliaConfigDir(
  explicitConfigHome?: string,
  envConfigHome: string | undefined = process.env.NOCTALIA_CONFIG_HOME,
): string {
  if (explicitConfigHome && explicitConfigHome.trim().length > 0) {
    return path.resolve(explicitConfigHome);
  }
  if (envConfigHome && envConfigHome.trim().length > 0) {
    const resolved = path.resolve(envConfigHome);
    return path.basename(resolved) === "noctalia"
      ? resolved
      : path.join(resolved, "noctalia");
  }
  return path.join(os.homedir(), ".config", "noctalia");
}

/**
 * Converts a concrete Noctalia config/state directory into the parent env var
 * expected by `/usr/bin/noctalia` (`NOCTALIA_CONFIG_HOME` / `NOCTALIA_STATE_HOME`),
 * which appends `/noctalia/` internally.
 */
export function toNoctaliaEnvHome(dir: string): string {
  const resolved = path.resolve(dir);
  return path.basename(resolved) === "noctalia" ? path.dirname(resolved) : resolved;
}

/**
 * Builds the exact `noctalia msg ...` argv list run on live apply (when `!noReload`).
 * Every `config-set` value is formatted as a strict TOML literal (quoted strings, arrays,
 * booleans, floats) so leftover keys in `~/.local/state/noctalia/settings.toml` (such as
 * `osd.position = "top_left"`, `notification.position = "top_right"`, `bar.order = ["menu"]`,
 * `widget.clock.anchor = true`, or `widget.taskbar.colorize_icons = true`) cannot shadow
 * `90-chromeos.toml`.
 */
export function buildLiveSyncCommands(
  config: ChromeOSThemeConfig,
): readonly (readonly string[])[] {
  const activeMode = resolveActiveMode(config.color.mode);
  const blurEnabled = resolveEffectiveBlur(config);
  const cornerRadiusScale = resolveNoctaliaCornerRadiusScale(config.geometry.radiusScale);
  const cornerRadiusToml = Number.isInteger(cornerRadiusScale)
    ? `${cornerRadiusScale}.0`
    : String(cornerRadiusScale);
  const highlightBorderEnabled = config.material.highlightBorder.enabled;
  const panelBorderColor = activeMode === "light" ? "#00000014" : "#ffffff14";
  const transparencyMode = blurEnabled ? "glass" : "solid";

  const cmds: (readonly string[])[] = [
    ["msg", "color-scheme-set", "custom", "ChromeOS"],
    ["msg", "theme-mode-set", config.color.mode],
    // OSD (including keyboard_layout OSD, which uses osd.position)
    ["msg", "config-set", "osd.position", JSON.stringify("bottom_center")],
    ["msg", "config-set", "osd.position_vertical", JSON.stringify("bottom_center")],
    ["msg", "config-set", "osd.border", "false"],
    ["msg", "config-set", "osd.border_width", "0.0"],
    // Notifications
    ["msg", "config-set", "notification.position", JSON.stringify("bottom_right")],
    ["msg", "config-set", "notification.border", "false"],
    ["msg", "config-set", "notification.border_width", "0.0"],
    // Shell & panel chrome
    ["msg", "config-set", "shell.corner_radius_scale", cornerRadiusToml],
    ["msg", "config-set", "shell.button_borders", "false"],
    ["msg", "config-set", "shell.card_borders", "false"],
    ["msg", "config-set", "shell.input_borders", "false"],
    ["msg", "config-set", "shell.popup_borders", "false"],
    ["msg", "config-set", "shell.launcher.colorize_icons", "false"],
    ["msg", "config-set", "shell.panel.borders", String(highlightBorderEnabled)],
  ];

  if (highlightBorderEnabled) {
    cmds.push(["msg", "config-set", "shell.panel.border_color", JSON.stringify(panelBorderColor)]);
  }

  cmds.push(
    ["msg", "config-set", "shell.panel.border_width", highlightBorderEnabled ? "1.0" : "0.0"],
    ["msg", "config-set", "shell.panel.transparency_mode", JSON.stringify(transparencyMode)],
    // Shelf bar & widgets
    ["msg", "config-set", "bar.order", JSON.stringify(["chromeos_shelf"])],
    ["msg", "config-set", "bar.chromeos_shelf.border_width", "0.0"],
    ["msg", "config-set", "bar.chromeos_shelf.capsule", "false"],
    ["msg", "config-set", "bar.chromeos_shelf.end", JSON.stringify(["chromeos_status"])],
    ["msg", "config-set", "widget.taskbar.colorize_icons", "false"],
    ["msg", "config-set", "widget.clock.anchor", "false"],
    ["msg", "config-reload"],
  );

  return cmds;
}

export function applyTheme(
  themePath: string,
  options: ApplyThemeOptions = {},
): ApplyThemeResult {
  const config = readThemeFile(themePath);
  const bundle = compileTheme(config);

  const configHome = resolveNoctaliaConfigDir(options.configHome);
  const palettesDir = path.join(configHome, "palettes");
  fs.mkdirSync(palettesDir, { recursive: true });

  const paletteFile = path.join(palettesDir, "ChromeOS.json");
  const tokensFile = path.join(configHome, "chromeos-tokens.json");
  const themeFile = path.join(configHome, "chromeos-theme.json");
  const tomlFile = path.join(configHome, "90-chromeos.toml");

  fs.writeFileSync(paletteFile, JSON.stringify(bundle.palette, null, 2) + "\n", "utf8");
  fs.writeFileSync(tokensFile, JSON.stringify(bundle.tokens, null, 2) + "\n", "utf8");
  fs.writeFileSync(themeFile, JSON.stringify(bundle.resolvedTheme, null, 2) + "\n", "utf8");
  fs.writeFileSync(tomlFile, bundle.noctaliaToml, "utf8");

  const writtenFiles = [paletteFile, tokensFile, themeFile, tomlFile];

  if (options.niriOut) {
    const niriPath = path.resolve(options.niriOut);
    fs.mkdirSync(path.dirname(niriPath), { recursive: true });
    fs.writeFileSync(niriPath, bundle.niriKdl, "utf8");
    writtenFiles.push(niriPath);
  }

  const reloadCommands: string[] = [];
  const reloadWarnings: string[] = [];
  let reloaded = false;

  if (!options.noReload) {
    const childEnv: NodeJS.ProcessEnv = { ...process.env };
    if (options.configHome) {
      childEnv.NOCTALIA_CONFIG_HOME = toNoctaliaEnvHome(configHome);
    }
    if (options.stateHome) {
      childEnv.NOCTALIA_STATE_HOME = toNoctaliaEnvHome(options.stateHome);
    }

    const cmds = buildLiveSyncCommands(config);

    let coreReloadOk = true;
    for (const args of cmds) {
      const display = `noctalia ${args.join(" ")}`;
      reloadCommands.push(display);
      try {
        execFileSync("noctalia", [...args], {
          env: childEnv,
          encoding: "utf8",
          stdio: ["ignore", "pipe", "pipe"],
        });
      } catch (err: unknown) {
        if (args[1] !== "config-set") {
          coreReloadOk = false;
        }
        const msg = err instanceof Error ? err.message : String(err);
        reloadWarnings.push(`${display} failed: ${msg}`);
      }
    }
    reloaded = coreReloadOk;
  }

  return {
    configHome,
    writtenFiles,
    reloaded,
    reloadCommands,
    reloadWarnings,
  };
}

export interface FullValidateResult {
  themePath: string;
  schemaValid: boolean;
  noctalia: NoctaliaValidateResult;
}

export function validateThemeFileEndToEnd(themePath: string): FullValidateResult {
  const config = readThemeFile(themePath);
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "noctalia-chromeos-validate-"));
  try {
    const bundle = compileTheme(config);
    const tomlPath = path.join(tmpDir, "90-chromeos.toml");
    fs.writeFileSync(tomlPath, bundle.noctaliaToml, "utf8");
    const noctalia = runNoctaliaConfigValidate(tomlPath);
    return {
      themePath: path.resolve(themePath),
      schemaValid: true,
      noctalia,
    };
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

export function listPresets(presetsDir: string): PresetSummary[] {
  const resolvedDir = path.resolve(presetsDir);
  if (!fs.existsSync(resolvedDir)) {
    return [];
  }
  const files = fs
    .readdirSync(resolvedDir)
    .filter((f) => f.endsWith(".json"))
    .sort();

  const summaries: PresetSummary[] = [];
  for (const file of files) {
    const fullPath = path.join(resolvedDir, file);
    const config = readThemeFile(fullPath);
    const id = config.preset ?? path.basename(file, ".json");
    summaries.push({
      id,
      file: fullPath,
      name: config.name ?? id,
      description: config.description ?? "",
      mode: config.color.mode,
      scheme: config.color.scheme,
      seedColor: config.color.seedColor,
      blurEnabled: config.material.blurEnabled,
    });
  }
  return summaries;
}
