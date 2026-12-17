use crate::theme::{ResolvedPalette, ShelfPosition, ShelfStyle};
use crate::ui::app::StudioApp;
use crate::ui::theme_chrome::{MONO_FONT, WorkbenchChrome, scaled_px, token_rgba};
use gpui::{Context, FontWeight, IntoElement, SharedString, div, prelude::*, px};

pub fn render_live_stage(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let pal = app.tokens.active();
    let shelf_pos = app.theme.shelf.position;

    let desktop_canvas = div()
        .id("live-desktop-canvas")
        .flex_1()
        .min_h_0()
        .min_w_0()
        .px_6()
        .pt_8()
        .pb_6()
        .bg(chrome.canvas)
        .overflow_y_scroll()
        .flex()
        .flex_row()
        .flex_wrap()
        .items_start()
        .justify_center()
        .gap_6()
        .child(
            div()
                .flex()
                .flex_col()
                .gap_4()
                .w(px(380.0))
                .child(render_sample_window(app, pal, cx))
                .child(render_notification_stack(app, pal, cx)),
        )
        .child(render_quick_settings_bubble(app, pal, cx));

    let shelf = render_chromeos_shelf(app, pal, chrome, cx);

    let stage_body = match shelf_pos {
        ShelfPosition::Bottom => div()
            .flex_1()
            .min_h_0()
            .flex()
            .flex_col()
            .child(desktop_canvas)
            .child(shelf),
        ShelfPosition::Left => div()
            .flex_1()
            .min_h_0()
            .flex()
            .flex_row()
            .child(shelf)
            .child(desktop_canvas),
        ShelfPosition::Right => div()
            .flex_1()
            .min_h_0()
            .flex()
            .flex_row()
            .child(desktop_canvas)
            .child(shelf),
    };

    div()
        .flex_1()
        .min_h_0()
        .bg(chrome.canvas)
        .flex()
        .flex_col()
        .child(stage_body)
}

fn render_sample_window(
    app: &StudioApp,
    pal: &ResolvedPalette,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let radius = px(app.theme.geometry.window_corner_radius as f32);
    let header_bg = if app.window_focused {
        token_rgba(&pal.header)
    } else {
        token_rgba(&pal.header_unfocused)
    };
    let ui_font = SharedString::from(app.theme.typography.ui_family.clone());
    let scale = app.theme.typography.scale as f32;

    div()
        .w_full()
        .rounded(radius)
        .overflow_hidden()
        .border_1()
        .border_color(token_rgba(&pal.outline))
        .bg(token_rgba(&pal.app_base))
        .font_family(ui_font)
        .flex()
        .flex_col()
        .child(
            div()
                .id("sample-window-header")
                .cursor_pointer()
                .h(px(38.0))
                .px_3()
                .bg(header_bg)
                .flex()
                .items_center()
                .justify_between()
                .on_click(cx.listener(|this, _, _, cx| {
                    this.window_focused = !this.window_focused;
                    cx.notify();
                }))
                .child(
                    div()
                        .text_size(px(13.0 * scale))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(token_rgba(&pal.on_surface))
                        .child(if app.window_focused {
                            "Files — Active window"
                        } else {
                            "Files — Unfocused"
                        }),
                )
                .child(
                    div()
                        .flex()
                        .items_center()
                        .gap_1p5()
                        .child(caption_btn("-", pal))
                        .child(caption_btn("+", pal))
                        .child(caption_btn("x", pal)),
                ),
        )
        .child(
            div()
                .flex()
                .flex_row()
                .h(px(116.0))
                .child(
                    div()
                        .w(px(96.0))
                        .h_full()
                        .bg(token_rgba(&pal.app_base_shaded))
                        .border_r_1()
                        .border_color(token_rgba(&pal.separator))
                        .p_2()
                        .flex()
                        .flex_col()
                        .gap_1()
                        .child(
                            div()
                                .px_2()
                                .py_1()
                                .rounded(px(6.0))
                                .bg(token_rgba(&pal.primary_container))
                                .text_size(px(11.5 * scale))
                                .font_weight(FontWeight::MEDIUM)
                                .text_color(token_rgba(&pal.on_primary_container))
                                .child("Recent"),
                        )
                        .child(
                            div()
                                .px_2()
                                .py_1()
                                .text_size(px(11.5 * scale))
                                .text_color(token_rgba(&pal.on_surface_variant))
                                .child("Downloads"),
                        )
                        .child(
                            div()
                                .px_2()
                                .py_1()
                                .text_size(px(11.5 * scale))
                                .text_color(token_rgba(&pal.on_surface_variant))
                                .child("Drive"),
                        ),
                )
                .child(
                    div()
                        .flex_1()
                        .min_w_0()
                        .p_3()
                        .flex()
                        .flex_col()
                        .justify_between()
                        .child(
                            div()
                                .text_size(px(13.0 * scale))
                                .font_weight(FontWeight::MEDIUM)
                                .text_color(token_rgba(&pal.on_surface))
                                .truncate()
                                .child("chromeos-theme.json"),
                        )
                        .child(
                            div()
                                .text_size(px(11.5 * scale))
                                .text_color(token_rgba(&pal.on_surface_variant))
                                .truncate()
                                .child("Click titlebar to toggle header focus."),
                        )
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap_2()
                                .child(
                                    div()
                                        .px_2p5()
                                        .py_1()
                                        .rounded(px(12.0))
                                        .bg(token_rgba(&pal.primary))
                                        .text_size(px(11.0 * scale))
                                        .font_weight(FontWeight::MEDIUM)
                                        .text_color(token_rgba(&pal.on_primary))
                                        .child("Open"),
                                )
                                .child(
                                    div()
                                        .px_2p5()
                                        .py_1()
                                        .rounded(px(12.0))
                                        .bg(token_rgba(&pal.secondary_container))
                                        .text_size(px(11.0 * scale))
                                        .text_color(token_rgba(&pal.on_secondary_container))
                                        .child("Share"),
                                ),
                        ),
                ),
        )
}

