use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::sync::LazyLock;

pub type Rgb = [u8; 3];
pub type Rgba = [u8; 4];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default, Serialize, Deserialize)]
pub enum ColorSpecVersion {
    #[default]
    #[serde(rename = "2021")]
    Spec2021,
    #[serde(rename = "2025")]
    Spec2025,
    #[serde(rename = "2026")]
    Spec2026,
}

impl ColorSpecVersion {
    pub const ALL: [ColorSpecVersion; 3] = [
        ColorSpecVersion::Spec2021,
        ColorSpecVersion::Spec2025,
        ColorSpecVersion::Spec2026,
    ];

    pub fn as_str(self) -> &'static str {
        match self {
            ColorSpecVersion::Spec2021 => "2021",
            ColorSpecVersion::Spec2025 => "2025",
            ColorSpecVersion::Spec2026 => "2026",
        }
    }

    pub fn display_name(self) -> &'static str {
        match self {
            ColorSpecVersion::Spec2021 => "2021 (Jelly)",
            ColorSpecVersion::Spec2025 => "2025 (Expressive)",
            ColorSpecVersion::Spec2026 => "2026 (CMF)",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ColorScheme {
    TonalSpot,
    Vibrant,
    Neutral,
    Expressive,
    Static,
}

impl ColorScheme {
    pub const ALL: [ColorScheme; 5] = [
        ColorScheme::TonalSpot,
        ColorScheme::Vibrant,
        ColorScheme::Neutral,
        ColorScheme::Expressive,
        ColorScheme::Static,
    ];

    pub fn as_str(self) -> &'static str {
        match self {
            ColorScheme::TonalSpot => "tonal_spot",
            ColorScheme::Vibrant => "vibrant",
            ColorScheme::Neutral => "neutral",
            ColorScheme::Expressive => "expressive",
            ColorScheme::Static => "static",
        }
    }

    pub fn display_name(self) -> &'static str {
        match self {
            ColorScheme::TonalSpot => "Tonal Spot",
            ColorScheme::Vibrant => "Vibrant",
            ColorScheme::Neutral => "Neutral",
            ColorScheme::Expressive => "Expressive",
            ColorScheme::Static => "Static",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct HctColor {
    pub hue: f64,
    pub chroma: f64,
    pub tone: f64,
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct WcagContrastCheck {
    pub ratio: f64,
    pub aa: bool,
    pub aaa: bool,
    pub aa_large: bool,
}

const SRGB_TO_XYZ: [[f64; 3]; 3] = [
    [0.41233895, 0.35762064, 0.18051042],
    [0.2126, 0.7152, 0.0722],
    [0.01932141, 0.11916382, 0.95034478],
];

const XYZ_TO_SRGB: [[f64; 3]; 3] = [
    [3.2413774792388685, -1.5376652402851851, -0.49885366846268053],
    [-0.9691452513005321, 1.8758853451067872, 0.04156585616912061],
    [0.05562093689691305, -0.20395524564742123, 1.0571799111220335],
];

const WHITE_POINT_D65: [f64; 3] = [95.047, 100.0, 108.883];

const XYZ_TO_CAM16RGB: [[f64; 3]; 3] = [
    [0.401288, 0.650173, -0.051461],
    [-0.250268, 1.204414, 0.045854],
    [-0.002079, 0.048952, 0.953127],
];

const CAM16RGB_TO_XYZ: [[f64; 3]; 3] = [
    [1.8620678, -1.0112547, 0.14918678],
    [0.38752654, 0.62144744, -0.00897398],
    [-0.0158415, -0.03412294, 1.0499644],
];

#[inline]
fn matrix_mul(v: [f64; 3], m: [[f64; 3]; 3]) -> [f64; 3] {
    [
        v[0] * m[0][0] + v[1] * m[0][1] + v[2] * m[0][2],
        v[0] * m[1][0] + v[1] * m[1][1] + v[2] * m[1][2],
        v[0] * m[2][0] + v[1] * m[2][1] + v[2] * m[2][2],
    ]
}

#[inline]
fn linearized(rgb_component: u8) -> f64 {
    let normalized = (rgb_component as f64) / 255.0;
    if normalized <= 0.040449936 {
        (normalized / 12.92) * 100.0
    } else {
        ((normalized + 0.055) / 1.055).powf(2.4) * 100.0
    }
}

#[inline]
fn delinearized(rgb_component: f64) -> u8 {
    let normalized = rgb_component / 100.0;
    let delin = if normalized <= 0.0031308 {
        normalized * 12.92
    } else {
        1.055 * normalized.powf(1.0 / 2.4) - 0.055
    };
    (delin * 255.0).round().clamp(0.0, 255.0) as u8
}

#[inline]
fn lab_f(t: f64) -> f64 {
    let e = 216.0 / 24389.0;
    let kappa = 24389.0 / 27.0;
    if t > e {
        t.cbrt()
    } else {
        (kappa * t + 16.0) / 116.0
    }
}

#[inline]
fn lab_inv_f(ft: f64) -> f64 {
    let e = 216.0 / 24389.0;
    let kappa = 24389.0 / 27.0;
    let ft3 = ft * ft * ft;
    if ft3 > e {
        ft3
    } else {
        (116.0 * ft - 16.0) / kappa
    }
}

#[inline]
fn y_from_lstar(lstar: f64) -> f64 {
    100.0 * lab_inv_f((lstar + 16.0) / 116.0)
}

#[inline]
fn lstar_from_y(y: f64) -> f64 {
    lab_f(y / 100.0) * 116.0 - 16.0
}

#[inline]
fn lerp(a: f64, b: f64, t: f64) -> f64 {
    (1.0 - t) * a + t * b
}

#[inline]
pub fn sanitize_degrees(deg: f64) -> f64 {
    let mut d = deg % 360.0;
    if d < 0.0 {
        d += 360.0;
    }
    if d == 360.0 {
        0.0
    } else {
        d
    }
}

#[inline]
fn signum(x: f64) -> f64 {
    if x > 0.0 {
        1.0
    } else if x < 0.0 {
        -1.0
    } else {
        0.0
    }
}

struct ViewingConditions {
    n: f64,
    aw: f64,
    nbb: f64,
    ncb: f64,
    c: f64,
    nc: f64,
    rgb_d: [f64; 3],
    fl: f64,
    z: f64,
}

static VC: LazyLock<ViewingConditions> = LazyLock::new(|| {
    let white_point = WHITE_POINT_D65;
    let adapting_luminance = ((200.0 / std::f64::consts::PI) * y_from_lstar(50.0)) / 100.0;
    let background_lstar = 50.0;
    let surround = 2.0;
    let f = 0.8 + surround / 10.0;
    let c = lerp(0.59, 0.69, (f - 0.9) * 10.0);
    let nc = f;
    let rgb_w = matrix_mul(white_point, XYZ_TO_CAM16RGB);
    let d = (f * (1.0 - (1.0 / 3.6) * ((-adapting_luminance - 42.0) / 92.0).exp())).clamp(0.0, 1.0);
    let rgb_d = [
        d * (100.0 / rgb_w[0]) + 1.0 - d,
        d * (100.0 / rgb_w[1]) + 1.0 - d,
        d * (100.0 / rgb_w[2]) + 1.0 - d,
    ];
    let k = 1.0 / (5.0 * adapting_luminance + 1.0);
    let k4 = k * k * k * k;
    let k4f = 1.0 - k4;
    let fl = k4 * adapting_luminance + 0.1 * k4f * k4f * (5.0 * adapting_luminance).cbrt();
    let n = y_from_lstar(background_lstar) / white_point[1];
    let z = 1.48 + n.sqrt();
    let nbb = 0.725 / n.powf(0.2);
    let ncb = nbb;
    let mut rgb_a = [0.0; 3];
    for i in 0..3 {
        let af = ((fl * rgb_d[i] * rgb_w[i]) / 100.0).powf(0.42);
        rgb_a[i] = (400.0 * af) / (af + 27.13);
    }
    let aw = (2.0 * rgb_a[0] + rgb_a[1] + 0.05 * rgb_a[2]) * nbb;
    ViewingConditions {
        n,
        aw,
        nbb,
        ncb,
        c,
        nc,
        rgb_d,
        fl,
        z,
    }
});

pub fn hex_to_rgb(hex: &str) -> Result<Rgb, String> {
    let clean = hex.trim().strip_prefix('#').unwrap_or(hex.trim());
    if clean.len() != 6 || !clean.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err(format!("Invalid 6-digit hex color: \"{hex}\""));
    }
    let r = u8::from_str_radix(&clean[0..2], 16).map_err(|e| e.to_string())?;
    let g = u8::from_str_radix(&clean[2..4], 16).map_err(|e| e.to_string())?;
    let b = u8::from_str_radix(&clean[4..6], 16).map_err(|e| e.to_string())?;
    Ok([r, g, b])
}

pub fn rgb_to_hex(rgb: Rgb) -> String {
    format!("#{:02x}{:02x}{:02x}", rgb[0], rgb[1], rgb[2])
}

pub fn rgb_to_hex_alpha(rgb: Rgb, alpha: f64) -> String {
    let a = (alpha * 255.0).round().clamp(0.0, 255.0) as u8;
    format!("#{:02x}{:02x}{:02x}{:02x}", rgb[0], rgb[1], rgb[2], a)
}

pub fn rgb_to_rgba_string(rgb: Rgb, alpha: f64) -> String {
    let clamped = alpha.clamp(0.0, 1.0);
    let rounded = (clamped * 1000.0).round() / 1000.0;
    format!("rgba({}, {}, {}, {})", rgb[0], rgb[1], rgb[2], rounded)
}

pub fn rgb_to_u32(rgb: Rgb) -> u32 {
    ((rgb[0] as u32) << 16) | ((rgb[1] as u32) << 8) | (rgb[2] as u32)
}

pub fn rgba_to_u32(rgb: Rgb, alpha: f64) -> u32 {
    let a = (alpha * 255.0).round().clamp(0.0, 255.0) as u32;
    ((rgb[0] as u32) << 24) | ((rgb[1] as u32) << 16) | ((rgb[2] as u32) << 8) | a
}

pub fn hex_to_u32(hex: &str) -> Option<u32> {
    let clean = hex.trim().strip_prefix('#').unwrap_or(hex.trim());
    if clean.len() == 6 {
        u32::from_str_radix(clean, 16).ok()
    } else if clean.len() == 8 {
        u32::from_str_radix(clean, 16).ok()
    } else {
        None
    }
}

pub fn alpha_blend(fg: Rgb, alpha: f64, bg: Rgb) -> Rgb {
    let a = alpha.clamp(0.0, 1.0);
    let r = (fg[0] as f64 * a + bg[0] as f64 * (1.0 - a)).round().clamp(0.0, 255.0) as u8;
    let g = (fg[1] as f64 * a + bg[1] as f64 * (1.0 - a)).round().clamp(0.0, 255.0) as u8;
    let b = (fg[2] as f64 * a + bg[2] as f64 * (1.0 - a)).round().clamp(0.0, 255.0) as u8;
    [r, g, b]
}

/// Chromium crbug.com/1457314: if seed is #000000, substitute #010101 so libmonet
/// produces neutral blue rather than pink.
pub fn normalize_seed_color(hex: &str) -> Result<String, String> {
    let rgb = hex_to_rgb(hex)?;
    if rgb == [0, 0, 0] {
        Ok("#010101".to_string())
    } else {
        Ok(rgb_to_hex(rgb))
    }
}

pub fn rgb_to_hsv_hue(rgb: Rgb) -> f64 {
    let r = rgb[0] as f64 / 255.0;
    let g = rgb[1] as f64 / 255.0;
    let b = rgb[2] as f64 / 255.0;
    let max = r.max(g).max(b);
    let min = r.min(g).min(b);
    let delta = max - min;
    if delta == 0.0 {
        return 0.0;
    }
    let h = if (max - r).abs() < f64::EPSILON {
        ((g - b) / delta) % 6.0
    } else if (max - g).abs() < f64::EPSILON {
        (b - r) / delta + 2.0
    } else {
        (r - g) / delta + 4.0
    };
    sanitize_degrees(h * 60.0)
}

pub fn rgb_to_hct(rgb: Rgb) -> HctColor {
    let vc = &*VC;
    let rl = linearized(rgb[0]);
    let gl = linearized(rgb[1]);
    let bl = linearized(rgb[2]);
    let [x, y, z] = matrix_mul([rl, gl, bl], SRGB_TO_XYZ);
    let [rt, gt, bt] = matrix_mul([x, y, z], XYZ_TO_CAM16RGB);
    let rd = vc.rgb_d[0] * rt;
    let gd = vc.rgb_d[1] * gt;
    let bd = vc.rgb_d[2] * bt;
    let raf = ((vc.fl * rd.abs()) / 100.0).powf(0.42);
    let gaf = ((vc.fl * gd.abs()) / 100.0).powf(0.42);
    let baf = ((vc.fl * bd.abs()) / 100.0).powf(0.42);
    let ra = signum(rd) * ((400.0 * raf) / (raf + 27.13));
    let ga = signum(gd) * ((400.0 * gaf) / (gaf + 27.13));
    let ba = signum(bd) * ((400.0 * baf) / (baf + 27.13));
    let a = (11.0 * ra - 12.0 * ga + ba) / 11.0;
    let bc = (ra + ga - 2.0 * ba) / 9.0;
    let u = (20.0 * ra + 20.0 * ga + 21.0 * ba) / 20.0;
    let p2 = (40.0 * ra + 20.0 * ga + ba) / 20.0;
    let hue = sanitize_degrees(bc.atan2(a) * 180.0 / std::f64::consts::PI);
    let ac = p2 * vc.nbb;
    let j = if ac <= 0.0 {
        0.0
    } else {
        100.0 * (ac / vc.aw).powf(vc.c * vc.z)
    };
    let hue_prime = if hue < 20.14 { hue + 360.0 } else { hue };
    let e_hue = 0.25 * ((hue_prime * std::f64::consts::PI / 180.0 + 2.0).cos() + 3.8);
    let p1 = (50000.0 / 13.0) * e_hue * vc.nc * vc.ncb;
    let t = (p1 * a.hypot(bc)) / (u + 0.305);
    let alpha = if t <= 0.0 {
        0.0
    } else {
        t.powf(0.9) * (1.64 - 0.29_f64.powf(vc.n)).powf(0.73)
    };
    let chroma = alpha * (j / 100.0).sqrt();
    let tone = lstar_from_y(y);
    HctColor { hue, chroma, tone }
}

fn cam16_jch_to_rgb_linear(j: f64, chroma: f64, hue: f64) -> Option<[f64; 4]> {
    let vc = &*VC;
    let alpha = if chroma == 0.0 || j == 0.0 {
        0.0
    } else {
        chroma / (j / 100.0).sqrt()
    };
    let t = if alpha > 0.0 {
        (alpha / (1.64 - 0.29_f64.powf(vc.n)).powf(0.73)).powf(1.0 / 0.9)
    } else {
        0.0
    };
    let h_rad = hue * std::f64::consts::PI / 180.0;
    let e_hue = 0.25 * ((h_rad + 2.0).cos() + 3.8);
    let ac = vc.aw * (j / 100.0).powf(1.0 / vc.c / vc.z);
    let p1 = e_hue * (50000.0 / 13.0) * vc.nc * vc.ncb;
    let p2 = ac / vc.nbb;
    let h_sin = h_rad.sin();
    let h_cos = h_rad.cos();
    let gamma = (23.0 * (p2 + 0.305) * t) / (23.0 * p1 + 11.0 * t * h_cos + 108.0 * t * h_sin);
    let a = gamma * h_cos;
    let b = gamma * h_sin;
    let ra = (460.0 * p2 + 451.0 * a + 288.0 * b) / 1403.0;
    let ga = (460.0 * p2 - 891.0 * a - 261.0 * b) / 1403.0;
    let ba = (460.0 * p2 - 220.0 * a - 6300.0 * b) / 1403.0;

    let inv_adapt = |val: f64, rd: f64| -> Option<f64> {
        if val.abs() >= 399.999 {
            return None;
        }
        let base = (27.13 * val.abs()) / (400.0 - val.abs());
        Some((signum(val) * (100.0 / vc.fl) * base.powf(1.0 / 0.42)) / rd)
    };

    let rf = inv_adapt(ra, vc.rgb_d[0])?;
    let gf = inv_adapt(ga, vc.rgb_d[1])?;
    let bf = inv_adapt(ba, vc.rgb_d[2])?;
    let [x, y, z] = matrix_mul([rf, gf, bf], CAM16RGB_TO_XYZ);
    let [rl, gl, bl] = matrix_mul([x, y, z], XYZ_TO_SRGB);
    Some([rl, gl, bl, y])
}

pub fn hct_to_rgb(hue: f64, chroma: f64, tone: f64) -> Rgb {
    if tone <= 0.0001 {
        return [0, 0, 0];
    }
    if tone >= 99.9999 {
        return [255, 255, 255];
    }

    let target_y = y_from_lstar(tone);

    let in_gamut = |res: Option<[f64; 4]>| -> bool {
        let Some([rl, gl, bl, _]) = res else {
            return false;
        };
        let eps = -1e-4;
        rl >= eps
            && rl <= 100.0 + 1e-4
            && gl >= eps
            && gl <= 100.0 + 1e-4
            && bl >= eps
            && bl <= 100.0 + 1e-4
    };

    let find_j_for_chroma = |c: f64| -> Option<[f64; 4]> {
        let mut low = 0.0;
        let mut high = 100.0;
        let mut best: Option<[f64; 4]> = None;
        for _ in 0..55 {
            let mid = (low + high) / 2.0;
            let Some(res) = cam16_jch_to_rgb_linear(mid, c, hue) else {
                high = mid;
                continue;
            };
            if res[3] < target_y {
                low = mid;
            } else {
                high = mid;
            }
            best = Some(res);
        }
        let best = best?;
        if (best[3] - target_y).abs() > 0.05 {
            return None;
        }
        Some(best)
    };

    let mut res = find_j_for_chroma(chroma);
    if !in_gamut(res) {
        let mut c_low = 0.0;
        let mut c_high = chroma;
        res = find_j_for_chroma(0.0);
        for _ in 0..55 {
            let c_mid = (c_low + c_high) / 2.0;
            let r2 = find_j_for_chroma(c_mid);
            if in_gamut(r2) {
                c_low = c_mid;
                res = r2;
            } else {
                c_high = c_mid;
            }
        }
    }

    let Some(res) = res else {
        return [128, 128, 128];
    };
    [delinearized(res[0]), delinearized(res[1]), delinearized(res[2])]
}

#[derive(Debug, Clone)]
pub struct TonalPalette {
    pub hue: f64,
    pub chroma: f64,
    cache: HashMap<u8, Rgb>,
}

impl TonalPalette {
    pub fn new(hue: f64, chroma: f64) -> Self {
        Self {
            hue: sanitize_degrees(hue),
            chroma: chroma.max(0.0),
            cache: HashMap::new(),
        }
    }

    pub fn tone_rgb(&mut self, tone: u8) -> Rgb {
        if let Some(&rgb) = self.cache.get(&tone) {
            return rgb;
        }
        let rgb = hct_to_rgb(self.hue, self.chroma, tone as f64);
        self.cache.insert(tone, rgb);
        rgb
    }

    pub fn tone_hex(&mut self, tone: u8) -> String {
        rgb_to_hex(self.tone_rgb(tone))
    }
}

fn get_rotated_hue(source_hue: f64, table: &[(f64, f64)]) -> f64 {
    for &(limit, delta) in table {
        if limit >= source_hue {
            return sanitize_degrees(source_hue + delta);
        }
    }
    source_hue
}

fn get_adjusted_chroma(source_hue: f64, table: &[(f64, f64)]) -> f64 {
    for &(limit, chroma) in table {
        if limit >= source_hue {
            return chroma;
        }
    }
    table[0].1
}

const VIBRANT_SECONDARY_ROTATIONS: [(f64, f64); 9] = [
    (0.0, 18.0),
    (41.0, 15.0),
    (61.0, 10.0),
    (101.0, 12.0),
    (131.0, 15.0),
    (181.0, 18.0),
    (251.0, 15.0),
    (301.0, 12.0),
    (360.0, 12.0),
];

const VIBRANT_TERTIARY_ROTATIONS: [(f64, f64); 9] = [
    (0.0, 35.0),
    (41.0, 30.0),
    (61.0, 20.0),
    (101.0, 25.0),
    (131.0, 30.0),
    (181.0, 35.0),
    (251.0, 30.0),
    (301.0, 25.0),
    (360.0, 25.0),
];

const NEUTRAL_PRIMARY_CHROMA: [(f64, f64); 4] = [
    (0.0, 12.0),
    (260.0, 12.0),
    (315.0, 20.0),
    (360.0, 12.0),
];

const EXPRESSIVE_SECONDARY_ROTATIONS: [(f64, f64); 9] = [
    (0.0, 45.0),
    (21.0, 95.0),
    (51.0, 45.0),
    (121.0, 20.0),
    (151.0, 45.0),
    (191.0, 90.0),
    (271.0, 45.0),
    (321.0, 45.0),
    (360.0, 45.0),
];

const EXPRESSIVE_TERTIARY_ROTATIONS: [(f64, f64); 9] = [
    (0.0, 120.0),
    (21.0, 120.0),
    (51.0, 20.0),
    (121.0, 45.0),
    (151.0, 20.0),
    (191.0, 15.0),
    (271.0, 20.0),
    (321.0, 120.0),
    (360.0, 120.0),
];

#[derive(Debug, Clone)]
pub struct CoreTonalPalettes {
    pub primary: TonalPalette,
    pub secondary: TonalPalette,
    pub tertiary: TonalPalette,
    pub neutral: TonalPalette,
    pub neutralvariant: TonalPalette,
    pub error: TonalPalette,
}

/// Material Color Utilities 2026 CMF error hue table (`SchemeCmf.getErrorHue`).
fn get_cmf_error_hue(primary_hue: f64, tertiary_hue: f64) -> f64 {
    if primary_hue <= 8.0 {
        if tertiary_hue <= 24.0 { 28.0 } else if tertiary_hue <= 32.0 { 16.0 } else { 20.0 }
    } else if primary_hue <= 16.0 {
        if tertiary_hue <= 24.0 { 32.0 } else if tertiary_hue <= 32.0 { 20.0 } else { 24.0 }
    } else if primary_hue <= 20.0 {
        if tertiary_hue <= 28.0 { 32.0 } else if tertiary_hue <= 32.0 { 24.0 } else { 28.0 }
    } else if primary_hue <= 28.0 {
        if tertiary_hue <= 24.0 { 32.0 } else { 16.0 }
    } else if primary_hue <= 32.0 {
        if tertiary_hue <= 20.0 { 24.0 } else if tertiary_hue <= 28.0 { 16.0 } else { 20.0 }
    } else if primary_hue <= 40.0 {
        if tertiary_hue > 20.0 && tertiary_hue <= 28.0 { 16.0 } else { 24.0 }
    } else if primary_hue <= 152.0 {
        if tertiary_hue > 24.0 && tertiary_hue <= 36.0 { 20.0 } else { 32.0 }
    } else if primary_hue <= 272.0 {
        if tertiary_hue > 20.0 && tertiary_hue <= 28.0 { 16.0 } else { 24.0 }
    } else if tertiary_hue > 12.0 && tertiary_hue <= 28.0 {
        32.0
    } else {
        16.0
    }
}

/// Exact implementation of Chromium `ui::GeneratePalette` (`ui/color/dynamic_color/palette_factory.cc`),
/// extended with Material 3 Expressive (`2025`) and Material Color Spec 2026 CMF (`2026`).
pub fn generate_core_palettes(
    seed_hex: &str,
    scheme: ColorScheme,
    spec_version: ColorSpecVersion,
) -> Result<CoreTonalPalettes, String> {
    let effective_seed = normalize_seed_color(seed_hex)?;
    let seed_hct = rgb_to_hct(hex_to_rgb(&effective_seed)?);
    let hue = seed_hct.hue;
    let seed_chroma = seed_hct.chroma;
    let error = TonalPalette::new(25.0, 84.0);

    if matches!(spec_version, ColorSpecVersion::Spec2026) {
        let err_chroma = seed_chroma.max(50.0);
        return Ok(match scheme {
            ColorScheme::TonalSpot => {
                let tertiary_hue = sanitize_degrees(hue + 60.0);
                CoreTonalPalettes {
                    primary: TonalPalette::new(hue, seed_chroma),
                    secondary: TonalPalette::new(hue, seed_chroma * 0.5),
                    tertiary: TonalPalette::new(tertiary_hue, seed_chroma * 0.75),
                    neutral: TonalPalette::new(hue, seed_chroma * 0.2),
                    neutralvariant: TonalPalette::new(hue, seed_chroma * 0.34),
                    error: TonalPalette::new(get_cmf_error_hue(hue, tertiary_hue), err_chroma),
                }
            }
            ColorScheme::Vibrant => {
                let secondary_hue = get_rotated_hue(hue, &VIBRANT_SECONDARY_ROTATIONS);
                let tertiary_hue = get_rotated_hue(hue, &VIBRANT_TERTIARY_ROTATIONS);
                CoreTonalPalettes {
                    primary: TonalPalette::new(hue, 200.0),
                    secondary: TonalPalette::new(secondary_hue, (seed_chroma * 0.65).max(36.0)),
                    tertiary: TonalPalette::new(tertiary_hue, (seed_chroma * 0.85).max(44.0)),
                    neutral: TonalPalette::new(hue, (seed_chroma * 0.22).max(10.0).min(18.0)),
                    neutralvariant: TonalPalette::new(hue, (seed_chroma * 0.34).max(16.0).min(28.0)),
                    error: TonalPalette::new(get_cmf_error_hue(hue, tertiary_hue), err_chroma),
                }
            }
            ColorScheme::Neutral | ColorScheme::Static => {
                let base_neutral = get_adjusted_chroma(hue, &NEUTRAL_PRIMARY_CHROMA);
                CoreTonalPalettes {
                    primary: TonalPalette::new(hue, (base_neutral + 4.0).max(seed_chroma * 0.35)),
                    secondary: TonalPalette::new(hue, (seed_chroma * 0.22).max(10.0)),
                    tertiary: TonalPalette::new(hue, (seed_chroma * 0.35).max(20.0)),
                    neutral: TonalPalette::new(hue, (seed_chroma * 0.1).max(4.0).min(8.0)),
                    neutralvariant: TonalPalette::new(hue, (seed_chroma * 0.17).max(6.0).min(12.0)),
                    error: TonalPalette::new(get_cmf_error_hue(hue, hue), err_chroma),
                }
            }
            ColorScheme::Expressive => {
                let primary_hue = sanitize_degrees(hue - 90.0);
                let secondary_hue = get_rotated_hue(hue, &EXPRESSIVE_SECONDARY_ROTATIONS);
                let tertiary_hue = get_rotated_hue(hue, &EXPRESSIVE_TERTIARY_ROTATIONS);
                CoreTonalPalettes {
                    primary: TonalPalette::new(primary_hue, seed_chroma.max(52.0)),
                    secondary: TonalPalette::new(secondary_hue, (seed_chroma * 0.65).max(36.0)),
                    tertiary: TonalPalette::new(tertiary_hue, (seed_chroma * 0.85).max(44.0)),
                    neutral: TonalPalette::new(hue, (seed_chroma * 0.22).max(10.0).min(18.0)),
                    neutralvariant: TonalPalette::new(hue, (seed_chroma * 0.34).max(16.0).min(28.0)),
                    error: TonalPalette::new(get_cmf_error_hue(primary_hue, tertiary_hue), err_chroma),
                }
            }
        });
    }

    let expressive_2025 = matches!(spec_version, ColorSpecVersion::Spec2025);

    Ok(match scheme {
        ColorScheme::TonalSpot => CoreTonalPalettes {
            primary: TonalPalette::new(hue, if expressive_2025 { 48.0 } else { 40.0 }),
            secondary: TonalPalette::new(hue, if expressive_2025 { 20.0 } else { 16.0 }),
            tertiary: TonalPalette::new(
                sanitize_degrees(hue + 60.0),
                if expressive_2025 { 30.0 } else { 24.0 },
            ),
            neutral: TonalPalette::new(hue, if expressive_2025 { 8.0 } else { 6.0 }),
            neutralvariant: TonalPalette::new(hue, if expressive_2025 { 12.0 } else { 8.0 }),
            error,
        },
        ColorScheme::Vibrant => CoreTonalPalettes {
            primary: TonalPalette::new(hue, 200.0),
            secondary: TonalPalette::new(
                get_rotated_hue(hue, &VIBRANT_SECONDARY_ROTATIONS),
                if expressive_2025 { 32.0 } else { 24.0 },
            ),
            tertiary: TonalPalette::new(
                get_rotated_hue(hue, &VIBRANT_TERTIARY_ROTATIONS),
                if expressive_2025 { 40.0 } else { 32.0 },
            ),
            neutral: TonalPalette::new(hue, if expressive_2025 { 12.0 } else { 8.0 }),
            neutralvariant: TonalPalette::new(hue, if expressive_2025 { 16.0 } else { 12.0 }),
            error,
        },
        ColorScheme::Neutral | ColorScheme::Static => {
            let base_neutral = get_adjusted_chroma(hue, &NEUTRAL_PRIMARY_CHROMA);
            CoreTonalPalettes {
                primary: TonalPalette::new(
                    hue,
                    if expressive_2025 {
                        base_neutral + 4.0
                    } else {
                        base_neutral
                    },
                ),
                secondary: TonalPalette::new(hue, if expressive_2025 { 10.0 } else { 8.0 }),
                tertiary: TonalPalette::new(hue, if expressive_2025 { 20.0 } else { 16.0 }),
                neutral: TonalPalette::new(hue, if expressive_2025 { 4.0 } else { 2.0 }),
                neutralvariant: TonalPalette::new(hue, if expressive_2025 { 4.0 } else { 2.0 }),
                error,
            }
        }
        ColorScheme::Expressive => CoreTonalPalettes {
            primary: TonalPalette::new(
                sanitize_degrees(hue - 90.0),
                if expressive_2025 { 48.0 } else { 40.0 },
            ),
            secondary: TonalPalette::new(
                get_rotated_hue(hue, &EXPRESSIVE_SECONDARY_ROTATIONS),
                if expressive_2025 { 32.0 } else { 24.0 },
            ),
            tertiary: TonalPalette::new(
                get_rotated_hue(hue, &EXPRESSIVE_TERTIARY_ROTATIONS),
                if expressive_2025 { 40.0 } else { 32.0 },
            ),
            neutral: TonalPalette::new(hue, if expressive_2025 { 12.0 } else { 8.0 }),
            neutralvariant: TonalPalette::new(hue, if expressive_2025 { 16.0 } else { 12.0 }),
            error,
        },
    })
}

#[derive(Debug, Clone)]
pub struct HarmonizedTonalPalettes {
    pub red: TonalPalette,
    pub green: TonalPalette,
    pub yellow: TonalPalette,
    pub blue: TonalPalette,
}

struct HarmonizedSector {
    max_angle: f64,
    red: &'static str,
    green: &'static str,
    yellow: &'static str,
    blue: &'static str,
}

const HARMONIZED_SECTORS: [HarmonizedSector; 4] = [
    HarmonizedSector {
        max_angle: 49.0,
        red: "#f95c45",
        green: "#5ba22f",
        yellow: "#ef9800",
        blue: "#3f5aa9",
    },
    HarmonizedSector {
        max_angle: 159.0,
        red: "#ea7135",
        green: "#4fa834",
        yellow: "#fbbc04",
        blue: "#00829d",
    },
    HarmonizedSector {
        max_angle: 219.0,
        red: "#ea6235",
        green: "#34a866",
        yellow: "#fbc104",
        blue: "#00829d",
    },
    HarmonizedSector {
        max_angle: 360.0,
        red: "#ea3553",
        green: "#34a87a",
        yellow: "#fba904",
        blue: "#3f5aa9",
    },
];

/// Exact implementation of `ash/style/harmonized_colors.cc` (4 HSV hue sectors).
/// When `harmonize_status` is false, pins to default Google Blue sector (index 2).
pub fn generate_harmonized_palettes(
    seed_hex: &str,
    harmonize_status: bool,
) -> Result<HarmonizedTonalPalettes, String> {
    let effective_seed = normalize_seed_color(seed_hex)?;
    let hsv_deg = rgb_to_hsv_hue(hex_to_rgb(&effective_seed)?).round();
    let sector = if harmonize_status {
        HARMONIZED_SECTORS
            .iter()
            .find(|s| hsv_deg <= s.max_angle)
            .unwrap_or(&HARMONIZED_SECTORS[3])
    } else {
        &HARMONIZED_SECTORS[2]
    };

    let make_from_hex = |hx: &str| -> Result<TonalPalette, String> {
        let hct = rgb_to_hct(hex_to_rgb(hx)?);
        Ok(TonalPalette::new(hct.hue, hct.chroma))
    };

    Ok(HarmonizedTonalPalettes {
        red: make_from_hex(sector.red)?,
        green: make_from_hex(sector.green)?,
        yellow: make_from_hex(sector.yellow)?,
        blue: make_from_hex(sector.blue)?,
    })
}

#[derive(Debug, Clone)]
pub struct SparkleTonalPalettes {
    pub analog: TonalPalette,
    pub muted: TonalPalette,
    pub complement: TonalPalette,
}

/// Exact implementation of `ash/style/sparkle_colors.cc`.
pub fn generate_sparkle_palettes(seed_hex: &str) -> Result<SparkleTonalPalettes, String> {
    let effective_seed = normalize_seed_color(seed_hex)?;
    let hue = rgb_to_hct(hex_to_rgb(&effective_seed)?).hue;
    if hue > 49.0 && hue < 121.0 {
        Ok(SparkleTonalPalettes {
            analog: TonalPalette::new(283.0, 60.0),
            muted: TonalPalette::new(273.0, 35.0),
            complement: TonalPalette::new(170.0, 30.0),
        })
    } else {
        Ok(SparkleTonalPalettes {
            analog: TonalPalette::new(303.0, 60.0),
            muted: TonalPalette::new(293.0, 35.0),
            complement: TonalPalette::new(150.0, 30.0),
        })
    }
}

pub fn relative_luminance(rgb: Rgb) -> f64 {
    let channel = |c: u8| -> f64 {
        let s = (c as f64) / 255.0;
        if s <= 0.03928 {
            s / 12.92
        } else {
            ((s + 0.055) / 1.055).powf(2.4)
        }
    };
    0.2126 * channel(rgb[0]) + 0.7152 * channel(rgb[1]) + 0.0722 * channel(rgb[2])
}

pub fn contrast_ratio(hex_a: &str, hex_b: &str) -> Result<f64, String> {
    let l1 = relative_luminance(hex_to_rgb(hex_a)?);
    let l2 = relative_luminance(hex_to_rgb(hex_b)?);
    let lighter = l1.max(l2);
    let darker = l1.min(l2);
    let ratio = (lighter + 0.05) / (darker + 0.05);
    Ok((ratio * 100.0).round() / 100.0)
}

pub fn wcag_check(fg_hex: &str, bg_hex: &str) -> Result<WcagContrastCheck, String> {
    let ratio = contrast_ratio(fg_hex, bg_hex)?;
    Ok(WcagContrastCheck {
        ratio,
        aa: ratio >= 4.5,
        aaa: ratio >= 7.0,
        aa_large: ratio >= 3.0,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn black_seed_normalizes_to_010101() {
        assert_eq!(normalize_seed_color("#000000").unwrap(), "#010101");
        assert_eq!(normalize_seed_color("#669DF6").unwrap(), "#669df6");
        let hct = rgb_to_hct(hex_to_rgb(&normalize_seed_color("#000000").unwrap()).unwrap());
        // Neutral blue rather than pink (~260-290 deg)
        assert!(hct.hue > 200.0 && hct.hue < 300.0, "hue was {}", hct.hue);
    }

    #[test]
    fn seed_669df6_hct_and_hsv_match_spec() {
        let rgb = hex_to_rgb("#669df6").unwrap();
        let hct = rgb_to_hct(rgb);
        let hsv = rgb_to_hsv_hue(rgb);
        assert!((hct.hue - 263.17).abs() < 0.1, "hct hue = {}", hct.hue);
        assert!((hct.chroma - 53.28).abs() < 0.1, "hct chroma = {}", hct.chroma);
        assert!((hct.tone - 64.64).abs() < 0.1, "hct tone = {}", hct.tone);
        assert!((hsv - 217.0).abs() < 1.0, "hsv hue = {}", hsv);
    }

    #[test]
    fn tonal_spot_669df6_reference_tones_match_spec() {
        let mut core = generate_core_palettes("#669df6", ColorScheme::TonalSpot, ColorSpecVersion::Spec2021).unwrap();
        assert_eq!(core.primary.tone_hex(10), "#001b3e");
        assert_eq!(core.primary.tone_hex(20), "#002f64");
        assert_eq!(core.primary.tone_hex(30), "#1f467e");
        assert_eq!(core.primary.tone_hex(40), "#3b5e98");
        assert_eq!(core.primary.tone_hex(80), "#aac7ff");
        assert_eq!(core.primary.tone_hex(90), "#d6e3ff");
        assert_eq!(core.secondary.tone_hex(12), "#172030");
        assert_eq!(core.secondary.tone_hex(90), "#dae2f9");
        assert_eq!(core.tertiary.tone_hex(40), "#705575");
        assert_eq!(core.neutral.tone_hex(8), "#15181c");
        assert_eq!(core.neutral.tone_hex(10), "#191c20");
        assert_eq!(core.neutral.tone_hex(25), "#393b41");
        assert_eq!(core.neutral.tone_hex(90), "#e2e2e9");
        assert_eq!(core.neutral.tone_hex(99), "#fdfbff");
        assert_eq!(core.neutralvariant.tone_hex(30), "#44474e");
        assert_eq!(core.neutralvariant.tone_hex(90), "#e0e2ec");
        assert_eq!(core.error.tone_hex(40), "#ba1a1a");
    }

    #[test]
    fn all_five_schemes_match_spec_swatches_for_669df6() {
        let mut vibrant = generate_core_palettes("#669df6", ColorScheme::Vibrant, ColorSpecVersion::Spec2021).unwrap();
        assert_eq!(vibrant.primary.tone_hex(40), "#005db9");
        assert_eq!(vibrant.primary.tone_hex(80), "#aac7ff");
        assert_eq!(vibrant.tertiary.tone_hex(40), "#5b598a");

        let mut neutral = generate_core_palettes("#669df6", ColorScheme::Neutral, ColorSpecVersion::Spec2021).unwrap();
        assert_eq!(neutral.primary.tone_hex(40), "#525f77");
        assert_eq!(neutral.primary.tone_hex(80), "#bac7e3");
        assert_eq!(neutral.tertiary.tone_hex(40), "#565f71");

        let mut static_s = generate_core_palettes("#669df6", ColorScheme::Static, ColorSpecVersion::Spec2021).unwrap();
        assert_eq!(static_s.primary.tone_hex(40), "#525f77");
        assert_eq!(static_s.primary.tone_hex(80), "#bac7e3");

        let mut expressive = generate_core_palettes("#669df6", ColorScheme::Expressive, ColorSpecVersion::Spec2021).unwrap();
        assert_eq!(expressive.primary.tone_hex(40), "#006b54");
        assert_eq!(expressive.primary.tone_hex(80), "#7dd7b9");
        assert_eq!(expressive.tertiary.tone_hex(40), "#575a8b");

        let mut tonal_2025 = generate_core_palettes("#669df6", ColorScheme::TonalSpot, ColorSpecVersion::Spec2025).unwrap();
        assert_ne!(tonal_2025.primary.tone_hex(40), "#3b5e98");

        let mut tonal_2026 = generate_core_palettes("#669df6", ColorScheme::TonalSpot, ColorSpecVersion::Spec2026).unwrap();
        assert_ne!(tonal_2026.primary.tone_hex(40), tonal_2025.primary.tone_hex(40));
        assert_ne!(tonal_2026.neutral.tone_hex(4), tonal_2025.neutral.tone_hex(6));
    }

    #[test]
    fn harmonized_and_sparkle_palettes_match_spec() {
        let mut harm = generate_harmonized_palettes("#669df6", true).unwrap();
        assert_eq!(harm.green.tone_hex(50), "#00894c");
        assert_eq!(harm.green.tone_hex(80), "#6ddc94");
        assert_eq!(harm.yellow.tone_hex(80), "#f7be00");
        assert_eq!(harm.red.tone_hex(50), "#cd4d22");
        assert_eq!(harm.red.tone_hex(80), "#ffb59e");
        assert_eq!(harm.blue.tone_hex(50), "#00829d");
        assert_eq!(harm.blue.tone_hex(80), "#75d3f0");

        let mut sparkle = generate_sparkle_palettes("#669df6").unwrap();
        assert_eq!(sparkle.analog.tone_hex(40), "#6f46b9");
        assert_eq!(sparkle.muted.tone_hex(40), "#5f578f");
        assert_eq!(sparkle.complement.tone_hex(40), "#406743");
    }

    #[test]
    fn alpha_blend_and_wcag_work_accurately() {
        // surface3 Light: blend(primary40 @ 11%, neutral99) -> #e8eaf4
        let p40 = hex_to_rgb("#3b5e98").unwrap();
        let n99 = hex_to_rgb("#fdfbff").unwrap();
        assert_eq!(rgb_to_hex(alpha_blend(p40, 0.11, n99)), "#e8eaf4");

        // black vs white = 21.0
        let check = wcag_check("#000000", "#ffffff").unwrap();
        assert_eq!(check.ratio, 21.0);
        assert!(check.aa && check.aaa && check.aa_large);
    }
}
