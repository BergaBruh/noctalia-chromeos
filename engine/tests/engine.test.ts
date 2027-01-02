import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import {
  applyTheme,
  buildLiveSyncCommands,
  compileTheme,
  compileThemeToDir,
  listPresets,
  readThemeFile,
  resolveNoctaliaConfigDir,
  toNoctaliaEnvHome,
  validateThemeFileEndToEnd,
} from "../src/compile.ts";
import {
  contrastRatio,
  generateCorePalettes,
  generateHarmonizedPalettes,
  generateSparklePalettes,
  hexToRgb,
  normalizeSeedColor,
  rgbToHct,
  wcagCheck,
} from "../src/hct.ts";
import { resolveNoctaliaCornerRadiusScale } from "../src/emit-noctalia-toml.ts";
import { computeChromeOSTokens } from "../src/tokens.ts";
import type { ChromeOSThemeConfig } from "../src/types.ts";
import { runNoctaliaConfigValidate, validateThemeConfig } from "../src/validate.ts";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..", "..");
const PRESETS_DIR = path.join(REPO_ROOT, "presets");
const CLI_PATH = path.join(REPO_ROOT, "engine", "src", "cli.ts");

function loadPreset(name: string): ChromeOSThemeConfig {
  return readThemeFile(path.join(PRESETS_DIR, `${name}.json`));
}

test("HCT default #669df6 matches verified docs/design/chromeos-tokens-spec.md values", () => {
  const cfg = loadPreset("authentic-dark");
  const { tokens } = computeChromeOSTokens(cfg);
  const { ref, light, dark, metadata } = tokens.chromeos;

  assert.equal(metadata.effectiveSeedColor, "#669df6");
  assert.ok(Math.abs(metadata.seedHct.hue - 263.17) < 0.05);
  assert.ok(Math.abs(metadata.seedHsvHue - 217.08) < 0.1);

  // Reference tonal scale checks
  assert.equal(ref.primary["40"], "#3b5e98");
  assert.equal(ref.primary["80"], "#aac7ff");
  assert.equal(ref.primary["90"], "#d6e3ff");
  assert.equal(ref.secondary["12"], "#172030");
  assert.equal(ref.secondary["90"], "#dae2f9");
  assert.equal(ref.neutral["8"], "#15181c");
  assert.equal(ref.neutral["10"], "#191c20");
  assert.equal(ref.neutral["25"], "#393b41");
  assert.equal(ref.neutral["99"], "#fdfbff");
  assert.equal(ref.error["40"], "#ba1a1a");
  assert.equal(ref.error["80"], "#ffb4ab");
  assert.equal(ref.error["99"], "#fffbfa");

  // cros.sys.* opaque Light & Dark checks
  assert.equal(light.primary, "#3b5e98");
  assert.equal(dark.primary, "#aac7ff");
  assert.equal(light.onPrimary, "#ffffff");
  assert.equal(dark.onPrimary, "#002f64");
  assert.equal(light.primaryContainer, "#d6e3ff");
  assert.equal(dark.primaryContainer, "#3c475c");

  // ChromeOS Light+Dark invariant shell active container
  assert.equal(light.systemPrimaryContainer, "#aac7ff");
  assert.equal(dark.systemPrimaryContainer, "#aac7ff");
  assert.equal(light.systemOnPrimaryContainer, "#001b3e");
  assert.equal(dark.systemOnPrimaryContainer, "#001b3e");

  // Surface elevation ramp
  assert.equal(light.surface3, "#e8eaf4");
  assert.equal(dark.surface3, "#292f39");
  assert.equal(light.systemBaseElevated, "#e8eaf4e6");
  assert.equal(dark.systemBaseElevated, "#292f39e6");
  assert.equal(light.toastShield80, "#e8eaf4cc");
  assert.equal(dark.toastShield80, "#292f39cc");
  assert.equal(light.systemOnBase, "#fdfbff99");
  assert.equal(dark.systemOnBase, "#5b5e6680");

  // Window header & unfocused header
  assert.equal(light.header, "#dae2f9");
  assert.equal(light.headerUnfocused, "#dee2f0");
  assert.equal(dark.header, "#172030");
  assert.equal(dark.headerUnfocused, "#252b37");

  // HighlightBorder dual strokes
  assert.equal(tokens.chromeos.highlightBorder.light.innerHex, "#ffffff29");
  assert.equal(tokens.chromeos.highlightBorder.dark.innerHex, "#ffffff0f");
  assert.equal(tokens.chromeos.highlightBorder.light.outerHex, "#00000014");
  assert.equal(tokens.chromeos.highlightBorder.dark.outerHex, "#00000014");
});