fn caption_btn(label: &'static str, pal: &ResolvedPalette) -> impl IntoElement {
    div()
        .size(px(22.0))
        .rounded(px(11.0))
        .bg(token_rgba(&pal.hover_on_subtle))
        .flex()
        .items_center()
        .justify_center()
        .font_family(MONO_FONT)
        .text_size(px(10.5))
        .text_color(token_rgba(&pal.on_surface))
        .child(label)
}

fn render_notification_stack(
    app: &StudioApp,
    pal: &ResolvedPalette,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let r_scale = app.theme.geometry.radius_scale;
    let outer_r = scaled_px(app.theme.geometry.card_radius, r_scale);
    let inner_r = scaled_px(app.theme.geometry.stacked_inner_radius, r_scale);
    let bubble_r = scaled_px(app.theme.geometry.bubble_radius, r_scale);
    let ui_font = SharedString::from(app.theme.typography.ui_family.clone());
    let scale = app.theme.typography.scale as f32;

    let visible: Vec<_> = app
        .notifications
        .iter()
        .filter(|n| !n.dismissed)
        .collect();
    let count = visible.len();

    let cards = visible.iter().enumerate().map(|(idx, notif)| {
        let (tl, tr, br, bl) = match (count, idx) {
            (1, _) => (outer_r, outer_r, outer_r, outer_r),
            (_, 0) => (outer_r, outer_r, inner_r, inner_r),
            (n, i) if i == n - 1 => (inner_r, inner_r, outer_r, outer_r),
            _ => (inner_r, inner_r, inner_r, inner_r),
        };
        let id = notif.id;

        div()
            .w_full()
            .px_3()
            .py_2p5()
            .bg(token_rgba(&pal.system_on_base))
            .rounded_tl(px(tl))
            .rounded_tr(px(tr))
            .rounded_br(px(br))
            .rounded_bl(px(bl))
            .flex()
            .items_start()
            .justify_between()
            .gap_2()
            .child(
                div()
                    .flex_1()
                    .min_w_0()
                    .flex()
                    .flex_col()
                    .gap_0p5()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap_2()
                            .child(
                                div()
                                    .text_size(px(11.0 * scale))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(token_rgba(&pal.primary))
                                    .child(notif.app),
                            )
                            .child(
                                div()
                                    .text_size(px(11.0 * scale))
                                    .text_color(token_rgba(&pal.on_surface_variant))
                                    .child(notif.time),
                            ),
                    )
                    .child(
                        div()
                            .text_size(px(12.5 * scale))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(token_rgba(&pal.on_surface))
                            .child(notif.title),
                    )
                    .child(
                        div()
                            .text_size(px(11.5 * scale))
                            .text_color(token_rgba(&pal.on_surface_variant))
                            .child(notif.body),
                    ),
            )
            .child(
                div()
                    .id(SharedString::from(format!("dismiss-notif-{id}")))
                    .cursor_pointer()
                    .size(px(22.0))
                    .rounded(px(11.0))
                    .bg(token_rgba(&pal.hover_on_subtle))
                    .hover(|s| s.bg(token_rgba(&pal.ripple_neutral_on_subtle)))
                    .flex()
                    .items_center()
                    .justify_center()
                    .font_family(MONO_FONT)
                    .text_size(px(10.5))
                    .text_color(token_rgba(&pal.on_surface_variant))
                    .on_click(cx.listener(move |this, _, _, cx| {
                        this.dismiss_notification(id, cx);
                    }))
                    .child("x"),
            )
            .into_any_element()
    });

    let footer = div()
        .h(px(28.0))
        .px_1()
        .flex()
        .items_center()
        .justify_between()
        .child(
            div()
                .text_size(px(11.5 * scale))
                .text_color(token_rgba(&pal.on_surface_variant))
                .child(format!("Notifications ({count})")),
        )
        .child(
            div()
                .id("restore-notifications")
                .cursor_pointer()
                .px_2()
                .py_0p5()
                .rounded(px(10.0))
                .hover(|s| s.bg(token_rgba(&pal.hover_on_subtle)))
                .text_size(px(11.5 * scale))
                .font_weight(FontWeight::MEDIUM)
                .text_color(token_rgba(&pal.primary))
                .on_click(cx.listener(|this, _, _, cx| {
                    this.restore_notifications(cx);
                }))
                .child("Restore all"),
        );

    wrap_highlight_border(
        bubble_r,
        pal,
        div()
            .w_full()
            .p_2()
            .font_family(ui_font)
            .flex()
            .flex_col()
            .gap(px(2.0))
            .children(cards)
            .child(footer)
            .into_any_element(),
    )
}

