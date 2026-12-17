use crate::theme::{ResolvedColorMode, TokenColor};
use gpui::{Rgba, rgb, rgba};

pub const UI_FONT: &str = "Noto Sans";
pub const MONO_FONT: &str = "monospace";

#[derive(Debug, Clone, Copy)]
pub struct WorkbenchChrome {
    pub is_light: bool,
    pub canvas: Rgba,
    pub rail: Rgba,
    pub control: Rgba,
    pub control_hover: Rgba,
    pub control_active: Rgba,
    pub hairline: Rgba,
    pub text_primary: Rgba,
    pub text_secondary: Rgba,
    pub text_muted: Rgba,
    pub accent: Rgba,
    pub on_accent: Rgba,
    pub accent_subtle: Rgba,
    pub status_ok: Rgba,
    pub status_warn: Rgba,
    pub status_err: Rgba,
}

impl WorkbenchChrome {
    pub fn for_mode(mode: ResolvedColorMode) -> Self {
        match mode {
            ResolvedColorMode::Dark => Self::dark(),
            ResolvedColorMode::Light => Self::light(),
        }
    }

    pub fn dark() -> Self {
        Self {
            is_light: false,
            canvas: rgb(0x111317),
            rail: rgb(0x17191e),
            control: rgb(0x1e2128),
            control_hover: rgb(0x262a33),
            control_active: rgb(0x2d323d),
            hairline: rgb(0x282c34),
            text_primary: rgb(0xe6e8ec),
            text_secondary: rgb(0x9aa0a6),
            text_muted: rgb(0x6e7681),
            accent: rgb(0x8ab4f8),
            on_accent: rgb(0x0b1220),
            accent_subtle: rgba(0x8ab4f824),
            status_ok: rgb(0x34a853),
            status_warn: rgb(0xfbbc04),
            status_err: rgb(0xea4335),
        }
    }

    pub fn light() -> Self {
        Self {
            is_light: true,
            canvas: rgb(0xf1f3f6),
            rail: rgb(0xffffff),
            control: rgb(0xf4f5f8),
            control_hover: rgb(0xe8ebef),
            control_active: rgb(0xdde1e7),
            hairline: rgb(0xd8dce3),
            text_primary: rgb(0x1a1d23),
            text_secondary: rgb(0x525866),
            text_muted: rgb(0x7c8391),
            accent: rgb(0x3b82f6),
            on_accent: rgb(0xffffff),
            accent_subtle: rgba(0x3b82f61f),
            status_ok: rgb(0x188038),
            status_warn: rgb(0xb06000),
            status_err: rgb(0xc5221f),
        }
    }
}

#[inline]
pub fn token_rgba(tc: &TokenColor) -> Rgba {
    rgba(tc.to_u32_rgba())
}

#[inline]
pub fn token_rgb(tc: &TokenColor) -> Rgba {
    rgb(tc.to_u32_rgb())
}

#[inline]
pub fn scaled_px(base: u32, scale: f64) -> f32 {
    ((base as f64) * scale).round().max(0.0) as f32
}

pub const SEED_SWATCHES: [(&str, &str); 6] = [
    ("#669df6", "Google Blue"),
    ("#12b5cb", "Teal"),
    ("#34a853", "Green"),
    ("#fbbc04", "Amber"),
    ("#ee675c", "Coral"),
    ("#a142f4", "Violet"),
];

pub const FONT_FAMILIES: [&str; 4] = [
    "Google Sans",
    "Google Sans Text",
    "Noto Sans",
    "Inter",
];

pub fn parse_font_families(fc_list_output: &str) -> Vec<String> {
    use std::collections::HashSet;

    let mut seen = HashSet::new();
    let mut installed = Vec::new();

    for line in fc_list_output.lines() {
        let primary = line.split(',').next().unwrap_or("").trim();
        if primary.is_empty() {
            continue;
        }
        let key = primary.to_lowercase();
        if seen.insert(key) {
            installed.push(primary.to_string());
        }
    }

    installed.sort_by_key(|name| name.to_lowercase());

    let mut result = Vec::with_capacity(FONT_FAMILIES.len() + installed.len());
    let mut emitted = HashSet::new();

    for &preferred in &FONT_FAMILIES {
        let key = preferred.to_lowercase();
        if emitted.insert(key) {
            result.push(preferred.to_string());
        }
    }

    for family in installed {
        let key = family.to_lowercase();
        if emitted.insert(key) {
            result.push(family);
        }
    }

    result
}

pub fn discover_system_fonts() -> Vec<String> {
    match std::process::Command::new("fc-list")
        .args([":", "family"])
        .output()
    {
        Ok(output) if output.status.success() => {
            let stdout = String::from_utf8_lossy(&output.stdout);
            parse_font_families(&stdout)
        }
        _ => FONT_FAMILIES.iter().map(|s| (*s).to_string()).collect(),
    }
}

#[cfg(test)]
mod tests {
    use super::parse_font_families;

    #[test]
    fn parses_deduplicates_and_keeps_preferred_fonts_first() {
        let raw = "\
JetBrains Mono,JetBrains Mono NL
Adwaita Sans
Noto Sans,Noto Sans Regular
jetbrains mono
";
        let families = parse_font_families(raw);
        assert_eq!(&families[..4], &["Google Sans", "Google Sans Text", "Noto Sans", "Inter"]);
        assert_eq!(
            families[4..],
            ["Adwaita Sans".to_string(), "JetBrains Mono".to_string()]
        );
    }
}