test("All 5 ChromeOS ColorSchemes match exact palette_factory.cc swatches", () => {
  const base = loadPreset("authentic-dark");

  const expected: Record<
    ChromeOSThemeConfig["color"]["scheme"],
    { p40: string; p80: string; t40: string; s3L: string; s3D: string }
  > = {
    tonal_spot: {
      p40: "#3b5e98",
      p80: "#aac7ff",
      t40: "#705575",
      s3L: "#e8eaf4",
      s3D: "#292f39",
    },
    vibrant: {
      p40: "#005db9",
      p80: "#aac7ff",
      t40: "#5b598a",
      s3L: "#e1eaf7",
      s3D: "#282f3a",
    },
    neutral: {
      p40: "#525f77",
      p80: "#bac7e3",
      t40: "#565f71",
      s3L: "#ebeaee",
      s3D: "#2c2e33",
    },
    static: {
      p40: "#525f77",
      p80: "#bac7e3",
      t40: "#565f71",
      s3L: "#ebeaee",
      s3D: "#2c2e33",
    },
    expressive: {
      p40: "#006b54",
      p80: "#7dd7b9",
      t40: "#575a8b",
      s3L: "#e1ebec",
      s3D: "#233133",
    },
  };

  for (const [scheme, exp] of Object.entries(expected)) {
    const cfg: ChromeOSThemeConfig = {
      ...base,
      color: { ...base.color, scheme: scheme as ChromeOSThemeConfig["color"]["scheme"] },
    };
    const { tokens } = computeChromeOSTokens(cfg);
    assert.equal(tokens.chromeos.light.primary, exp.p40, `${scheme} p40`);
    assert.equal(tokens.chromeos.dark.primary, exp.p80, `${scheme} p80`);
    assert.equal(tokens.chromeos.light.tertiary, exp.t40, `${scheme} t40`);
    assert.equal(tokens.chromeos.light.surface3, exp.s3L, `${scheme} surface3 Light`);
    assert.equal(tokens.chromeos.dark.surface3, exp.s3D, `${scheme} surface3 Dark`);
  }
});

test("Black seed #000000 -> #010101 edge case (crbug.com/1457314)", () => {
  assert.equal(normalizeSeedColor("#000000"), "#010101");
  const fromBlack = generateCorePalettes("#000000", "tonal_spot");
  const fromAlmostBlack = generateCorePalettes("#010101", "tonal_spot");
  assert.equal(fromBlack.primary.toneHex(40), fromAlmostBlack.primary.toneHex(40));
  assert.equal(fromBlack.primary.toneHex(80), fromAlmostBlack.primary.toneHex(80));
  // Verify primary hue is neutral blue (~209°), not pink (~340°..360° or <30°)
  const p40Hct = rgbToHct(hexToRgb(fromBlack.primary.toneHex(40)));
  assert.ok(p40Hct.hue > 180 && p40Hct.hue < 270, `Unexpected hue ${p40Hct.hue} for black seed`);
});