fn render_quick_settings_bubble(
    app: &StudioApp,
    pal: &ResolvedPalette,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let r_scale = app.theme.geometry.radius_scale;
    let bubble_r = scaled_px(app.theme.geometry.bubble_radius, r_scale);
    let tile_r = scaled_px(app.theme.geometry.card_radius, r_scale);
    let qs_width = app.theme.quick_settings.width.clamp(360, 440) as f32;
    let ui_font = SharedString::from(app.theme.typography.ui_family.clone());
    let scale = app.theme.typography.scale as f32;

    let row1 = div()
        .flex()
        .flex_row()
        .gap_2()
        .child(primary_feature_tile(
            "tile-wifi",
            "Wi-Fi",
            if app.wifi_on { "Studio-5G" } else { "Off" },
            app.wifi_on,
            tile_r,
            scale,
            pal,
            cx.listener(|this, _, _, cx| {
                this.wifi_on = !this.wifi_on;
                cx.notify();
            }),
        ))
        .child(primary_feature_tile(
            "tile-bt",
            "Bluetooth",
            if app.bt_on { "2 connected" } else { "Off" },
            app.bt_on,
            tile_r,
            scale,
            pal,
            cx.listener(|this, _, _, cx| {
                this.bt_on = !this.bt_on;
                cx.notify();
            }),
        ));

    let row2 = div()
        .flex()
        .flex_row()
        .gap_2()
        .child(compact_feature_tile(
            "tile-dnd",
            "Do not disturb",
            app.dnd_on,
            tile_r,
            scale,
            pal,
            cx.listener(|this, _, _, cx| {
                this.dnd_on = !this.dnd_on;
                cx.notify();
            }),
        ))
        .child(compact_feature_tile(
            "tile-night-light",
            "Night light",
            app.night_light_on,
            tile_r,
            scale,
            pal,
            cx.listener(|this, _, _, cx| {
                this.night_light_on = !this.night_light_on;
                cx.notify();
            }),
        ))
        .child(primary_feature_tile(
            "tile-cast",
            "Cast",
            "No displays",
            false,
            tile_r,
            scale,
            pal,
            cx.listener(|_this, _, _, _cx| {}),
        ));

    let sliders = div()
        .flex()
        .flex_col()
        .gap_2()
        .child(qs_slider(
            "slider-volume",
            if app.volume_muted { "Mute" } else { "Vol" },
            app.volume_pct,
            app.volume_muted,
            pal,
            cx.listener(|this, _, _, cx| {
                this.volume_muted = !this.volume_muted;
                cx.notify();
            }),
            cx.listener(|this, _, _, cx| {
                this.volume_pct = (this.volume_pct - 0.1).clamp(0.1, 1.0);
                this.volume_muted = false;
                cx.notify();
            }),
            cx.listener(|this, _, _, cx| {
                this.volume_pct = (this.volume_pct + 0.1).clamp(0.1, 1.0);
                this.volume_muted = false;
                cx.notify();
            }),
        ))
        .child(qs_slider(
            "slider-brightness",
            "Lux",
            app.brightness_pct,
            false,
            pal,
            cx.listener(|this, _, _, cx| {
                this.brightness_pct = if this.brightness_pct > 0.5 { 0.4 } else { 0.85 };
                cx.notify();
            }),
            cx.listener(|this, _, _, cx| {
                this.brightness_pct = (this.brightness_pct - 0.1).clamp(0.1, 1.0);
                cx.notify();
            }),
            cx.listener(|this, _, _, cx| {
                this.brightness_pct = (this.brightness_pct + 0.1).clamp(0.1, 1.0);
                cx.notify();
            }),
        ));

    let (bat_bg, bat_fg, bat_label) = if app.battery_saver {
        (
            token_rgba(&pal.system_warning_container),
            token_rgba(&pal.system_on_warning_container),
            "84% · Saver",
        )
    } else {
        (
            token_rgba(&pal.success_container),
            token_rgba(&pal.on_success_container),
            "84% · 6h 12m",
        )
    };

    let footer = div()
        .flex()
        .items_center()
        .justify_between()
        .gap_2()
        .child(
            div()
                .flex()
                .items_center()
                .gap_2()
                .child(qs_icon_btn("Pwr", pal))
                .when(app.theme.quick_settings.show_battery_pill, |s| {
                    s.child(
                        div()
                            .id("qs-battery-pill")
                            .cursor_pointer()
                            .h(px(32.0))
                            .px_3()
                            .rounded(px(16.0))
                            .bg(bat_bg)
                            .flex()
                            .items_center()
                            .text_size(px(12.5 * scale))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(bat_fg)
                            .on_click(cx.listener(|this, _, _, cx| {
                                this.battery_saver = !this.battery_saver;
                                cx.notify();
                            }))
                            .child(bat_label),
                    )
                }),
        )
        .child(
            div()
                .flex()
                .items_center()
                .gap_2()
                .child(qs_icon_btn("Lock", pal))
                .child(qs_icon_btn("Cfg", pal)),
        );

    wrap_highlight_border(
        bubble_r,
        pal,
        div()
            .w(px(qs_width))
            .p_4()
            .font_family(ui_font)
            .flex()
            .flex_col()
            .gap_3()
            .child(div().flex().flex_col().gap_2().child(row1).child(row2))
            .child(sliders)
            .child(footer)
            .into_any_element(),
    )
}

