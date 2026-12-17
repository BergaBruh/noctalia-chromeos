use crate::apply::{
    ApplyOptions, CompiledPreview, EngineRunner, read_active_theme, resolve_noctalia_config_dir,
};
use crate::hct::{
    ColorScheme, ColorSpecVersion, hct_to_rgb, hex_to_rgb, normalize_seed_color, rgb_to_hct,
    rgb_to_hex, sanitize_degrees,
};
use crate::theme::{
    ChromeOsTheme, ColorMode, ColorSource, PresetEntry, ResolvedTokens, ShelfDensity,
    ShelfPosition, ShelfStyle, builtin_presets, resolve_tokens,
};
use crate::ui::export::render_code_export;
use crate::ui::inspector::render_tokens_inspector;
use crate::ui::sidebar::render_sidebar;
use crate::ui::stage::render_live_stage;
use crate::ui::theme_chrome::{UI_FONT, WorkbenchChrome, discover_system_fonts};
use crate::ui::toolbar::render_toolbar;
use gpui::{
    ClipboardItem, Context, FocusHandle, KeyDownEvent, Render, Window, div, prelude::*,
};
use std::path::PathBuf;

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct CliOptions {
    pub config_home: Option<PathBuf>,
    pub no_reload: bool,
}

impl CliOptions {
    pub fn parse<I, S>(args: I) -> Self
    where
        I: IntoIterator<Item = S>,
        S: AsRef<str>,
    {
        let mut opts = Self::default();
        let mut iter = args.into_iter().skip(1);
        while let Some(arg) = iter.next() {
            match arg.as_ref() {
                "--config-home" => {
                    if let Some(val) = iter.next() {
                        let trimmed = val.as_ref().trim();
                        if !trimmed.is_empty() {
                            opts.config_home = Some(PathBuf::from(trimmed));
                        }
                    }
                }
                "--no-reload" => {
                    opts.no_reload = true;
                }
                _ => {}
            }
        }
        opts
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StudioView {
    LiveStage,
    Tokens,
    CodeExport,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ExportTab {
    ThemeJson,
    NoctaliaToml,
    NiriKdl,
    PaletteJson,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TokenTab {
    SysTokens,
    PaletteV2,
    Contrast,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StatusKind {
    Neutral,
    Success,
    Warning,
    Error,
}

#[derive(Debug, Clone)]
pub struct StatusBanner {
    pub kind: StatusKind,
    pub message: String,
}

#[derive(Debug, Clone)]
pub struct PreviewNotification {
    pub id: usize,
    pub app: &'static str,
    pub title: &'static str,
    pub body: &'static str,
    pub time: &'static str,
    pub dismissed: bool,
}

fn default_notifications() -> Vec<PreviewNotification> {
    vec![
        PreviewNotification {
            id: 1,
            app: "Files",
            title: "Export complete",
            body: "chromeos-theme.json written to Noctalia config.",
            time: "2m",
            dismissed: false,
        },
        PreviewNotification {
            id: 2,
            app: "System",
            title: "Display profile active",
            body: "sRGB calibrated at 1.0x UI scale.",
            time: "9m",
            dismissed: false,
        },
        PreviewNotification {
            id: 3,
            app: "Network",
            title: "Connected to Studio-5G",
            body: "Link speed 866 Mbps, IPv6 enabled.",
            time: "18m",
            dismissed: false,
        },
    ]
}

pub struct StudioApp {
    pub theme: ChromeOsTheme,
    pub tokens: ResolvedTokens,
    pub presets: Vec<PresetEntry>,
    pub view: StudioView,
    pub token_tab: TokenTab,
    pub export_tab: ExportTab,
    pub export_preview: Option<CompiledPreview>,
    pub export_error: Option<String>,
    pub cli_opts: CliOptions,
    pub status: Option<StatusBanner>,
    pub seed_input: String,
    pub seed_editing: bool,
    pub font_families: Vec<String>,
    pub font_dropdown_open: bool,
    pub focus_handle: FocusHandle,

    // Interactive Live Stage state
    pub qs_open: bool,
    pub date_open: bool,
    pub notif_open: bool,
    pub launcher_open: bool,
    pub wifi_on: bool,
    pub bt_on: bool,
    pub dnd_on: bool,
    pub night_light_on: bool,
    pub battery_saver: bool,
    pub volume_pct: f64,
    pub volume_muted: bool,
    pub brightness_pct: f64,
    pub notifications: Vec<PreviewNotification>,
    pub active_app_idx: usize,
    pub window_focused: bool,
}

impl StudioApp {
    pub fn new(cli_opts: CliOptions, cx: &mut Context<Self>) -> Self {
        let presets = builtin_presets().unwrap_or_default();
        let initial_theme = read_active_theme(cli_opts.config_home.as_deref())
            .ok()
            .flatten()
            .or_else(|| presets.first().map(|p| p.theme.clone()))
            .unwrap_or_default();

        let tokens = resolve_tokens(&initial_theme)
            .unwrap_or_else(|_| resolve_tokens(&ChromeOsTheme::default()).expect("default theme resolves"));
        let seed_input = initial_theme.color.seed_color.clone();

        let config_dir = resolve_noctalia_config_dir(cli_opts.config_home.as_deref());
        let initial_status = Some(StatusBanner {
            kind: StatusKind::Neutral,
            message: format!("Target: {}", config_dir.display()),
        });

        Self {
            theme: initial_theme,
            tokens,
            presets,
            view: StudioView::LiveStage,
            token_tab: TokenTab::SysTokens,
            export_tab: ExportTab::ThemeJson,
            export_preview: None,
            export_error: None,
            cli_opts,
            status: initial_status,
            seed_input,
            seed_editing: false,
            font_families: discover_system_fonts(),
            font_dropdown_open: false,
            focus_handle: cx.focus_handle(),
            qs_open: true,
            date_open: false,
            notif_open: false,
            launcher_open: false,
            wifi_on: true,
            bt_on: true,
            dnd_on: false,
            night_light_on: false,
            battery_saver: false,
            volume_pct: 0.72,
            volume_muted: false,
            brightness_pct: 0.80,
            notifications: default_notifications(),
            active_app_idx: 1,
            window_focused: true,
        }
    }

    pub fn active_preset_label(&self) -> String {
        if let Some(id) = &self.theme.preset {
            if let Some(found) = self.presets.iter().find(|p| p.id == id) {
                return found.label.to_string();
            }
            if id == "custom" {
                return "Custom".to_string();
            }
            return id.clone();
        }
        self.theme
            .name
            .clone()
            .unwrap_or_else(|| "Custom".to_string())
    }

    pub fn recompute_tokens(&mut self) {
        match resolve_tokens(&self.theme) {
            Ok(resolved) => {
                self.tokens = resolved;
                if self.view == StudioView::CodeExport {
                    self.refresh_export_preview();
                } else {
                    self.export_preview = None;
                }
            }
            Err(err) => {
                self.status = Some(StatusBanner {
                    kind: StatusKind::Error,
                    message: err,
                });
            }
        }
    }

    pub fn ensure_export_preview(&mut self) {
        if self.export_preview.is_none() && self.export_error.is_none() {
            self.refresh_export_preview();
        }
    }

    pub fn refresh_export_preview(&mut self) {
        match EngineRunner::discover().and_then(|runner| runner.compile_preview(&self.theme)) {
            Ok(preview) => {
                self.export_preview = Some(preview);
                self.export_error = None;
            }
            Err(err) => {
                self.export_error = Some(err);
            }
        }
    }

    pub fn current_export_content(&self) -> (&'static str, String) {
        match self.export_tab {
            ExportTab::ThemeJson => {
                let json = serde_json::to_string_pretty(&self.theme)
                    .unwrap_or_else(|e| format!("// Failed to serialize theme: {e}"));
                ("chromeos-theme.json", json)
            }
            ExportTab::NoctaliaToml => (
                "90-chromeos.toml",
                self.export_preview
                    .as_ref()
                    .map(|p| p.noctalia_toml.clone())
                    .unwrap_or_else(|| "# Click Refresh to compile 90-chromeos.toml".to_string()),
            ),
            ExportTab::NiriKdl => (
                "chromeos-blur.kdl",
                self.export_preview
                    .as_ref()
                    .map(|p| p.niri_kdl.clone())
                    .unwrap_or_else(|| "// Click Refresh to compile chromeos-blur.kdl".to_string()),
            ),
            ExportTab::PaletteJson => (
                "palette.json",
                self.export_preview
                    .as_ref()
                    .map(|p| p.palette_json.clone())
                    .unwrap_or_else(|| "{\n  \"info\": \"Click Refresh to compile palette.json\"\n}".to_string()),
            ),
        }
    }

    pub fn copy_export_to_clipboard(&mut self, cx: &mut Context<Self>) {
        let (filename, content) = self.current_export_content();
        cx.write_to_clipboard(ClipboardItem::new_string(content));
        self.status = Some(StatusBanner {
            kind: StatusKind::Success,
            message: format!("Copied {filename}"),
        });
        cx.notify();
    }

    fn mark_custom(&mut self) {
        self.theme.preset = Some("custom".to_string());
    }

    pub fn select_preset(&mut self, preset_id: &str, cx: &mut Context<Self>) {
        if let Some(entry) = self.presets.iter().find(|p| p.id == preset_id).cloned() {
            self.theme = entry.theme;
            self.seed_input = self.theme.color.seed_color.clone();
            self.seed_editing = false;
            self.recompute_tokens();
            self.status = Some(StatusBanner {
                kind: StatusKind::Neutral,
                message: format!("Loaded preset {}", entry.label),
            });
            cx.notify();
        }
    }

    pub fn toggle_color_mode(&mut self, cx: &mut Context<Self>) {
        self.theme.color.mode = match self.theme.color.mode {
            ColorMode::Dark | ColorMode::Auto => ColorMode::Light,
            ColorMode::Light => ColorMode::Dark,
        };
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn set_seed_hex(&mut self, hex: &str, cx: &mut Context<Self>) {
        match normalize_seed_color(hex) {
            Ok(norm) => {
                self.theme.color.seed_color = norm.clone();
                self.seed_input = norm;
                self.seed_editing = false;
                self.mark_custom();
                self.recompute_tokens();
                cx.notify();
            }
            Err(err) => {
                self.status = Some(StatusBanner {
                    kind: StatusKind::Warning,
                    message: err,
                });
                cx.notify();
            }
        }
    }

    pub fn adjust_seed_hct(&mut self, dh: f64, dc: f64, dt: f64, cx: &mut Context<Self>) {
        if let Ok(rgb) = hex_to_rgb(&self.theme.color.seed_color) {
            let hct = rgb_to_hct(rgb);
            let next_h = sanitize_degrees(hct.hue + dh);
            let next_c = (hct.chroma + dc).clamp(4.0, 110.0);
            let next_t = (hct.tone + dt).clamp(10.0, 92.0);
            let next_rgb = hct_to_rgb(next_h, next_c, next_t);
            let next_hex = rgb_to_hex(next_rgb);
            self.theme.color.seed_color = next_hex.clone();
            self.seed_input = next_hex;
            self.seed_editing = false;
            self.mark_custom();
            self.recompute_tokens();
            cx.notify();
        }
    }

    pub fn set_scheme(&mut self, scheme: ColorScheme, cx: &mut Context<Self>) {
        self.theme.color.scheme = scheme;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn set_spec_version(&mut self, spec: ColorSpecVersion, cx: &mut Context<Self>) {
        self.theme.color.spec_version = spec;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn set_color_source(&mut self, source: ColorSource, cx: &mut Context<Self>) {
        self.theme.color.source = source;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn toggle_blur(&mut self, cx: &mut Context<Self>) {
        self.theme.material.blur_enabled = !self.theme.material.blur_enabled;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn step_blur_sigma(&mut self, delta: f64, cx: &mut Context<Self>) {
        self.theme.material.blur_sigma =
            (self.theme.material.blur_sigma + delta).clamp(0.0, 60.0);
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn step_surface_opacity(&mut self, delta: f64, cx: &mut Context<Self>) {
        let next = ((self.theme.material.surface_opacity + delta) * 100.0).round() / 100.0;
        self.theme.material.surface_opacity = next.clamp(0.60, 1.0);
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn toggle_highlight_border(&mut self, cx: &mut Context<Self>) {
        self.theme.material.highlight_border.enabled =
            !self.theme.material.highlight_border.enabled;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn step_radius_scale(&mut self, delta: f64, cx: &mut Context<Self>) {
        let next = ((self.theme.geometry.radius_scale + delta) * 100.0).round() / 100.0;
        self.theme.geometry.radius_scale = next.clamp(0.0, 1.5);
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn step_window_corner_radius(&mut self, delta: i32, cx: &mut Context<Self>) {
        let next = (self.theme.geometry.window_corner_radius as i32 + delta).clamp(0, 20);
        self.theme.geometry.window_corner_radius = next as u32;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn set_shelf_density(&mut self, density: ShelfDensity, cx: &mut Context<Self>) {
        self.theme.shelf.density = density;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn set_shelf_position(&mut self, pos: ShelfPosition, cx: &mut Context<Self>) {
        self.theme.shelf.position = pos;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn toggle_shelf_floating(&mut self, cx: &mut Context<Self>) {
        self.theme.shelf.style = match self.theme.shelf.style {
            ShelfStyle::Docked => ShelfStyle::Floating,
            ShelfStyle::Floating => ShelfStyle::Docked,
        };
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn toggle_font_dropdown(&mut self, cx: &mut Context<Self>) {
        self.font_dropdown_open = !self.font_dropdown_open;
        cx.notify();
    }

    pub fn set_font_family(&mut self, family: &str, cx: &mut Context<Self>) {
        self.theme.typography.ui_family = family.to_string();
        self.theme.typography.display_family = family.to_string();
        self.font_dropdown_open = false;
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn step_ui_scale(&mut self, delta: f64, cx: &mut Context<Self>) {
        let next = ((self.theme.typography.scale + delta) * 100.0).round() / 100.0;
        self.theme.typography.scale = next.clamp(0.85, 1.25);
        self.mark_custom();
        self.recompute_tokens();
        cx.notify();
    }

    pub fn dismiss_notification(&mut self, id: usize, cx: &mut Context<Self>) {
        if let Some(n) = self.notifications.iter_mut().find(|n| n.id == id) {
            n.dismissed = true;
        }
        cx.notify();
    }

    pub fn restore_notifications(&mut self, cx: &mut Context<Self>) {
        for n in &mut self.notifications {
            n.dismissed = false;
        }
        cx.notify();
    }

    pub fn active_notification_count(&self) -> usize {
        self.notifications.iter().filter(|n| !n.dismissed).count()
    }

    pub fn validate_current(&mut self, cx: &mut Context<Self>) {
        match EngineRunner::discover() {
            Ok(runner) => match runner.validate_theme(&self.theme) {
                Ok(out) if out.is_ok() => {
                    self.status = Some(StatusBanner {
                        kind: StatusKind::Success,
                        message: "Theme validated cleanly against engine schema".to_string(),
                    });
                }
                Ok(out) => {
                    let detail = if out.stderr.trim().is_empty() {
                        out.stdout.trim()
                    } else {
                        out.stderr.trim()
                    };
                    self.status = Some(StatusBanner {
                        kind: StatusKind::Error,
                        message: format!("Validation failed: {detail}"),
                    });
                }
                Err(err) => {
                    self.status = Some(StatusBanner {
                        kind: StatusKind::Error,
                        message: err,
                    });
                }
            },
            Err(err) => {
                self.status = Some(StatusBanner {
                    kind: StatusKind::Error,
                    message: err,
                });
            }
        }
        cx.notify();
    }

    pub fn apply_current(&mut self, cx: &mut Context<Self>) {
        let opts = ApplyOptions {
            config_home: self.cli_opts.config_home.clone(),
            state_home: None,
            niri_out: None,
            no_reload: self.cli_opts.no_reload,
        };
        let target_dir = resolve_noctalia_config_dir(opts.config_home.as_deref());
        match EngineRunner::discover() {
            Ok(runner) => match runner.apply_theme(&self.theme, &opts) {
                Ok(_) => {
                    let mode_note = if opts.no_reload { " (no-reload)" } else { "" };
                    self.status = Some(StatusBanner {
                        kind: StatusKind::Success,
                        message: format!("Applied to {}{}", target_dir.display(), mode_note),
                    });
                }
                Err(err) => {
                    self.status = Some(StatusBanner {
                        kind: StatusKind::Error,
                        message: err,
                    });
                }
            },
            Err(err) => {
                self.status = Some(StatusBanner {
                    kind: StatusKind::Error,
                    message: err,
                });
            }
        }
        cx.notify();
    }

    pub fn handle_key_down(
        &mut self,
        event: &KeyDownEvent,
        _window: &mut Window,
        cx: &mut Context<Self>,
    ) {
        if !self.seed_editing {
            return;
        }
        match event.keystroke.key.as_str() {
            "enter" => {
                let candidate = self.seed_input.clone();
                self.set_seed_hex(&candidate, cx);
            }
            "escape" => {
                self.seed_input = self.theme.color.seed_color.clone();
                self.seed_editing = false;
                cx.notify();
            }
            "backspace" => {
                self.seed_input.pop();
                cx.notify();
            }
            _ => {
                if let Some(ch_str) = &event.keystroke.key_char {
                    for c in ch_str.chars() {
                        if (c.is_ascii_hexdigit() || c == '#') && self.seed_input.len() < 7 {
                            self.seed_input.push(c);
                        }
                    }
                    cx.notify();
                }
            }
        }
    }
}

impl Render for StudioApp {
    fn render(&mut self, _window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let chrome = WorkbenchChrome::for_mode(self.tokens.active_mode);

        let main_stage = match self.view {
            StudioView::LiveStage => render_live_stage(self, chrome, cx).into_any_element(),
            StudioView::Tokens => render_tokens_inspector(self, chrome, cx).into_any_element(),
            StudioView::CodeExport => render_code_export(self, chrome, cx).into_any_element(),
        };

        div()
            .id("studio-root")
            .track_focus(&self.focus_handle)
            .on_key_down(cx.listener(Self::handle_key_down))
            .size_full()
            .flex()
            .flex_col()
            .bg(chrome.canvas)
            .text_color(chrome.text_primary)
            .font_family(UI_FONT)
            .child(render_toolbar(self, chrome, cx))
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .flex()
                    .flex_row()
                    .child(render_sidebar(self, chrome, cx))
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .min_h_0()
                            .flex()
                            .flex_col()
                            .child(main_stage),
                    ),
            )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cli_options_parses_config_home_and_no_reload() {
        let opts = CliOptions::parse([
            "studio",
            "--config-home",
            "/tmp/noctalia-sandbox",
            "--no-reload",
        ]);
        assert_eq!(
            opts.config_home,
            Some(PathBuf::from("/tmp/noctalia-sandbox"))
        );
        assert!(opts.no_reload);
    }

    #[test]
    fn cli_options_defaults_cleanly() {
        let opts = CliOptions::parse(["studio"]);
        assert_eq!(opts.config_home, None);
        assert!(!opts.no_reload);
    }
}