test("Harmonized 4-sector HSV status colors & non-tinted privacy indicator", () => {
  // Sector 0 (<=49°): warm orange-red seed
  const s0 = generateHarmonizedPalettes("#ff4500", true);
  // Sector 1 (<=159°): forest green seed
  const s1 = generateHarmonizedPalettes("#34a853", true);
  // Sector 2 (<=219°): default Google Blue #669df6 (HSV 217°)
  const s2 = generateHarmonizedPalettes("#669df6", true);
  // Sector 3 (<=360°): purple seed
  const s3 = generateHarmonizedPalettes("#a142f4", true);

  assert.notEqual(s0.green.toneHex(50), s2.green.toneHex(50));
  assert.notEqual(s1.red.toneHex(50), s3.red.toneHex(50));
  assert.equal(s2.green.toneHex(50), "#00894c");
  assert.equal(s2.yellow.toneHex(80), "#f7be00");
  assert.equal(s2.red.toneHex(50), "#cd4d22");
  assert.equal(s2.blue.toneHex(50), "#00829d");

  // harmonizeStatus: false always pins to default sector 2
  const pinned = generateHarmonizedPalettes("#ff4500", false);
  assert.equal(pinned.green.toneHex(50), s2.green.toneHex(50));

  // Privacy indicator must never be tinted regardless of seed
  const redTheme: ChromeOSThemeConfig = {
    ...loadPreset("authentic-dark"),
    color: { ...loadPreset("authentic-dark").color, seedColor: "#ee675c" },
  };
  const { tokens } = computeChromeOSTokens(redTheme);
  assert.equal(tokens.chromeos.light.privacyIndicator, "#146c2e");
  assert.equal(tokens.chromeos.dark.privacyIndicator, "#37be5f");
});

test("Sparkle tokens cover both HCT hue ranges", () => {
  // Outside (49, 121): default blue #669df6 (HCT ~263°)
  const spBlue = generateSparklePalettes("#669df6");
  assert.equal(spBlue.analog.hue, 303);
  assert.equal(spBlue.muted.hue, 293);
  assert.equal(spBlue.complement.hue, 150);
  assert.equal(spBlue.analog.toneHex(40), "#6f46b9");
  assert.equal(spBlue.complement.toneHex(80), "#a5d2a6");

  // Inside (49, 121): warm amber #fbbc04 (HCT ~85°)
  const spAmber = generateSparklePalettes("#fbbc04");
  assert.equal(spAmber.analog.hue, 283);
  assert.equal(spAmber.muted.hue, 273);
  assert.equal(spAmber.complement.hue, 170);
});

test("WCAG contrast helper computes accurate ratios and ratings", () => {
  assert.equal(contrastRatio("#ffffff", "#000000"), 21);
  assert.equal(contrastRatio("#669df6", "#669df6"), 1);
  const bw = wcagCheck("#ffffff", "#000000");
  assert.equal(bw.aa, true);
  assert.equal(bw.aaa, true);

  const { tokens } = computeChromeOSTokens(loadPreset("authentic-dark"));
  assert.equal(tokens.chromeos.contrast.dark.onSurfaceVsSurface3.aaa, true);
  assert.equal(tokens.chromeos.contrast.light.onSurfaceVsSurface3.aaa, true);
  assert.equal(tokens.chromeos.contrast.dark.systemOnPrimaryContainerVsContainer.aaa, true);
});

test("Color Spec 2026 (CMF) compiles cleanly across all schemes with WCAG AA terminal contrast", () => {
  const base = loadPreset("authentic-dark");
  const schemes: readonly ChromeOSThemeConfig["color"]["scheme"][] = [
    "tonal_spot",
    "vibrant",
    "neutral",
    "expressive",
    "static",
  ];
  for (const scheme of schemes) {
    const cfg2026: ChromeOSThemeConfig = {
      ...base,
      color: { ...base.color, scheme, specVersion: "2026" },
    };
    const cfg2025: ChromeOSThemeConfig = {
      ...base,
      color: { ...base.color, scheme, specVersion: "2025" },
    };
    const v = validateThemeConfig(cfg2026);
    assert.equal(v.valid, true, `2026/${scheme} validation errors: ${v.errors.join("; ")}`);

    const res2026 = compileTheme(cfg2026);
    const res2025 = compileTheme(cfg2025);
    assert.notEqual(
      res2026.palette.dark.surface,
      res2025.palette.dark.surface,
      `2026/${scheme} dark surface should use tone 4 (deeper than 2025 tone 6)`,
    );
    assert.notEqual(
      res2026.palette.light.surface,
      res2025.palette.light.surface,
      `2026/${scheme} light surface should use tone 98 (crisper than 2025 tone 96)`,
    );

    for (const mode of ["light", "dark"] as const) {
      const term = res2026.palette[mode].terminal;
      assert.ok(
        contrastRatio(term.foreground, term.background) >= 4.5,
        `2026/${scheme} ${mode} terminal fg/bg contrast`,
      );
      for (const group of ["normal", "bright"] as const) {
        for (const [name, hex] of Object.entries(term[group])) {
          assert.ok(
            contrastRatio(hex, term.background) >= 4.5,
            `2026/${scheme} ${mode} terminal.${group}.${name} contrast`,
          );
        }
      }
    }
  }
});