fn wrap_highlight_border(
    outer_radius: f32,
    pal: &ResolvedPalette,
    content: gpui::AnyElement,
) -> impl IntoElement {
    let hb = &pal.highlight_border;
    let inner_r = (outer_radius - 1.0).max(0.0);

    div()
        .rounded(px(outer_radius))
        .bg(token_rgba(&pal.system_base_elevated))
        .when(hb.enabled, |s| {
            s.border_1()
                .border_color(token_rgba(&hb.outer))
                .p(px(1.0))
        })
        .child(
            div()
                .rounded(px(inner_r))
                .when(hb.enabled, |s| {
                    s.border_1().border_color(token_rgba(&hb.inner))
                })
                .child(content),
        )
}

#[allow(clippy::too_many_arguments)]
fn primary_feature_tile(
    id: &'static str,
    title: &'static str,
    subtitle: &'static str,
    active: bool,
    radius: f32,
    scale: f32,
    pal: &ResolvedPalette,
    on_click: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    let bg = if active {
        token_rgba(&pal.system_primary_container)
    } else {
        token_rgba(&pal.system_on_base)
    };
    let fg = if active {
        token_rgba(&pal.system_on_primary_container)
    } else {
        token_rgba(&pal.on_surface)
    };
    let sub_fg = if active {
        token_rgba(&pal.system_on_primary_container)
    } else {
        token_rgba(&pal.on_surface_variant)
    };

    div()
        .id(id)
        .cursor_pointer()
        .flex_1()
        .h(px(64.0))
        .rounded(px(radius))
        .bg(bg)
        .p(px(6.0))
        .flex()
        .items_center()
        .gap_2p5()
        .on_click(on_click)
        .child(
            div()
                .w(px(36.0))
                .h(px(52.0))
                .rounded(px((radius - 4.0).max(4.0)))
                .bg(if active {
                    token_rgba(&pal.hover_on_prominent)
                } else {
                    token_rgba(&pal.hover_on_subtle)
                })
                .flex()
                .items_center()
                .justify_center()
                .font_family(MONO_FONT)
                .text_size(px(11.0))
                .font_weight(FontWeight::SEMIBOLD)
                .text_color(fg)
                .child(if active { "ON" } else { "OFF" }),
        )
        .child(
            div()
                .flex_1()
                .min_w_0()
                .flex()
                .flex_col()
                .child(
                    div()
                        .text_size(px(13.0 * scale))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(fg)
                        .truncate()
                        .child(title),
                )
                .child(
                    div()
                        .text_size(px(11.5 * scale))
                        .text_color(sub_fg)
                        .truncate()
                        .child(subtitle),
                ),
        )
}

