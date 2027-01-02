use crate::hct::{
    alpha_blend, generate_core_palettes, generate_harmonized_palettes, generate_sparkle_palettes,
    hex_to_rgb, normalize_seed_color, rgb_to_hct, rgb_to_hex, rgb_to_hex_alpha, rgb_to_hsv_hue,
    rgb_to_rgba_string, rgb_to_u32, rgba_to_u32, wcag_check, ColorScheme, ColorSpecVersion,
    HctColor, Rgb, WcagContrastCheck,
};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::path::Path;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ColorMode {
    Dark,
    Light,
    Auto,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ResolvedColorMode {
    Dark,
    Light,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ColorSource {
    Wallpaper,
    Static,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum BubbleShadow {
    #[serde(rename = "none")]
    None,
    #[serde(rename = "elevation_4")]
    Elevation4,
    #[serde(rename = "elevation_12")]
    Elevation12,
    #[serde(rename = "elevation_24")]
    Elevation24,
}

impl BubbleShadow {
    pub const ALL: [BubbleShadow; 4] = [
        BubbleShadow::None,
        BubbleShadow::Elevation4,
        BubbleShadow::Elevation12,
        BubbleShadow::Elevation24,
    ];

    pub fn display_name(self) -> &'static str {
        match self {
            BubbleShadow::None => "None",
            BubbleShadow::Elevation4 => "Elevation 4",
            BubbleShadow::Elevation12 => "Elevation 12",
            BubbleShadow::Elevation24 => "Elevation 24",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ShelfPosition {
    Bottom,
    Left,
    Right,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ShelfDensity {
    Dense,
    SemiDense,
    Comfortable,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ShelfStyle {
    Docked,
    Floating,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ColorConfig {
    pub mode: ColorMode,
    pub source: ColorSource,
    pub seed_color: String,
    pub scheme: ColorScheme,
    #[serde(default)]
    pub spec_version: ColorSpecVersion,
    pub harmonize_status: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct HighlightBorderConfig {
    pub enabled: bool,
    pub inner_opacity_scale: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MaterialConfig {
    pub blur_enabled: bool,
    pub blur_sigma: f64,
    pub blur_quality: f64,
    pub surface_opacity: f64,
    pub toast_opacity: f64,
    pub highlight_border: HighlightBorderConfig,
    pub bubble_shadow: BubbleShadow,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GeometryConfig {
    pub radius_scale: f64,
    pub bubble_radius: u32,
    pub launcher_radius: u32,
    pub card_radius: u32,
    pub stacked_inner_radius: u32,
    pub window_corner_radius: u32,
    pub work_area_padding: u32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShelfConfig {
    pub position: ShelfPosition,
    pub density: ShelfDensity,
    pub style: ShelfStyle,
    pub opaque_on_maximized: bool,
    pub show_date_pill: bool,
    pub auto_hide: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct QuickSettingsConfig {
    pub width: u32,
    pub detailed_view_height: u32,
    pub show_media_player: bool,
    pub show_battery_pill: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TypographyConfig {
    pub display_family: String,
    pub ui_family: String,
    pub fallback_stack: Vec<String>,
    pub scale: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MotionConfig {
    pub enabled: bool,
    pub duration_scale: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ResolvedPaletteV2Snapshot {
    pub dark: BTreeMap<String, String>,
    pub light: BTreeMap<String, String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ResolvedTokensSnapshot {
    pub active_mode: ResolvedColorMode,
    pub colors: BTreeMap<String, String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub noctalia_palette_v2: Option<ResolvedPaletteV2Snapshot>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ChromeOsTheme {
    pub schema_version: u32,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub preset: Option<String>,
    pub color: ColorConfig,
    pub material: MaterialConfig,
    pub geometry: GeometryConfig,
    pub shelf: ShelfConfig,
    pub quick_settings: QuickSettingsConfig,
    pub typography: TypographyConfig,
    pub motion: MotionConfig,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub resolved_tokens: Option<ResolvedTokensSnapshot>,
}

impl Default for ChromeOsTheme {
    fn default() -> Self {
        Self {
            schema_version: 1,
            name: Some("ChromeOS Authentic Dark".to_string()),
            description: Some(
                "Default ChromeOS GM3/Jelly dark theme derived from Google Blue 400 (#669df6)."
                    .to_string(),
            ),
            preset: Some("authentic-dark".to_string()),
            color: ColorConfig {
                mode: ColorMode::Dark,
                source: ColorSource::Static,
                seed_color: "#669df6".to_string(),
                scheme: ColorScheme::TonalSpot,
                spec_version: ColorSpecVersion::Spec2021,
                harmonize_status: true,
            },
            material: MaterialConfig {
                blur_enabled: true,
                blur_sigma: 30.0,
                blur_quality: 0.33,
                surface_opacity: 0.9,
                toast_opacity: 0.8,
                highlight_border: HighlightBorderConfig {
                    enabled: true,
                    inner_opacity_scale: 1.0,
                },
                bubble_shadow: BubbleShadow::None,
            },
            geometry: GeometryConfig {
                radius_scale: 1.0,
                bubble_radius: 24,
                launcher_radius: 16,
                card_radius: 16,
                stacked_inner_radius: 4,
                window_corner_radius: 12,
                work_area_padding: 8,
            },
            shelf: ShelfConfig {
                position: ShelfPosition::Bottom,
                density: ShelfDensity::Dense,
                style: ShelfStyle::Docked,
                opaque_on_maximized: true,
                show_date_pill: true,
                auto_hide: false,
            },
            quick_settings: QuickSettingsConfig {
                width: 400,
                detailed_view_height: 464,
                show_media_player: true,
                show_battery_pill: true,
            },
            typography: TypographyConfig {
                display_family: "Google Sans".to_string(),
                ui_family: "Google Sans Text".to_string(),
                fallback_stack: vec![
                    "Product Sans".to_string(),
                    "Inter".to_string(),
                    "Roboto".to_string(),
                    "Noto Sans".to_string(),
                    "sans-serif".to_string(),
                ],
                scale: 1.0,
            },
            motion: MotionConfig {
                enabled: true,
                duration_scale: 1.0,
            },
            resolved_tokens: None,
        }
    }
}

#[derive(Debug, Clone)]
pub struct PresetEntry {
    pub id: &'static str,
    pub label: &'static str,
    pub theme: ChromeOsTheme,
}

const PRESET_SOURCES: [(&str, &str, &str); 6] = [
    (
        "authentic-dark",
        "Authentic Dark",
        include_str!("../../presets/authentic-dark.json"),
    ),
    (
        "authentic-light",
        "Authentic Light",
        include_str!("../../presets/authentic-light.json"),
    ),
    (
        "vibrant-dark",
        "Vibrant Dark",
        include_str!("../../presets/vibrant-dark.json"),
    ),
    (
        "expressive-dark",
        "Expressive Dark",
        include_str!("../../presets/expressive-dark.json"),
    ),
    (
        "neutral-dark",
        "Neutral Dark",
        include_str!("../../presets/neutral-dark.json"),
    ),
    (
        "static-blue",
        "Static Blue",
        include_str!("../../presets/static-blue.json"),
    ),
];

pub fn builtin_presets() -> Result<Vec<PresetEntry>, String> {
    PRESET_SOURCES
        .iter()
        .map(|&(id, label, raw)| {
            let theme: ChromeOsTheme = serde_json::from_str(raw)
                .map_err(|e| format!("Failed to parse preset {id}: {e}"))?;
            Ok(PresetEntry { id, label, theme })
        })
        .collect()
}

pub fn load_preset(id: &str) -> Result<Option<ChromeOsTheme>, String> {
    let normalized = id.replace('_', "-");
    for &(pid, _, raw) in &PRESET_SOURCES {
        if pid == normalized {
            let theme: ChromeOsTheme = serde_json::from_str(raw)
                .map_err(|e| format!("Failed to parse preset {pid}: {e}"))?;
            return Ok(Some(theme));
        }
    }
    Ok(None)
}

pub fn load_theme_from_file(path: &Path) -> Result<ChromeOsTheme, String> {
    let raw = std::fs::read_to_string(path)
        .map_err(|e| format!("Failed to read {}: {e}", path.display()))?;
    serde_json::from_str(&raw).map_err(|e| format!("Failed to parse {}: {e}", path.display()))
}

#[derive(Debug, Clone, PartialEq)]
pub struct TokenColor {
    pub rgb: Rgb,
    pub alpha: f64,
    pub hex: String,
    pub rgba_css: String,
}

impl TokenColor {
    pub fn opaque(rgb: Rgb) -> Self {
        Self {
            rgb,
            alpha: 1.0,
            hex: rgb_to_hex(rgb),
            rgba_css: rgb_to_rgba_string(rgb, 1.0),
        }
    }

    pub fn translucent(rgb: Rgb, alpha: f64) -> Self {
        let a = alpha.clamp(0.0, 1.0);
        Self {
            rgb,
            alpha: a,
            hex: rgb_to_hex_alpha(rgb, a),
            rgba_css: rgb_to_rgba_string(rgb, a),
        }
    }

    pub fn from_hex_opaque(hex: &str) -> Result<Self, String> {
        Ok(Self::opaque(hex_to_rgb(hex)?))
    }

    pub fn to_u32_rgb(&self) -> u32 {
        rgb_to_u32(self.rgb)
    }

    pub fn to_u32_rgba(&self) -> u32 {
        rgba_to_u32(self.rgb, self.alpha)
    }
}

#[derive(Debug, Clone)]
pub struct HighlightBorderStrokes {
    pub enabled: bool,
    pub outer: TokenColor,
    pub outer_on_shadow: TokenColor,
    pub inner: TokenColor,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct NoctaliaTerminalColors {
    pub black: String,
    pub red: String,
    pub green: String,
    pub yellow: String,
    pub blue: String,
    pub magenta: String,
    pub cyan: String,
    pub white: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct NoctaliaTerminalPalette {
    pub background: String,
    pub foreground: String,
    pub cursor: String,
    pub cursor_text: String,
    pub selection_bg: String,
    pub selection_fg: String,
    pub normal: NoctaliaTerminalColors,
    pub bright: NoctaliaTerminalColors,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct NoctaliaPaletteV2Mode {
    pub primary: String,
    pub on_primary: String,
    pub secondary: String,
    pub on_secondary: String,
    pub tertiary: String,
    pub on_tertiary: String,
    pub error: String,
    pub on_error: String,
    pub surface: String,
    pub on_surface: String,
    pub surface_container: String,
    pub on_surface_variant: String,
    pub outline_variant: String,
    pub hover: String,
    pub on_hover: String,
    pub terminal: NoctaliaTerminalPalette,
}

impl NoctaliaPaletteV2Mode {
    pub fn role_map(&self) -> BTreeMap<String, String> {
        let mut map = BTreeMap::new();
        map.insert("primary".to_string(), self.primary.clone());
        map.insert("on_primary".to_string(), self.on_primary.clone());
        map.insert("secondary".to_string(), self.secondary.clone());
        map.insert("on_secondary".to_string(), self.on_secondary.clone());
        map.insert("tertiary".to_string(), self.tertiary.clone());
        map.insert("on_tertiary".to_string(), self.on_tertiary.clone());
        map.insert("error".to_string(), self.error.clone());
        map.insert("on_error".to_string(), self.on_error.clone());
        map.insert("surface".to_string(), self.surface.clone());
        map.insert("on_surface".to_string(), self.on_surface.clone());
        map.insert("surface_container".to_string(), self.surface_container.clone());
        map.insert(
            "on_surface_variant".to_string(),
            self.on_surface_variant.clone(),
        );
        map.insert("outline_variant".to_string(), self.outline_variant.clone());
        map.insert("hover".to_string(), self.hover.clone());
        map.insert("on_hover".to_string(), self.on_hover.clone());
        map
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct NoctaliaPaletteV2 {
    pub version: u32,
    pub base: String,
    pub dark: NoctaliaPaletteV2Mode,
    pub light: NoctaliaPaletteV2Mode,
}

#[derive(Debug, Clone)]
pub struct ResolvedPalette {
    pub primary: TokenColor,
    pub on_primary: TokenColor,
    pub primary_container: TokenColor,
    pub on_primary_container: TokenColor,
    pub system_primary_container: TokenColor,
    pub system_on_primary_container: TokenColor,
    pub secondary: TokenColor,
    pub on_secondary: TokenColor,
    pub secondary_container: TokenColor,
    pub on_secondary_container: TokenColor,
    pub tertiary: TokenColor,
    pub on_tertiary: TokenColor,
    pub tertiary_container: TokenColor,
    pub on_tertiary_container: TokenColor,

    pub surface: TokenColor,
    pub surface1: TokenColor,
    pub surface2: TokenColor,
    pub surface3: TokenColor,
    pub surface4: TokenColor,
    pub surface5: TokenColor,

    pub system_base: TokenColor,
    pub system_base_elevated: TokenColor,
    pub system_base_elevated_opaque: TokenColor,
    pub toast_shield_80: TokenColor,
    pub system_on_base: TokenColor,
    pub system_on_base_opaque: TokenColor,
    pub system_on_base1: TokenColor,

    pub app_base: TokenColor,
    pub app_base_shaded: TokenColor,
    pub base_elevated: TokenColor,
    pub header: TokenColor,
    pub header_unfocused: TokenColor,

    pub on_surface: TokenColor,
    pub on_surface_variant: TokenColor,
    pub outline: TokenColor,
    pub separator: TokenColor,
    pub disabled: TokenColor,
    pub disabled_opaque: TokenColor,
    pub disabled_container: TokenColor,
    pub scrim: TokenColor,
    pub scrim2: TokenColor,

    pub system_highlight: TokenColor,
    pub system_border: TokenColor,
    pub system_border1: TokenColor,
    pub shadow: TokenColor,
    pub shadow_key: TokenColor,
    pub shadow_ambient: TokenColor,

    pub hover_on_prominent: TokenColor,
    pub hover_on_subtle: TokenColor,
    pub ripple_primary: TokenColor,
    pub ripple_neutral_on_prominent: TokenColor,
    pub ripple_neutral_on_subtle: TokenColor,
    pub focus_ring: TokenColor,
    pub focus_ring_on_primary_container: TokenColor,
    pub highlight_shape: TokenColor,
    pub highlight_text: TokenColor,

    pub success: TokenColor,
    pub success_container: TokenColor,
    pub on_success_container: TokenColor,
    pub warning: TokenColor,
    pub warning_container: TokenColor,
    pub on_warning_container: TokenColor,
    pub system_warning_container: TokenColor,
    pub system_on_warning_container: TokenColor,
    pub error: TokenColor,
    pub error_container: TokenColor,
    pub on_error_container: TokenColor,
    pub system_error_container: TokenColor,
    pub system_on_error_container: TokenColor,
    pub progress: TokenColor,
    pub progress_container: TokenColor,
    pub on_progress_container: TokenColor,
    pub privacy_indicator: TokenColor,

    pub sparkle_analog: TokenColor,
    pub sparkle_muted: TokenColor,
    pub sparkle_complement: TokenColor,

    pub highlight_border: HighlightBorderStrokes,
    pub contrast: BTreeMap<String, WcagContrastCheck>,
    pub hex_map: BTreeMap<String, String>,
}

#[derive(Debug, Clone)]
pub struct ResolvedTokens {
    pub active_mode: ResolvedColorMode,
    pub effective_seed: String,
    pub seed_hct: HctColor,
    pub seed_hsv_hue: f64,
    pub effective_blur: bool,
    pub effective_blur_sigma: f64,
    pub effective_surface_opacity: f64,
    pub effective_toast_opacity: f64,
    pub shelf_height: u32,
    pub light: ResolvedPalette,
    pub dark: ResolvedPalette,
    pub noctalia_palette_v2: NoctaliaPaletteV2,
}

impl ResolvedTokens {
    pub fn active(&self) -> &ResolvedPalette {
        match self.active_mode {
            ResolvedColorMode::Light => &self.light,
            ResolvedColorMode::Dark => &self.dark,
        }
    }

    pub fn to_snapshot(&self) -> ResolvedTokensSnapshot {
        ResolvedTokensSnapshot {
            active_mode: self.active_mode,
            colors: self.active().hex_map.clone(),
            noctalia_palette_v2: Some(ResolvedPaletteV2Snapshot {
                dark: self.noctalia_palette_v2.dark.role_map(),
                light: self.noctalia_palette_v2.light.role_map(),
            }),
        }
    }
}

pub fn resolve_shelf_height(density: ShelfDensity) -> u32 {
    match density {
        ShelfDensity::Dense => 48,
        ShelfDensity::SemiDense => 52,
        ShelfDensity::Comfortable => 56,
    }
}

pub fn resolve_active_mode(mode: ColorMode) -> ResolvedColorMode {
    match mode {
        ColorMode::Light => ResolvedColorMode::Light,
        ColorMode::Dark | ColorMode::Auto => ResolvedColorMode::Dark,
    }
}

/// Spec §3.6.2 (BlurredBackgroundShield rule):
/// Backdrop blur is active only when `blur_enabled` is true, `surface_opacity < 1.0`, and `blur_sigma > 0`.
pub fn resolve_effective_blur(theme: &ChromeOsTheme) -> bool {
    theme.material.blur_enabled
        && theme.material.surface_opacity < 1.0
        && theme.material.blur_sigma > 0.0
}

pub fn resolve_tokens(theme: &ChromeOsTheme) -> Result<ResolvedTokens, String> {
    let effective_seed = normalize_seed_color(&theme.color.seed_color)?;
    let seed_rgb = hex_to_rgb(&effective_seed)?;
    let seed_hct = rgb_to_hct(seed_rgb);
    let seed_hsv_hue = (rgb_to_hsv_hue(seed_rgb) * 100.0).round() / 100.0;

    let mut core = generate_core_palettes(
        &effective_seed,
        theme.color.scheme,
        theme.color.spec_version,
    )?;
    let mut harm = generate_harmonized_palettes(&effective_seed, theme.color.harmonize_status)?;
    let mut sparkle = generate_sparkle_palettes(&effective_seed)?;

    let effective_blur = resolve_effective_blur(theme);
    let effective_blur_sigma = if effective_blur {
        theme.material.blur_sigma
    } else {
        0.0
    };
    let effective_surface_opacity = if effective_blur {
        theme.material.surface_opacity
    } else {
        1.0
    };
    let effective_toast_opacity = if effective_blur {
        theme.material.toast_opacity
    } else {
        1.0
    };

    let hb_scale = if theme.material.highlight_border.enabled {
        theme.material.highlight_border.inner_opacity_scale
    } else {
        0.0
    };

    let mut build_mode = |mode: ResolvedColorMode| -> Result<(ResolvedPalette, NoctaliaPaletteV2Mode), String> {
        let is_light = mode == ResolvedColorMode::Light;
        let p = &mut core.primary;
        let s = &mut core.secondary;
        let t = &mut core.tertiary;
        let n = &mut core.neutral;
        let nv = &mut core.neutralvariant;
        let g = &mut harm.green;
        let y = &mut harm.yellow;
        let r = &mut harm.red;
        let b = &mut harm.blue;

        let black: Rgb = [0, 0, 0];

        let is_2025 = matches!(theme.color.spec_version, ColorSpecVersion::Spec2025);
        let is_2026 = matches!(theme.color.spec_version, ColorSpecVersion::Spec2026);
        let surf_base = if is_2026 {
            if is_light { n.tone_rgb(98) } else { n.tone_rgb(4) }
        } else if is_2025 {
            if is_light { n.tone_rgb(96) } else { n.tone_rgb(6) }
        } else if is_light {
            n.tone_rgb(99)
        } else {
            n.tone_rgb(10)
        };
        let tint_src = if is_light { p.tone_rgb(40) } else { p.tone_rgb(80) };
        let (surface1_rgb, surface2_rgb, surface3_rgb, surface4_rgb, surface5_rgb) = if is_2026 {
            (
                alpha_blend(nv.tone_rgb(if is_light { 96 } else { 6 }), 0.36, n.tone_rgb(if is_light { 96 } else { 6 })),
                alpha_blend(nv.tone_rgb(if is_light { 94 } else { 9 }), 0.57, n.tone_rgb(if is_light { 94 } else { 9 })),
                alpha_blend(nv.tone_rgb(if is_light { 92 } else { 12 }), 0.71, n.tone_rgb(if is_light { 92 } else { 12 })),
                nv.tone_rgb(if is_light { 90 } else { 15 }),
                nv.tone_rgb(if is_light { 87 } else { 18 }),
            )
        } else {
            (
                alpha_blend(tint_src, if is_2025 { if is_light { 0.09 } else { 0.07 } } else { 0.05 }, surf_base),
                alpha_blend(tint_src, if is_2025 { if is_light { 0.14 } else { 0.11 } } else { 0.08 }, surf_base),
                alpha_blend(tint_src, if is_2025 { if is_light { 0.20 } else { 0.16 } } else { 0.11 }, surf_base),
                alpha_blend(tint_src, if is_2025 { if is_light { 0.23 } else { 0.19 } } else { 0.12 }, surf_base),
                alpha_blend(tint_src, if is_2025 { if is_light { 0.26 } else { 0.22 } } else { 0.14 }, surf_base),
            )
        };

        let primary_container_rgb = if is_2026 {
            if is_light { p.tone_rgb(82) } else { p.tone_rgb(35) }
        } else if is_2025 {
            if is_light { p.tone_rgb(80) } else { p.tone_rgb(30) }
        } else if is_light {
            p.tone_rgb(90)
        } else {
            alpha_blend(p.tone_rgb(30), 0.08, s.tone_rgb(30))
        };

        let base_elevated_rgb = if is_light {
            nv.tone_rgb(100)
        } else {
            alpha_blend(
                p.tone_rgb(80),
                0.11,
                alpha_blend(n.tone_rgb(80), 0.02, n.tone_rgb(10)),
            )
        };

        let header_rgb = if is_light { s.tone_rgb(90) } else { s.tone_rgb(12) };
        let header_unfocused_rgb = if is_light {
            alpha_blend(s.tone_rgb(90), 0.28, nv.tone_rgb(90))
        } else {
            alpha_blend(s.tone_rgb(12), 0.60, n.tone_rgb(25))
        };

        let on_surface_rgb = if is_2026 {
            if is_light { nv.tone_rgb(12) } else { nv.tone_rgb(95) }
        } else if is_light {
            n.tone_rgb(10)
        } else {
            n.tone_rgb(90)
        };
        let on_surface_variant_rgb = if is_light { nv.tone_rgb(30) } else { nv.tone_rgb(80) };
        let shadow_base_rgb = if is_light { n.tone_rgb(30) } else { n.tone_rgb(0) };

        let success_container_rgb = if is_light {
            g.tone_rgb(95)
        } else {
            alpha_blend(g.tone_rgb(95), 0.20, black)
        };
        let warning_container_rgb = if is_light {
            y.tone_rgb(90)
        } else {
            alpha_blend(y.tone_rgb(90), 0.20, black)
        };
        let error_container_rgb = if is_light {
            r.tone_rgb(90)
        } else {
            alpha_blend(r.tone_rgb(80), 0.20, black)
        };
        let progress_container_rgb = if is_light {
            b.tone_rgb(90)
        } else {
            alpha_blend(b.tone_rgb(80), 0.20, black)
        };

        let sys_highlight_alpha = ((if is_light { 0.16 } else { 0.06 }) * hb_scale).clamp(0.0, 1.0);
        let sys_border_alpha = if theme.material.highlight_border.enabled {
            0.08
        } else {
            0.0
        };
        let sys_border1_alpha = if theme.material.highlight_border.enabled {
            if is_light { 0.06 } else { 0.08 }
        } else {
            0.0
        };

        let system_on_base_rgb = if is_2026 {
            if is_light { nv.tone_rgb(94) } else { nv.tone_rgb(20) }
        } else if is_2025 {
            if is_light { nv.tone_rgb(92) } else { nv.tone_rgb(24) }
        } else if is_light {
            nv.tone_rgb(99)
        } else {
            nv.tone_rgb(40)
        };
        let system_on_base_alpha = if effective_blur {
            if is_light {
                if is_2026 { 0.70 } else if is_2025 { 0.65 } else { 0.60 }
            } else if is_2026 {
                0.65
            } else if is_2025 {
                0.60
            } else {
                0.50
            }
        } else {
            1.0
        };
        let system_on_base_opaque_rgb = if is_2026 {
            if is_light { nv.tone_rgb(90) } else { nv.tone_rgb(18) }
        } else if is_2025 {
            if is_light { nv.tone_rgb(88) } else { nv.tone_rgb(22) }
        } else if is_light {
            nv.tone_rgb(95)
        } else {
            nv.tone_rgb(30)
        };

        let primary = TokenColor::opaque(if is_light { p.tone_rgb(40) } else { p.tone_rgb(80) });
        let on_primary = TokenColor::opaque(if is_light {
            p.tone_rgb(100)
        } else {
            p.tone_rgb(if is_2026 { 15 } else { 20 })
        });
        let primary_container = TokenColor::opaque(primary_container_rgb);
        let on_primary_container = TokenColor::opaque(if is_light {
            p.tone_rgb(10)
        } else {
            p.tone_rgb(if is_2026 { 95 } else { 90 })
        });
        let system_primary_container = TokenColor::opaque(p.tone_rgb(if is_2026 {
            if is_light { 72 } else { 82 }
        } else if is_2025 && is_light {
            70
        } else {
            80
        }));
        let system_on_primary_container = TokenColor::opaque(p.tone_rgb(10));
        let secondary = TokenColor::opaque(if is_light { s.tone_rgb(40) } else { s.tone_rgb(80) });
        let on_secondary = TokenColor::opaque(if is_light { s.tone_rgb(100) } else { s.tone_rgb(20) });
        let secondary_container = TokenColor::opaque(if is_light { s.tone_rgb(90) } else { s.tone_rgb(30) });
        let on_secondary_container = TokenColor::opaque(if is_light { s.tone_rgb(10) } else { s.tone_rgb(90) });
        let tertiary = TokenColor::opaque(if is_light { t.tone_rgb(40) } else { t.tone_rgb(80) });
        let on_tertiary = TokenColor::opaque(if is_light { t.tone_rgb(100) } else { t.tone_rgb(20) });
        let tertiary_container = TokenColor::opaque(if is_light { t.tone_rgb(90) } else { t.tone_rgb(30) });
        let on_tertiary_container = TokenColor::opaque(if is_light { t.tone_rgb(10) } else { t.tone_rgb(90) });

        let surface = TokenColor::opaque(surf_base);
        let surface1 = TokenColor::opaque(surface1_rgb);
        let surface2 = TokenColor::opaque(surface2_rgb);
        let surface3 = TokenColor::opaque(surface3_rgb);
        let surface4 = TokenColor::opaque(surface4_rgb);
        let surface5 = TokenColor::opaque(surface5_rgb);

        let system_base = TokenColor::opaque(if is_light { nv.tone_rgb(90) } else { nv.tone_rgb(0) });
        let system_base_elevated = if effective_blur {
            TokenColor::translucent(surface3_rgb, effective_surface_opacity)
        } else {
            TokenColor::opaque(surface3_rgb)
        };
        let system_base_elevated_opaque = TokenColor::opaque(surface3_rgb);
        let toast_shield_80 = if effective_blur {
            TokenColor::translucent(surface3_rgb, effective_toast_opacity)
        } else {
            TokenColor::opaque(surface3_rgb)
        };
        let system_on_base = if effective_blur {
            TokenColor::translucent(system_on_base_rgb, system_on_base_alpha)
        } else {
            TokenColor::opaque(system_on_base_opaque_rgb)
        };
        let system_on_base_opaque = TokenColor::opaque(system_on_base_opaque_rgb);
        let system_on_base1 = TokenColor::translucent(
            if is_light { n.tone_rgb(10) } else { n.tone_rgb(99) },
            if is_light { 0.06 } else { 0.10 },
        );

        let app_base = TokenColor::opaque(if is_2026 {
            if is_light { n.tone_rgb(98) } else { n.tone_rgb(4) }
        } else if is_light {
            n.tone_rgb(99)
        } else {
            n.tone_rgb(8)
        });
        let app_base_shaded = TokenColor::opaque(if is_light { nv.tone_rgb(95) } else { n.tone_rgb(0) });
        let base_elevated = TokenColor::opaque(base_elevated_rgb);
        let header = TokenColor::opaque(header_rgb);
        let header_unfocused = TokenColor::opaque(header_unfocused_rgb);

        let on_surface = TokenColor::opaque(on_surface_rgb);
        let on_surface_variant = TokenColor::opaque(on_surface_variant_rgb);
        let outline = TokenColor::opaque(if is_light { nv.tone_rgb(50) } else { nv.tone_rgb(60) });
        let separator = TokenColor::translucent(if is_light { n.tone_rgb(10) } else { n.tone_rgb(90) }, 0.14);
        let disabled = TokenColor::translucent(on_surface_rgb, 0.38);
        let disabled_opaque = TokenColor::opaque(if is_light { nv.tone_rgb(80) } else { nv.tone_rgb(30) });
        let disabled_container = TokenColor::translucent(on_surface_rgb, 0.12);
        let scrim = TokenColor::translucent(if is_light { nv.tone_rgb(60) } else { nv.tone_rgb(0) }, 0.60);
        let scrim2 = TokenColor::translucent(
            if is_light { s.tone_rgb(90) } else { s.tone_rgb(30) },
            if is_light { 0.60 } else { 0.48 },
        );

        let system_highlight = TokenColor::translucent(n.tone_rgb(100), sys_highlight_alpha);
        let system_border = TokenColor::translucent(n.tone_rgb(0), sys_border_alpha);
        let system_border1 = TokenColor::translucent(n.tone_rgb(0), sys_border1_alpha);
        let shadow = TokenColor::opaque(shadow_base_rgb);
        let shadow_key = TokenColor::translucent(shadow_base_rgb, 0.20);
        let shadow_ambient = TokenColor::translucent(shadow_base_rgb, 0.10);

        let hover_on_prominent = TokenColor::translucent(
            if is_light { n.tone_rgb(99) } else { n.tone_rgb(10) },
            if is_light { 0.10 } else { 0.06 },
        );
        let hover_on_subtle = TokenColor::translucent(
            if is_light { n.tone_rgb(10) } else { n.tone_rgb(99) },
            if is_light { 0.06 } else { 0.10 },
        );
        let ripple_primary = TokenColor::translucent(if is_light { p.tone_rgb(70) } else { p.tone_rgb(60) }, 0.32);
        let ripple_neutral_on_prominent = TokenColor::translucent(
            if is_light { n.tone_rgb(99) } else { n.tone_rgb(10) },
            if is_light { 0.16 } else { 0.08 },
        );
        let ripple_neutral_on_subtle = TokenColor::translucent(
            if is_light { n.tone_rgb(10) } else { n.tone_rgb(90) },
            if is_light { 0.12 } else { 0.16 },
        );
        let focus_ring = TokenColor::opaque(if is_light { p.tone_rgb(40) } else { p.tone_rgb(80) });
        let focus_ring_on_primary_container = TokenColor::opaque(p.tone_rgb(40));
        let highlight_shape = TokenColor::translucent(p.tone_rgb(70), 0.30);
        let highlight_text = TokenColor::translucent(p.tone_rgb(70), 0.60);

        let success = TokenColor::opaque(if is_light { g.tone_rgb(50) } else { g.tone_rgb(80) });
        let success_container = TokenColor::opaque(success_container_rgb);
        let on_success_container = TokenColor::opaque(if is_light { g.tone_rgb(30) } else { g.tone_rgb(90) });
        let warning = TokenColor::opaque(if is_light { y.tone_rgb(50) } else { y.tone_rgb(80) });
        let warning_container = TokenColor::opaque(warning_container_rgb);
        let on_warning_container = TokenColor::opaque(if is_light { y.tone_rgb(30) } else { y.tone_rgb(80) });
        let system_warning_container = TokenColor::opaque(y.tone_rgb(80));
        let system_on_warning_container = TokenColor::opaque(y.tone_rgb(10));
        let error = TokenColor::opaque(if is_light { r.tone_rgb(50) } else { r.tone_rgb(80) });
        let error_container = TokenColor::opaque(error_container_rgb);
        let on_error_container = TokenColor::opaque(if is_light { r.tone_rgb(30) } else { r.tone_rgb(80) });
        let system_error_container = TokenColor::opaque(r.tone_rgb(80));
        let system_on_error_container = TokenColor::opaque(r.tone_rgb(10));
        let progress = TokenColor::opaque(if is_light { b.tone_rgb(50) } else { b.tone_rgb(80) });
        let progress_container = TokenColor::opaque(progress_container_rgb);
        let on_progress_container = TokenColor::opaque(if is_light { b.tone_rgb(30) } else { b.tone_rgb(80) });
        let privacy_indicator = TokenColor::from_hex_opaque(if is_light { "#146c2e" } else { "#37be5f" })?;

        let sparkle_analog = TokenColor::opaque(if is_light {
            sparkle.analog.tone_rgb(40)
        } else {
            sparkle.analog.tone_rgb(80)
        });
        let sparkle_muted = TokenColor::opaque(if is_light {
            sparkle.muted.tone_rgb(40)
        } else {
            sparkle.muted.tone_rgb(80)
        });
        let sparkle_complement = TokenColor::opaque(if is_light {
            sparkle.complement.tone_rgb(40)
        } else {
            sparkle.complement.tone_rgb(80)
        });

        let highlight_border = HighlightBorderStrokes {
            enabled: theme.material.highlight_border.enabled,
            outer: system_border.clone(),
            outer_on_shadow: system_border1.clone(),
            inner: system_highlight.clone(),
        };

        let mut contrast = BTreeMap::new();
        contrast.insert(
            "onSurfaceVsSurface3".to_string(),
            wcag_check(&on_surface.hex, &surface3.hex)?,
        );
        contrast.insert(
            "onSurfaceVariantVsSurface3".to_string(),
            wcag_check(&on_surface_variant.hex, &surface3.hex)?,
        );
        contrast.insert(
            "onPrimaryVsPrimary".to_string(),
            wcag_check(&on_primary.hex, &primary.hex)?,
        );
        contrast.insert(
            "systemOnPrimaryContainerVsContainer".to_string(),
            wcag_check(&system_on_primary_container.hex, &system_primary_container.hex)?,
        );
        contrast.insert(
            "onSuccessContainerVsContainer".to_string(),
            wcag_check(&on_success_container.hex, &success_container.hex)?,
        );
        contrast.insert(
            "systemOnWarningContainerVsContainer".to_string(),
            wcag_check(&system_on_warning_container.hex, &system_warning_container.hex)?,
        );
        contrast.insert(
            "systemOnErrorContainerVsContainer".to_string(),
            wcag_check(&system_on_error_container.hex, &system_error_container.hex)?,
        );

        let mut hex_map = BTreeMap::new();
        let pairs: [(&str, &TokenColor); 74] = [
            ("primary", &primary),
            ("onPrimary", &on_primary),
            ("primaryContainer", &primary_container),
            ("onPrimaryContainer", &on_primary_container),
            ("systemPrimaryContainer", &system_primary_container),
            ("systemOnPrimaryContainer", &system_on_primary_container),
            ("secondary", &secondary),
            ("onSecondary", &on_secondary),
            ("secondaryContainer", &secondary_container),
            ("onSecondaryContainer", &on_secondary_container),
            ("tertiary", &tertiary),
            ("onTertiary", &on_tertiary),
            ("tertiaryContainer", &tertiary_container),
            ("onTertiaryContainer", &on_tertiary_container),
            ("surface", &surface),
            ("surface1", &surface1),
            ("surface2", &surface2),
            ("surface3", &surface3),
            ("surface4", &surface4),
            ("surface5", &surface5),
            ("systemBase", &system_base),
            ("systemBaseElevated", &system_base_elevated),
            ("systemBaseElevatedOpaque", &system_base_elevated_opaque),
            ("toastShield80", &toast_shield_80),
            ("systemOnBase", &system_on_base),
            ("systemOnBaseOpaque", &system_on_base_opaque),
            ("systemOnBase1", &system_on_base1),
            ("appBase", &app_base),
            ("appBaseShaded", &app_base_shaded),
            ("baseElevated", &base_elevated),
            ("header", &header),
            ("headerUnfocused", &header_unfocused),
            ("onSurface", &on_surface),
            ("onSurfaceVariant", &on_surface_variant),
            ("outline", &outline),
            ("separator", &separator),
            ("disabled", &disabled),
            ("disabledOpaque", &disabled_opaque),
            ("disabledContainer", &disabled_container),
            ("scrim", &scrim),
            ("scrim2", &scrim2),
            ("systemHighlight", &system_highlight),
            ("systemBorder", &system_border),
            ("systemBorder1", &system_border1),
            ("shadow", &shadow),
            ("shadowKey", &shadow_key),
            ("shadowAmbient", &shadow_ambient),
            ("hoverOnProminent", &hover_on_prominent),
            ("hoverOnSubtle", &hover_on_subtle),
            ("ripplePrimary", &ripple_primary),
            ("rippleNeutralOnProminent", &ripple_neutral_on_prominent),
            ("rippleNeutralOnSubtle", &ripple_neutral_on_subtle),
            ("focusRing", &focus_ring),
            ("focusRingOnPrimaryContainer", &focus_ring_on_primary_container),
            ("highlightShape", &highlight_shape),
            ("highlightText", &highlight_text),
            ("success", &success),
            ("successContainer", &success_container),
            ("onSuccessContainer", &on_success_container),
            ("warning", &warning),
            ("warningContainer", &warning_container),
            ("onWarningContainer", &on_warning_container),
            ("systemWarningContainer", &system_warning_container),
            ("systemOnWarningContainer", &system_on_warning_container),
            ("error", &error),
            ("errorContainer", &error_container),
            ("onErrorContainer", &on_error_container),
            ("systemErrorContainer", &system_error_container),
            ("systemOnErrorContainer", &system_on_error_container),
            ("progress", &progress),
            ("progressContainer", &progress_container),
            ("onProgressContainer", &on_progress_container),
            ("privacyIndicator", &privacy_indicator),
            ("sparkleAnalog", &sparkle_analog),
        ];
        for (k, v) in pairs {
            hex_map.insert(k.to_string(), v.hex.clone());
        }
        hex_map.insert("sparkleMuted".to_string(), sparkle_muted.hex.clone());
        hex_map.insert("sparkleComplement".to_string(), sparkle_complement.hex.clone());

        let palette_v2 = NoctaliaPaletteV2Mode {
            primary: primary.hex.clone(),
            on_primary: on_primary.hex.clone(),
            secondary: secondary.hex.clone(),
            on_secondary: on_secondary.hex.clone(),
            tertiary: tertiary.hex.clone(),
            on_tertiary: on_tertiary.hex.clone(),
            error: error.hex.clone(),
            on_error: if is_light {
                "#ffffff".to_string()
            } else {
                system_on_error_container.hex.clone()
            },
            surface: surface.hex.clone(),
            on_surface: on_surface.hex.clone(),
            surface_container: surface3.hex.clone(),
            on_surface_variant: on_surface_variant.hex.clone(),
            outline_variant: if is_light { nv.tone_hex(80) } else { nv.tone_hex(30) },
            hover: if is_light {
                system_base.hex.clone()
            } else {
                n.tone_hex(25)
            },
            on_hover: on_surface.hex.clone(),
            terminal: if is_light {
                NoctaliaTerminalPalette {
                    background: app_base.hex.clone(),
                    foreground: on_surface.hex.clone(),
                    cursor: primary.hex.clone(),
                    cursor_text: app_base.hex.clone(),
                    selection_bg: primary_container.hex.clone(),
                    selection_fg: on_primary_container.hex.clone(),
                    normal: NoctaliaTerminalColors {
                        black: n.tone_hex(15),
                        red: r.tone_hex(40),
                        green: g.tone_hex(40),
                        yellow: y.tone_hex(40),
                        blue: b.tone_hex(40),
                        magenta: sparkle.analog.tone_hex(40),
                        cyan: t.tone_hex(40),
                        white: n.tone_hex(35),
                    },
                    bright: NoctaliaTerminalColors {
                        black: n.tone_hex(40),
                        red: r.tone_hex(30),
                        green: g.tone_hex(30),
                        yellow: y.tone_hex(30),
                        blue: b.tone_hex(30),
                        magenta: sparkle.analog.tone_hex(30),
                        cyan: t.tone_hex(30),
                        white: n.tone_hex(20),
                    },
                }
            } else {
                NoctaliaTerminalPalette {
                    background: app_base.hex.clone(),
                    foreground: on_surface.hex.clone(),
                    cursor: primary.hex.clone(),
                    cursor_text: app_base.hex.clone(),
                    selection_bg: primary_container.hex.clone(),
                    selection_fg: on_primary_container.hex.clone(),
                    normal: NoctaliaTerminalColors {
                        black: n.tone_hex(55),
                        red: r.tone_hex(80),
                        green: g.tone_hex(80),
                        yellow: y.tone_hex(80),
                        blue: b.tone_hex(80),
                        magenta: sparkle.analog.tone_hex(80),
                        cyan: t.tone_hex(80),
                        white: nv.tone_hex(80),
                    },
                    bright: NoctaliaTerminalColors {
                        black: nv.tone_hex(70),
                        red: r.tone_hex(90),
                        green: g.tone_hex(90),
                        yellow: y.tone_hex(90),
                        blue: b.tone_hex(90),
                        magenta: sparkle.analog.tone_hex(90),
                        cyan: t.tone_hex(90),
                        white: n.tone_hex(99),
                    },
                }
            },
        };

        let resolved_palette = ResolvedPalette {
            primary,
            on_primary,
            primary_container,
            on_primary_container,
            system_primary_container,
            system_on_primary_container,
            secondary,
            on_secondary,
            secondary_container,
            on_secondary_container,
            tertiary,
            on_tertiary,
            tertiary_container,
            on_tertiary_container,
            surface,
            surface1,
            surface2,
            surface3,
            surface4,
            surface5,
            system_base,
            system_base_elevated,
            system_base_elevated_opaque,
            toast_shield_80,
            system_on_base,
            system_on_base_opaque,
            system_on_base1,
            app_base,
            app_base_shaded,
            base_elevated,
            header,
            header_unfocused,
            on_surface,
            on_surface_variant,
            outline,
            separator,
            disabled,
            disabled_opaque,
            disabled_container,
            scrim,
            scrim2,
            system_highlight,
            system_border,
            system_border1,
            shadow,
            shadow_key,
            shadow_ambient,
            hover_on_prominent,
            hover_on_subtle,
            ripple_primary,
            ripple_neutral_on_prominent,
            ripple_neutral_on_subtle,
            focus_ring,
            focus_ring_on_primary_container,
            highlight_shape,
            highlight_text,
            success,
            success_container,
            on_success_container,
            warning,
            warning_container,
            on_warning_container,
            system_warning_container,
            system_on_warning_container,
            error,
            error_container,
            on_error_container,
            system_error_container,
            system_on_error_container,
            progress,
            progress_container,
            on_progress_container,
            privacy_indicator,
            sparkle_analog,
            sparkle_muted,
            sparkle_complement,
            highlight_border,
            contrast,
            hex_map,
        };

        Ok((resolved_palette, palette_v2))
    };

    let (light, light_v2) = build_mode(ResolvedColorMode::Light)?;
    let (dark, dark_v2) = build_mode(ResolvedColorMode::Dark)?;

    Ok(ResolvedTokens {
        active_mode: resolve_active_mode(theme.color.mode),
        effective_seed,
        seed_hct,
        seed_hsv_hue,
        effective_blur,
        effective_blur_sigma,
        effective_surface_opacity,
        effective_toast_opacity,
        shelf_height: resolve_shelf_height(theme.shelf.density),
        light,
        dark,
        noctalia_palette_v2: NoctaliaPaletteV2 {
            version: 2,
            base: "ChromeOS".to_string(),
            dark: dark_v2,
            light: light_v2,
        },
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn loads_all_six_builtin_presets() {
        let presets = builtin_presets().expect("presets should parse");
        assert_eq!(presets.len(), 6);
        for p in &presets {
            assert_eq!(p.theme.schema_version, 1);
            let tokens = resolve_tokens(&p.theme)
                .unwrap_or_else(|e| panic!("preset {} failed to resolve: {e}", p.id));
            assert!(!tokens.active().hex_map.is_empty());
        }
    }

    #[test]
    fn authentic_dark_669df6_tokens_match_spec() {
        let theme = load_preset("authentic-dark").unwrap().unwrap();
        let tokens = resolve_tokens(&theme).unwrap();

        assert_eq!(tokens.active_mode, ResolvedColorMode::Dark);
        assert!(tokens.effective_blur);
        assert_eq!(tokens.shelf_height, 48);

        // Light opaque tokens
        assert_eq!(tokens.light.primary.hex, "#3b5e98");
        assert_eq!(tokens.light.on_primary.hex, "#ffffff");
        assert_eq!(tokens.light.primary_container.hex, "#d6e3ff");
        assert_eq!(tokens.light.system_primary_container.hex, "#aac7ff");
        assert_eq!(tokens.light.surface3.hex, "#e8eaf4");
        assert_eq!(tokens.light.header.hex, "#dae2f9");
        assert_eq!(tokens.light.header_unfocused.hex, "#dee2f0");
        assert_eq!(tokens.light.privacy_indicator.hex, "#146c2e");

        // Dark opaque tokens
        assert_eq!(tokens.dark.primary.hex, "#aac7ff");
        assert_eq!(tokens.dark.on_primary.hex, "#002f64");
        assert_eq!(tokens.dark.primary_container.hex, "#3c475c");
        assert_eq!(tokens.dark.system_primary_container.hex, "#aac7ff");
        assert_eq!(tokens.dark.surface3.hex, "#292f39");
        assert_eq!(tokens.dark.header.hex, "#172030");
        assert_eq!(tokens.dark.header_unfocused.hex, "#252b37");
        assert_eq!(tokens.dark.base_elevated.hex, "#2c313b");
        assert_eq!(tokens.dark.privacy_indicator.hex, "#37be5f");

        // Translucent tokens with blur enabled
        assert_eq!(tokens.dark.system_base_elevated.hex, "#292f39e6");
        assert_eq!(tokens.dark.toast_shield_80.hex, "#292f39cc");
        assert_eq!(tokens.dark.system_on_base.hex, "#5b5e6680");
        assert_eq!(tokens.dark.highlight_border.inner.rgba_css, "rgba(255, 255, 255, 0.06)");
        assert_eq!(tokens.dark.highlight_border.outer.rgba_css, "rgba(0, 0, 0, 0.08)");

        // Noctalia Palette V2 roles
        assert_eq!(tokens.noctalia_palette_v2.version, 2);
        assert_eq!(tokens.noctalia_palette_v2.base, "ChromeOS");
        assert_eq!(tokens.noctalia_palette_v2.dark.role_map().len(), 15);
        assert_eq!(tokens.noctalia_palette_v2.dark.surface_container, "#292f39");
    }

    #[test]
    fn blur_fallback_produces_opaque_tokens() {
        let mut theme = ChromeOsTheme::default();
        theme.material.blur_enabled = false;
        assert!(!resolve_effective_blur(&theme));

        let tokens = resolve_tokens(&theme).unwrap();
        assert!(!tokens.effective_blur);
        assert_eq!(tokens.effective_blur_sigma, 0.0);
        assert_eq!(tokens.effective_surface_opacity, 1.0);
        assert_eq!(tokens.dark.system_base_elevated.hex, "#292f39");
        assert_eq!(tokens.dark.system_on_base.hex, "#44474e");

        // Also opaque when surfaceOpacity == 1.0 even if blurEnabled == true
        theme.material.blur_enabled = true;
        theme.material.surface_opacity = 1.0;
        assert!(!resolve_effective_blur(&theme));
    }
}