test("Palette Format 2 strictly uses 6-digit #RRGGBB across all 15 roles & terminal", () => {
  const { palette } = compileTheme(loadPreset("authentic-dark"));
  assert.equal(palette.version, 2);
  assert.equal(palette.base, "ChromeOS");
  const hex6 = /^#[0-9a-f]{6}$/;

  const checkObj = (obj: Record<string, unknown>, prefix: string) => {
    for (const [k, v] of Object.entries(obj)) {
      if (typeof v === "string") {
        assert.match(v, hex6, `${prefix}.${k} must be 6-digit hex, got ${v}`);
      } else if (v && typeof v === "object") {
        checkObj(v as Record<string, unknown>, `${prefix}.${k}`);
      }
    }
  };

  checkObj(palette.dark as unknown as Record<string, unknown>, "dark");
  checkObj(palette.light as unknown as Record<string, unknown>, "light");
});

test("Terminal ANSI colors meet WCAG AA (>= 4.5:1) contrast in both light and dark modes across all presets", () => {
  for (const preset of listPresets(PRESETS_DIR)) {
    const { palette } = compileTheme(loadPreset(preset.id));
    for (const mode of ["light", "dark"] as const) {
      const term = palette[mode].terminal;
      assert.ok(
        contrastRatio(term.foreground, term.background) >= 4.5,
        `${preset.id} ${mode} terminal foreground/background contrast too low`,
      );
      for (const group of ["normal", "bright"] as const) {
        for (const [name, hex] of Object.entries(term[group])) {
          const ratio = contrastRatio(hex, term.background);
          assert.ok(
            ratio >= 4.5,
            `${preset.id} ${mode} terminal.${group}.${name} (${hex}) on ${term.background} has contrast ${ratio.toFixed(2)}:1 (< 4.5:1)`,
          );
        }
      }
    }
  }
});

test("Schema validator rejects invalid configs cleanly", () => {
  const valid = loadPreset("authentic-dark");
  assert.equal(validateThemeConfig(valid).valid, true);

  const badSeed = { ...valid, color: { ...valid.color, seedColor: "#12345" } };
  assert.equal(validateThemeConfig(badSeed).valid, false);

  const badRange = { ...valid, material: { ...valid.material, blurSigma: 120 } };
  assert.equal(validateThemeConfig(badRange).valid, false);

  const unknownKey = { ...valid, extraField: true };
  assert.equal(validateThemeConfig(unknownKey).valid, false);
});

test("All 6 presets exist, validate against schema, and pass `noctalia config validate` with zero warnings", () => {
  const presets = listPresets(PRESETS_DIR);
  const expectedIds = [
    "authentic-dark",
    "authentic-light",
    "expressive-dark",
    "neutral-dark",
    "static-blue",
    "vibrant-dark",
  ];
  assert.deepEqual(
    presets.map((p) => p.id),
    expectedIds,
  );

  for (const preset of presets) {
    const res = validateThemeFileEndToEnd(preset.file);
    assert.equal(res.schemaValid, true, `${preset.id} schema`);
    assert.equal(
      res.noctalia.ok,
      true,
      `${preset.id} noctalia config validate failed: ${res.noctalia.stderr}`,
    );
    assert.deepEqual(
      res.noctalia.warnings,
      [],
      `${preset.id} emitted warnings: ${res.noctalia.warnings.join("; ")}`,
    );
  }
});