fn compact_feature_tile(
    id: &'static str,
    title: &'static str,
    active: bool,
    radius: f32,
    scale: f32,
    pal: &ResolvedPalette,
    on_click: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    let bg = if active {
        token_rgba(&pal.system_primary_container)
    } else {
        token_rgba(&pal.system_on_base)
    };
    let fg = if active {
        token_rgba(&pal.system_on_primary_container)
    } else {
        token_rgba(&pal.on_surface)
    };

    div()
        .id(id)
        .cursor_pointer()
        .w(px(86.0))
        .h(px(64.0))
        .rounded(px(radius))
        .bg(bg)
        .px_2()
        .flex()
        .flex_col()
        .items_center()
        .justify_center()
        .gap_1()
        .on_click(on_click)
        .child(
            div()
                .font_family(MONO_FONT)
                .text_size(px(10.5))
                .font_weight(FontWeight::SEMIBOLD)
                .text_color(fg)
                .child(if active { "ON" } else { "OFF" }),
        )
        .child(
            div()
                .text_size(px(11.0 * scale))
                .text_color(fg)
                .text_center()
                .truncate()
                .child(title),
        )
}

#[allow(clippy::too_many_arguments)]
fn qs_slider(
    id: &'static str,
    icon_label: &'static str,
    pct: f64,
    muted: bool,
    pal: &ResolvedPalette,
    on_toggle_mute: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
    on_dec: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
    on_inc: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    let track_w = 290.0_f32;
    let fill_w = (track_w * pct as f32).clamp(36.0, track_w);
    let fill_bg = if muted {
        token_rgba(&pal.disabled_opaque)
    } else {
        token_rgba(&pal.system_primary_container)
    };
    let icon_fg = if muted {
        token_rgba(&pal.on_surface)
    } else {
        token_rgba(&pal.system_on_primary_container)
    };
    let track_bg = if muted {
        token_rgba(&pal.disabled_container)
    } else {
        token_rgba(&pal.system_on_base)
    };

    div()
        .h(px(32.0))
        .w_full()
        .flex()
        .items_center()
        .gap_2()
        .child(
            div()
                .w(px(track_w))
                .h(px(32.0))
                .relative()
                .flex()
                .items_center()
                .child(
                    div()
                        .w_full()
                        .h(px(4.0))
                        .rounded(px(2.0))
                        .bg(track_bg),
                )
                .child(
                    div()
                        .absolute()
                        .left_0()
                        .w(px(fill_w))
                        .h(px(32.0))
                        .rounded(px(16.0))
                        .bg(fill_bg)
                        .px_2p5()
                        .flex()
                        .items_center()
                        .child(
                            div()
                                .id(SharedString::from(format!("{id}-mute")))
                                .cursor_pointer()
                                .font_family(MONO_FONT)
                                .text_size(px(10.5))
                                .font_weight(FontWeight::SEMIBOLD)
                                .text_color(icon_fg)
                                .on_click(on_toggle_mute)
                                .child(icon_label),
                        ),
                ),
        )
        .child(
            div()
                .flex()
                .items_center()
                .gap_1()
                .child(
                    div()
                        .id(SharedString::from(format!("{id}-dec")))
                        .cursor_pointer()
                        .size(px(26.0))
                        .rounded(px(13.0))
                        .bg(token_rgba(&pal.system_on_base))
                        .flex()
                        .items_center()
                        .justify_center()
                        .text_size(px(12.0))
                        .text_color(token_rgba(&pal.on_surface))
                        .on_click(on_dec)
                        .child("-"),
                )
                .child(
                    div()
                        .id(SharedString::from(format!("{id}-inc")))
                        .cursor_pointer()
                        .size(px(26.0))
                        .rounded(px(13.0))
                        .bg(token_rgba(&pal.system_on_base))
                        .flex()
                        .items_center()
                        .justify_center()
                        .text_size(px(12.0))
                        .text_color(token_rgba(&pal.on_surface))
                        .on_click(on_inc)
                        .child("+"),
                ),
        )
}