test("Effective blur / opaque fallback is consistent across tokens, TOML, and Niri KDL", () => {
  const base = loadPreset("authentic-dark");
  const opaqueCases: readonly { label: string; material: ChromeOSThemeConfig["material"] }[] = [
    { label: "blurEnabled=false", material: { ...base.material, blurEnabled: false } },
    {
      label: "surfaceOpacity=1.0",
      material: { ...base.material, blurEnabled: true, surfaceOpacity: 1.0, blurSigma: 30 },
    },
    {
      label: "blurSigma=0",
      material: { ...base.material, blurEnabled: true, surfaceOpacity: 0.9, blurSigma: 0 },
    },
  ];

  for (const tc of opaqueCases) {
    const cfg: ChromeOSThemeConfig = { ...base, material: tc.material };
    const { tokens, noctaliaToml, niriKdl } = compileTheme(cfg);

    assert.equal(tokens.chromeos.metadata.blurEnabled, false, `${tc.label} metadata.blurEnabled`);
    assert.equal(tokens.chromeos.metadata.blurSigma, 0, `${tc.label} metadata.blurSigma`);
    assert.equal(tokens.chromeos.dark.systemBaseElevated, "#292f39", `${tc.label} dark baseElevated`);
    assert.equal(tokens.chromeos.dark.systemOnBase, "#44474e", `${tc.label} dark systemOnBase`);
    assert.equal(tokens.chromeos.dark.toastShield80, "#292f39", `${tc.label} dark toastShield80`);
    assert.equal(tokens.chromeos.light.systemBaseElevated, "#e8eaf4", `${tc.label} light baseElevated`);
    assert.equal(tokens.chromeos.light.systemOnBase, "#eff0fa", `${tc.label} light systemOnBase`);

    assert.match(noctaliaToml, /compositor_blur = false/, `${tc.label} TOML compositor_blur`);
    assert.match(noctaliaToml, /transparency_mode = "solid"/, `${tc.label} TOML transparency_mode`);
    assert.match(noctaliaToml, /\[notification\][\s\S]*?background_opacity = 1\.0/, `${tc.label} TOML notification opacity`);
    assert.match(niriKdl, /blur false/, `${tc.label} KDL blur false`);
    assert.doesNotMatch(niriKdl, /blur true/, `${tc.label} KDL no blur true`);
  }
});

test("NOCTALIA_CONFIG_HOME / NOCTALIA_STATE_HOME path nesting matches Noctalia v5.6.0", () => {
  // Env var points to parent dir -> resolveNoctaliaConfigDir appends /noctalia
  assert.equal(
    resolveNoctaliaConfigDir(undefined, "/tmp/sandbox/config"),
    "/tmp/sandbox/config/noctalia",
  );
  // Env var already ending in /noctalia is not double-nested
  assert.equal(
    resolveNoctaliaConfigDir(undefined, "/tmp/sandbox/config/noctalia"),
    "/tmp/sandbox/config/noctalia",
  );
  // Explicit --config-home writes directly to the requested directory
  assert.equal(
    resolveNoctaliaConfigDir("/tmp/sandbox/config/noctalia", "/tmp/other"),
    "/tmp/sandbox/config/noctalia",
  );
  // toNoctaliaEnvHome strips trailing /noctalia for child NOCTALIA_*_HOME env vars
  assert.equal(toNoctaliaEnvHome("/tmp/sandbox/config/noctalia"), "/tmp/sandbox/config");
  assert.equal(toNoctaliaEnvHome("/tmp/sandbox/custom"), "/tmp/sandbox/custom");
});

test("Noctalia v5.6.0 visual polish: 2x corner_radius_scale, borderless Shelf/chrome, 35px taskbar icons, Quick Settings actions", () => {
  assert.equal(resolveNoctaliaCornerRadiusScale(1.0), 2.0);
  assert.equal(resolveNoctaliaCornerRadiusScale(1.5), 2.0);
  assert.equal(resolveNoctaliaCornerRadiusScale(0.5), 1.0);
  assert.equal(resolveNoctaliaCornerRadiusScale(0.0), 0.0);

  const darkBundle = compileTheme(loadPreset("authentic-dark"));
  const lightBundle = compileTheme(loadPreset("authentic-light"));
  const noBorderCfg: ChromeOSThemeConfig = {
    ...loadPreset("authentic-dark"),
    material: {
      ...loadPreset("authentic-dark").material,
      highlightBorder: { enabled: false, innerOpacityScale: 0 },
    },
  };
  const noBorderBundle = compileTheme(noBorderCfg);

  // Dark authentic TOML checks
  const t = darkBundle.noctaliaToml;
  assert.match(t, /corner_radius_scale = 2\.0/);
  assert.match(t, /button_borders = false/);
  assert.match(t, /card_borders = false/);
  assert.match(t, /input_borders = false/);
  assert.match(t, /popup_borders = false/);
  assert.match(t, /\[shell\.launcher\][\s\S]*?colorize_icons = false/);
  assert.match(t, /\[shell\.panel\][\s\S]*?borders = true[\s\S]*?border_color = "#ffffff14"/);
  assert.doesNotMatch(t, /outline_variant/);
  assert.match(t, /\[bar\.chromeos_shelf\][\s\S]*?concave_edge_corners = false[\s\S]*?border_width = 0\.0[\s\S]*?capsule = false[\s\S]*?capsule_thickness = 0\.79[\s\S]*?capsule_border_width = 0\.0[\s\S]*?end = \["chromeos_status"\]/);
  assert.doesNotMatch(t, /\[\[bar\.chromeos_shelf\.capsule_group\]\]/);
  assert.match(t, /\[widget\.launcher\][\s\S]*?glyph = "circle-dot"[\s\S]*?scale = 1\.35[\s\S]*?capsule = true/);
  assert.match(t, /\[widget\.taskbar\][\s\S]*?icon_scale = 2\.0[\s\S]*?scale = 1\.1[\s\S]*?colorize_icons = false[\s\S]*?active_indicator_color = "on_surface"/);
  assert.match(t, /\[widget\.chromeos_status\][\s\S]*?type = "bergabruh\/chromeos-shell:shelf-status"[\s\S]*?capsule = false/);
  assert.match(t, /\[widget\.clock\][\s\S]*?anchor = false/);
  assert.match(t, /\[widget\.clock\.actions\][\s\S]*?left = "panel-toggle bergabruh\/chromeos-shell:quick-settings"[\s\S]*?right = "panel-toggle bergabruh\/chromeos-shell:customizer"/);
  assert.match(t, /\[widget\.date\.actions\][\s\S]*?left = "panel-toggle control-center calendar"[\s\S]*?right = "panel-toggle bergabruh\/chromeos-shell:customizer"/);
  assert.match(t, /\[widget\.volume\.actions\][\s\S]*?left = "panel-toggle bergabruh\/chromeos-shell:quick-settings"/);
  assert.match(t, /\[widget\.network\.actions\][\s\S]*?left = "panel-toggle bergabruh\/chromeos-shell:quick-settings"/);
  assert.match(t, /\[widget\.battery\.actions\][\s\S]*?left = "panel-toggle bergabruh\/chromeos-shell:quick-settings"/);
  assert.match(t, /\[notification\][\s\S]*?border = false[\s\S]*?border_width = 0\.0/);
  assert.match(t, /\[osd\][\s\S]*?border = false[\s\S]*?border_width = 0\.0[\s\S]*?position = "bottom_center"[\s\S]*?position_vertical = "bottom_center"/);

  // Light panel border uses dark translucent 8-digit hex
  assert.match(lightBundle.noctaliaToml, /\[shell\.panel\][\s\S]*?border_color = "#00000014"/);

  // Disabled highlightBorder turns off panel borders and validates cleanly
  assert.match(noBorderBundle.noctaliaToml, /\[shell\.panel\][\s\S]*?borders = false/);
  assert.doesNotMatch(noBorderBundle.noctaliaToml, /\[shell\.panel\][\s\S]*?border_color/);
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "noctalia-chromeos-noborder-"));
  try {
    const tomlPath = path.join(tmpDir, "90-chromeos.toml");
    fs.writeFileSync(tomlPath, noBorderBundle.noctaliaToml, "utf8");
    const val = runNoctaliaConfigValidate(tomlPath);
    assert.equal(val.ok, true, val.stderr);
    assert.deepEqual(val.warnings, []);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("Live config-set sync commands cover OSD, Notification, Panel, Bar, and validate against Noctalia v5.6.0", () => {
  const darkCfg = loadPreset("authentic-dark");
  const lightCfg = loadPreset("authentic-light");
  const opaqueNoBorderCfg: ChromeOSThemeConfig = {
    ...loadPreset("static-blue"),
    material: {
      ...loadPreset("static-blue").material,
      highlightBorder: { enabled: false, innerOpacityScale: 0 },
    },
  };

  const toMap = (cmds: readonly (readonly string[])[]): Map<string, string> => {
    const map = new Map<string, string>();
    for (const args of cmds) {
      if (args[1] === "config-set") {
        map.set(args[2], args[3]);
      }
    }
    return map;
  };

  const darkMap = toMap(buildLiveSyncCommands(darkCfg));
  assert.equal(darkMap.get("osd.position"), '"bottom_center"');
  assert.equal(darkMap.get("osd.position_vertical"), '"bottom_center"');
  assert.equal(darkMap.get("osd.border"), "false");
  assert.equal(darkMap.get("osd.border_width"), "0.0");
  assert.equal(darkMap.get("notification.position"), '"bottom_right"');
  assert.equal(darkMap.get("notification.border"), "false");
  assert.equal(darkMap.get("notification.border_width"), "0.0");
  assert.equal(darkMap.get("shell.panel.borders"), "true");
  assert.equal(darkMap.get("shell.panel.border_color"), '"#ffffff14"');
  assert.equal(darkMap.get("shell.panel.border_width"), "1.0");
  assert.equal(darkMap.get("shell.panel.transparency_mode"), '"glass"');
  assert.equal(darkMap.has("bar.order"), false);
  assert.equal(darkMap.has("bar.chromeos_shelf.end"), false);
  assert.equal(darkMap.get("bar.chromeos_shelf.capsule"), "false");
  assert.equal(darkMap.get("widget.clock.anchor"), "false");
  assert.equal(darkMap.get("widget.taskbar.colorize_icons"), "false");

  const lightMap = toMap(buildLiveSyncCommands(lightCfg));
  assert.equal(lightMap.get("shell.panel.border_color"), '"#00000014"');

  const opaqueMap = toMap(buildLiveSyncCommands(opaqueNoBorderCfg));
  assert.equal(opaqueMap.get("shell.panel.borders"), "false");
  assert.equal(opaqueMap.has("shell.panel.border_color"), false);
  assert.equal(opaqueMap.get("shell.panel.border_width"), "0.0");
  assert.equal(opaqueMap.get("shell.panel.transparency_mode"), '"solid"');

  // Materialize every config-set path/value as real TOML and verify with `noctalia config validate`
  const tables = new Map<string, string[]>();
  for (const [dottedPath, tomlVal] of darkMap.entries()) {
    const parts = dottedPath.split(".");
    const key = parts.pop()!;
    const table = parts.join(".");
    const entries = tables.get(table) ?? [];
    entries.push(`${key} = ${tomlVal}`);
    tables.set(table, entries);
  }
  const syntheticToml = [
    "[widget.chromeos_status]",
    'type = "bergabruh/chromeos-shell:shelf-status"',
    "capsule = false",
    "",
    ...Array.from(tables.entries()).flatMap(([tbl, rows]) => [`[${tbl}]`, ...rows, ""]),
  ].join("\n");

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "noctalia-chromeos-cfgset-"));
  try {
    const tomlPath = path.join(tmpDir, "90-chromeos.toml");
    fs.writeFileSync(tomlPath, syntheticToml, "utf8");
    const res = runNoctaliaConfigValidate(tomlPath);
    assert.equal(res.ok, true, `config-set keys failed validation: ${res.stderr}\n${syntheticToml}`);
    assert.deepEqual(res.warnings, [], `config-set keys warned: ${res.warnings.join("; ")}`);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("CLI compile, apply (--no-reload), validate, presets, and noctalia theme --theme-json work cleanly in isolated /tmp", () => {
  const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "noctalia-chromeos-test-"));
  try {
    const outDir = path.join(tmpRoot, "compiled");
    const presetPath = path.join(PRESETS_DIR, "authentic-dark.json");

    // 1. CLI compile
    const compileOut = execFileSync(
      process.execPath,
      [CLI_PATH, "compile", presetPath, "--out-dir", outDir],
      { encoding: "utf8" },
    );
    const compileJson = JSON.parse(compileOut);
    assert.equal(compileJson.status, "ok");
    assert.ok(fs.existsSync(path.join(outDir, "palette.json")));
    assert.ok(fs.existsSync(path.join(outDir, "tokens.json")));
    assert.ok(fs.existsSync(path.join(outDir, "90-chromeos.toml")));
    assert.ok(fs.existsSync(path.join(outDir, "chromeos-blur.kdl")));

    // Verify Niri KDL contents: rely on Noctalia's ext-background-effect blur regions
    // (only `xray false`, never forcing `blur true` over the full-height layer surface)
    const kdl = fs.readFileSync(path.join(outDir, "chromeos-blur.kdl"), "utf8");
    assert.match(kdl, /blur \{/);
    assert.match(kdl, /xray false/);
    assert.doesNotMatch(kdl, /^\s*blur true\b/m);
    assert.match(kdl, /geometry-corner-radius 12/);

    // Verify opaque preset disables blur in KDL & TOML
    const staticOut = path.join(tmpRoot, "compiled-static");
    compileThemeToDir(path.join(PRESETS_DIR, "static-blue.json"), staticOut);
    const staticToml = fs.readFileSync(path.join(staticOut, "90-chromeos.toml"), "utf8");
    assert.match(staticToml, /compositor_blur = false/);
    assert.match(staticToml, /transparency_mode = "solid"/);

    // 2. CLI apply --no-reload into isolated sandbox dirs
    const cfgHome = path.join(tmpRoot, "config-home");
    const stateHome = path.join(tmpRoot, "state-home");
    const niriOut = path.join(tmpRoot, "niri", "chromeos-blur.kdl");
    const applyRes = applyTheme(presetPath, {
      configHome: cfgHome,
      stateHome,
      niriOut,
      noReload: true,
    });
    assert.equal(applyRes.reloaded, false);
    assert.ok(fs.existsSync(path.join(cfgHome, "palettes", "ChromeOS.json")));
    assert.ok(fs.existsSync(path.join(cfgHome, "chromeos-tokens.json")));
    assert.ok(fs.existsSync(path.join(cfgHome, "chromeos-theme.json")));
    assert.ok(fs.existsSync(path.join(cfgHome, "90-chromeos.toml")));
    assert.ok(fs.existsSync(niriOut));

    // 3. Verify tokens.json works directly with `noctalia theme --theme-json` in isolated env
    const tmplIn = path.join(tmpRoot, "sample.tmpl");
    const tmplOut = path.join(tmpRoot, "sample.out");
    fs.writeFileSync(
      tmplIn,
      "p={{ colors.primary.dark.hex }} s={{ colors.surface_container.dark.hex }}",
      "utf8",
    );
    execFileSync(
      "noctalia",
      ["theme", "--theme-json", path.join(outDir, "tokens.json"), "-r", `${tmplIn}:${tmplOut}`],
      {
        env: {
          ...process.env,
          NOCTALIA_CONFIG_HOME: cfgHome,
          NOCTALIA_STATE_HOME: stateHome,
        },
        stdio: ["ignore", "pipe", "pipe"],
      },
    );
    assert.equal(fs.readFileSync(tmplOut, "utf8"), "p=#aac7ff s=#292f39");

    // 4. CLI validate & presets
    const valOut = execFileSync(process.execPath, [CLI_PATH, "validate", presetPath], {
      encoding: "utf8",
    });
    assert.equal(JSON.parse(valOut).noctalia.ok, true);

    const presetsOut = execFileSync(process.execPath, [CLI_PATH, "presets"], {
      encoding: "utf8",
    });
    assert.equal(JSON.parse(presetsOut).length, 6);
  } finally {
    fs.rmSync(tmpRoot, { recursive: true, force: true });
  }
});