fn qs_icon_btn(label: &'static str, pal: &ResolvedPalette) -> impl IntoElement {
    div()
        .size(px(32.0))
        .rounded(px(16.0))
        .bg(token_rgba(&pal.system_on_base))
        .flex()
        .items_center()
        .justify_center()
        .font_family(MONO_FONT)
        .text_size(px(10.0))
        .text_color(token_rgba(&pal.on_surface))
        .child(label)
}

fn render_chromeos_shelf(
    app: &StudioApp,
    pal: &ResolvedPalette,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let shelf_h = app.tokens.shelf_height as f32;
    let floating = app.theme.shelf.style == ShelfStyle::Floating;
    let shelf_r = if floating {
        scaled_px(24, app.theme.geometry.radius_scale)
    } else {
        0.0
    };
    let is_vertical = matches!(
        app.theme.shelf.position,
        ShelfPosition::Left | ShelfPosition::Right
    );
    let ui_font = SharedString::from(app.theme.typography.ui_family.clone());
    let scale = app.theme.typography.scale as f32;
    let unread_count = app.active_notification_count();

    let home_btn = div()
        .id("shelf-home-btn")
        .cursor_pointer()
        .size(px(36.0))
        .rounded(px(18.0))
        .bg(if app.launcher_open {
            token_rgba(&pal.system_primary_container)
        } else {
            token_rgba(&pal.system_on_base)
        })
        .flex()
        .items_center()
        .justify_center()
        .on_click(cx.listener(|this, _, _, cx| {
            this.launcher_open = !this.launcher_open;
            cx.notify();
        }))
        .child(
            div()
                .size(px(16.0))
                .rounded(px(8.0))
                .border_2()
                .border_color(if app.launcher_open {
                    token_rgba(&pal.system_on_primary_container)
                } else {
                    token_rgba(&pal.on_surface)
                }),
        );

    let apps = [("Fi", true), ("Br", true), ("Tm", true), ("St", false)];
    let app_icons = apps.iter().enumerate().map(|(idx, &(abbr, running))| {
        let is_active = app.active_app_idx == idx;
        div()
            .id(SharedString::from(format!("shelf-app-{idx}")))
            .cursor_pointer()
            .size(px(40.0))
            .flex()
            .flex_col()
            .items_center()
            .justify_center()
            .gap(px(2.0))
            .on_click(cx.listener(move |this, _, _, cx| {
                this.active_app_idx = idx;
                cx.notify();
            }))
            .child(
                div()
                    .size(px(30.0))
                    .rounded(px(10.0))
                    .bg(if is_active {
                        token_rgba(&pal.primary_container)
                    } else {
                        token_rgba(&pal.system_on_base)
                    })
                    .flex()
                    .items_center()
                    .justify_center()
                    .font_family(MONO_FONT)
                    .text_size(px(11.0))
                    .font_weight(FontWeight::SEMIBOLD)
                    .text_color(if is_active {
                        token_rgba(&pal.on_primary_container)
                    } else {
                        token_rgba(&pal.on_surface)
                    })
                    .child(abbr),
            )
            .child(
                div()
                    .h(px(2.0))
                    .w(px(if is_active {
                        12.0
                    } else if running {
                        6.0
                    } else {
                        0.0
                    }))
                    .rounded(px(1.0))
                    .bg(if is_active {
                        token_rgba(&pal.on_surface)
                    } else {
                        token_rgba(&pal.secondary)
                    }),
            )
            .into_any_element()
    });

    let status_area = div()
        .flex()
        .items_center()
        .gap(px(4.0))
        .when(unread_count > 0, |s| {
            s.child(
                div()
                    .id("shelf-notif-tray")
                    .cursor_pointer()
                    .h(px(32.0))
                    .min_w(px(32.0))
                    .px_2p5()
                    .rounded(px(16.0))
                    .bg(if app.notif_open {
                        token_rgba(&pal.system_primary_container)
                    } else {
                        token_rgba(&pal.system_on_base)
                    })
                    .flex()
                    .items_center()
                    .justify_center()
                    .font_family(MONO_FONT)
                    .text_size(px(12.0))
                    .font_weight(FontWeight::MEDIUM)
                    .text_color(if app.notif_open {
                        token_rgba(&pal.system_on_primary_container)
                    } else {
                        token_rgba(&pal.on_surface)
                    })
                    .on_click(cx.listener(|this, _, _, cx| {
                        this.notif_open = !this.notif_open;
                        cx.notify();
                    }))
                    .child(format!("{unread_count}")),
            )
        })
        .when(app.theme.shelf.show_date_pill, |s| {
            s.child(
                div()
                    .id("shelf-date-pill")
                    .cursor_pointer()
                    .h(px(32.0))
                    .px_3()
                    .rounded_tl(px(16.0))
                    .rounded_tr(px(4.0))
                    .rounded_br(px(4.0))
                    .rounded_bl(px(16.0))
                    .bg(if app.date_open {
                        token_rgba(&pal.system_primary_container)
                    } else {
                        token_rgba(&pal.system_on_base)
                    })
                    .flex()
                    .items_center()
                    .text_size(px(12.5 * scale))
                    .font_weight(FontWeight::MEDIUM)
                    .text_color(if app.date_open {
                        token_rgba(&pal.system_on_primary_container)
                    } else {
                        token_rgba(&pal.on_surface)
                    })
                    .on_click(cx.listener(|this, _, _, cx| {
                        this.date_open = !this.date_open;
                        cx.notify();
                    }))
                    .child("Sat, Dec 12"),
            )
        })
        .child(
            div()
                .id("shelf-system-pill")
                .cursor_pointer()
                .h(px(32.0))
                .px_3()
                .flex_shrink_0()
                .rounded_tl(px(if app.theme.shelf.show_date_pill { 4.0 } else { 16.0 }))
                .rounded_tr(px(16.0))
                .rounded_br(px(16.0))
                .rounded_bl(px(if app.theme.shelf.show_date_pill { 4.0 } else { 16.0 }))
                .bg(if app.qs_open {
                    token_rgba(&pal.system_primary_container)
                } else {
                    token_rgba(&pal.system_on_base)
                })
                .flex()
                .items_center()
                .gap_2()
                .text_size(px(12.5 * scale))
                .font_weight(FontWeight::MEDIUM)
                .text_color(if app.qs_open {
                    token_rgba(&pal.system_on_primary_container)
                } else {
                    token_rgba(&pal.on_surface)
                })
                .on_click(cx.listener(|this, _, _, cx| {
                    this.qs_open = !this.qs_open;
                    cx.notify();
                }))
                .child("13:29")
                .child(
                    div()
                        .flex()
                        .items_end()
                        .gap(px(1.5))
                        .h(px(11.0))
                        .child(
                            div()
                                .w(px(2.0))
                                .h(px(4.0))
                                .rounded(px(1.0))
                                .bg(if app.qs_open {
                                    token_rgba(&pal.system_on_primary_container)
                                } else {
                                    token_rgba(&pal.on_surface)
                                }),
                        )
                        .child(
                            div()
                                .w(px(2.0))
                                .h(px(7.0))
                                .rounded(px(1.0))
                                .bg(if app.qs_open {
                                    token_rgba(&pal.system_on_primary_container)
                                } else {
                                    token_rgba(&pal.on_surface)
                                }),
                        )
                        .child(
                            div()
                                .w(px(2.0))
                                .h(px(10.0))
                                .rounded(px(1.0))
                                .bg(if app.qs_open {
                                    token_rgba(&pal.system_on_primary_container)
                                } else {
                                    token_rgba(&pal.on_surface)
                                }),
                        ),
                )
                .child(
                    div()
                        .font_family(MONO_FONT)
                        .text_size(px(11.0))
                        .child("Wi-Fi · 84%"),
                ),
        );

    let bar_inner = if is_vertical {
        div()
            .w(px(shelf_h))
            .h_full()
            .py_2()
            .rounded(px(shelf_r))
            .bg(token_rgba(&pal.system_base_elevated))
            .border_1()
            .border_color(token_rgba(&pal.highlight_border.outer))
            .font_family(ui_font)
            .flex()
            .flex_col()
            .items_center()
            .justify_between()
            .child(home_btn)
            .child(div().flex().flex_col().gap_2().children(app_icons))
            .child(
                div()
                    .font_family(MONO_FONT)
                    .text_size(px(11.0))
                    .text_color(token_rgba(&pal.on_surface))
                    .child("13:29"),
            )
    } else {
        div()
            .w_full()
            .h(px(shelf_h))
            .px_2()
            .rounded(px(shelf_r))
            .bg(token_rgba(&pal.system_base_elevated))
            .border_t_1()
            .border_color(token_rgba(&pal.highlight_border.inner))
            .font_family(ui_font)
            .flex()
            .flex_row()
            .items_center()
            .justify_between()
            .child(home_btn)
            .child(div().flex().flex_row().items_center().gap_2().children(app_icons))
            .child(status_area)
    };

    div()
        .when(floating, |s| s.p_2().bg(chrome.canvas))
        .child(bar_inner)
}
