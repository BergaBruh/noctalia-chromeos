use crate::hct::{generate_core_palettes, hex_to_u32};
use crate::ui::app::{StudioApp, TokenTab};
use crate::ui::theme_chrome::{MONO_FONT, WorkbenchChrome};
use gpui::{Context, FontWeight, IntoElement, SharedString, div, prelude::*, px, rgb};

pub fn render_tokens_inspector(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let tab_bar = div()
        .h(px(40.0))
        .px_4()
        .bg(chrome.rail)
        .border_b_1()
        .border_color(chrome.hairline)
        .flex()
        .items_center()
        .justify_between()
        .child(
            div()
                .flex()
                .items_center()
                .gap_1p5()
                .child(tab_btn(
                    "tab-sys",
                    "cros.sys.* & cros.ref.*",
                    app.token_tab == TokenTab::SysTokens,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.token_tab = TokenTab::SysTokens;
                        cx.notify();
                    }),
                ))
                .child(tab_btn(
                    "tab-palette-v2",
                    "Noctalia Palette v2",
                    app.token_tab == TokenTab::PaletteV2,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.token_tab = TokenTab::PaletteV2;
                        cx.notify();
                    }),
                ))
                .child(tab_btn(
                    "tab-wcag",
                    "WCAG Contrast",
                    app.token_tab == TokenTab::Contrast,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.token_tab = TokenTab::Contrast;
                        cx.notify();
                    }),
                )),
        )
        .child(
            div()
                .font_family(MONO_FONT)
                .text_size(px(11.5))
                .text_color(chrome.text_muted)
                .child(format!(
                    "Seed {} · {} · H {:.1}° C {:.1} T {:.1}",
                    app.tokens.effective_seed,
                    app.theme.color.scheme.display_name(),
                    app.tokens.seed_hct.hue,
                    app.tokens.seed_hct.chroma,
                    app.tokens.seed_hct.tone
                )),
        );

    let body = match app.token_tab {
        TokenTab::SysTokens => render_sys_and_ref_table(app, chrome).into_any_element(),
        TokenTab::PaletteV2 => render_palette_v2_table(app, chrome).into_any_element(),
        TokenTab::Contrast => render_contrast_table(app, chrome).into_any_element(),
    };

    div()
        .flex_1()
        .min_h_0()
        .bg(chrome.canvas)
        .flex()
        .flex_col()
        .child(tab_bar)
        .child(
            div()
                .id("tokens-scroll-body")
                .flex_1()
                .min_h_0()
                .overflow_y_scroll()
                .p_4()
                .child(body),
        )
}

fn tab_btn(
    id: &'static str,
    label: &'static str,
    active: bool,
    chrome: WorkbenchChrome,
    on_click: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    div()
        .id(id)
        .cursor_pointer()
        .h(px(28.0))
        .px_3()
        .rounded(px(5.0))
        .bg(if active {
            chrome.accent_subtle
        } else {
            gpui::rgba(0x00000000)
        })
        .hover(|s| {
            if active {
                s
            } else {
                s.bg(chrome.control_hover)
            }
        })
        .flex()
        .items_center()
        .text_size(px(12.0))
        .font_weight(if active {
            FontWeight::SEMIBOLD
        } else {
            FontWeight::MEDIUM
        })
        .text_color(if active {
            chrome.accent
        } else {
            chrome.text_secondary
        })
        .on_click(on_click)
        .child(label)
}

fn render_sys_and_ref_table(app: &StudioApp, chrome: WorkbenchChrome) -> impl IntoElement {
    let active_pal = app.tokens.active();
    let dark_map = &app.tokens.dark.hex_map;
    let light_map = &app.tokens.light.hex_map;

    let sys_rows = active_pal.hex_map.iter().map(|(name, active_val)| {
        let dark_val = dark_map.get(name).map(String::as_str).unwrap_or("-");
        let light_val = light_map.get(name).map(String::as_str).unwrap_or("-");
        let swatch = hex_to_u32(active_val).map(rgb).unwrap_or(chrome.control);

        div()
            .h(px(30.0))
            .px_3()
            .border_b_1()
            .border_color(chrome.hairline)
            .flex()
            .items_center()
            .gap_3()
            .child(
                div()
                    .size(px(14.0))
                    .rounded(px(3.0))
                    .bg(swatch)
                    .border_1()
                    .border_color(chrome.hairline),
            )
            .child(
                div()
                    .w(px(230.0))
                    .font_family(MONO_FONT)
                    .text_size(px(12.0))
                    .text_color(chrome.text_primary)
                    .truncate()
                    .child(format!("cros.sys.{name}")),
            )
            .child(
                div()
                    .w(px(120.0))
                    .font_family(MONO_FONT)
                    .text_size(px(11.5))
                    .text_color(chrome.text_secondary)
                    .child(dark_val.to_string()),
            )
            .child(
                div()
                    .w(px(120.0))
                    .font_family(MONO_FONT)
                    .text_size(px(11.5))
                    .text_color(chrome.text_secondary)
                    .child(light_val.to_string()),
            )
            .into_any_element()
    });

    let tones: [u8; 10] = [0, 10, 20, 30, 40, 50, 70, 80, 90, 100];
    let ref_section = generate_core_palettes(
        &app.tokens.effective_seed,
        app.theme.color.scheme,
        app.theme.color.spec_version,
    )
        .ok()
        .map(|mut core| {
            let mut groups: Vec<(&str, Vec<String>)> = Vec::new();
            groups.push((
                "primary",
                tones.iter().map(|&t| core.primary.tone_hex(t)).collect(),
            ));
            groups.push((
                "secondary",
                tones.iter().map(|&t| core.secondary.tone_hex(t)).collect(),
            ));
            groups.push((
                "tertiary",
                tones.iter().map(|&t| core.tertiary.tone_hex(t)).collect(),
            ));
            groups.push((
                "neutral",
                tones.iter().map(|&t| core.neutral.tone_hex(t)).collect(),
            ));
            groups.push((
                "neutralvariant",
                tones
                    .iter()
                    .map(|&t| core.neutralvariant.tone_hex(t))
                    .collect(),
            ));

            let rows = groups.into_iter().map(|(label, hexes)| {
                let chips = hexes.into_iter().enumerate().map(|(i, hex)| {
                    let c = hex_to_u32(&hex).map(rgb).unwrap_or(chrome.control);
                    div()
                        .flex()
                        .flex_col()
                        .items_center()
                        .gap_1()
                        .child(
                            div()
                                .w(px(44.0))
                                .h(px(24.0))
                                .rounded(px(4.0))
                                .bg(c)
                                .border_1()
                                .border_color(chrome.hairline),
                        )
                        .child(
                            div()
                                .font_family(MONO_FONT)
                                .text_size(px(10.0))
                                .text_color(chrome.text_muted)
                                .child(format!("T{}", tones[i])),
                        )
                        .into_any_element()
                });

                div()
                    .py_2()
                    .px_3()
                    .border_b_1()
                    .border_color(chrome.hairline)
                    .flex()
                    .items_center()
                    .gap_3()
                    .child(
                        div()
                            .w(px(130.0))
                            .font_family(MONO_FONT)
                            .text_size(px(12.0))
                            .text_color(chrome.text_primary)
                            .child(format!("cros.ref.{label}")),
                    )
                    .child(div().flex().flex_wrap().gap_1p5().children(chips))
                    .into_any_element()
            });

            div()
                .rounded(px(8.0))
                .bg(chrome.rail)
                .border_1()
                .border_color(chrome.hairline)
                .flex()
                .flex_col()
                .child(
                    div()
                        .h(px(32.0))
                        .px_3()
                        .border_b_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .text_size(px(12.0))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_primary)
                        .child("Reference tonal palettes (cros.ref.*)"),
                )
                .children(rows)
        });

    div()
        .flex()
        .flex_col()
        .gap_4()
        .children(ref_section)
        .child(
            div()
                .rounded(px(8.0))
                .bg(chrome.rail)
                .border_1()
                .border_color(chrome.hairline)
                .flex()
                .flex_col()
                .child(
                    div()
                        .h(px(32.0))
                        .px_3()
                        .border_b_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .gap_3()
                        .child(div().w(px(14.0)))
                        .child(
                            div()
                                .w(px(230.0))
                                .text_size(px(11.5))
                                .font_weight(FontWeight::SEMIBOLD)
                                .text_color(chrome.text_secondary)
                                .child("Token"),
                        )
                        .child(
                            div()
                                .w(px(120.0))
                                .text_size(px(11.5))
                                .font_weight(FontWeight::SEMIBOLD)
                                .text_color(chrome.text_secondary)
                                .child("Dark"),
                        )
                        .child(
                            div()
                                .w(px(120.0))
                                .text_size(px(11.5))
                                .font_weight(FontWeight::SEMIBOLD)
                                .text_color(chrome.text_secondary)
                                .child("Light"),
                        ),
                )
                .children(sys_rows),
        )
}

fn render_palette_v2_table(app: &StudioApp, chrome: WorkbenchChrome) -> impl IntoElement {
    let dark_roles = app.tokens.noctalia_palette_v2.dark.role_map();
    let light_roles = app.tokens.noctalia_palette_v2.light.role_map();

    let rows = dark_roles.iter().map(|(role, dark_hex)| {
        let light_hex = light_roles.get(role).map(String::as_str).unwrap_or("-");
        let d_swatch = hex_to_u32(dark_hex).map(rgb).unwrap_or(chrome.control);
        let l_swatch = hex_to_u32(light_hex).map(rgb).unwrap_or(chrome.control);

        div()
            .h(px(32.0))
            .px_3()
            .border_b_1()
            .border_color(chrome.hairline)
            .flex()
            .items_center()
            .gap_3()
            .child(
                div()
                    .w(px(190.0))
                    .font_family(MONO_FONT)
                    .text_size(px(12.0))
                    .text_color(chrome.text_primary)
                    .child(role.clone()),
            )
            .child(
                div()
                    .w(px(140.0))
                    .flex()
                    .items_center()
                    .gap_2()
                    .child(
                        div()
                            .size(px(14.0))
                            .rounded(px(3.0))
                            .bg(d_swatch)
                            .border_1()
                            .border_color(chrome.hairline),
                    )
                    .child(
                        div()
                            .font_family(MONO_FONT)
                            .text_size(px(11.5))
                            .text_color(chrome.text_secondary)
                            .child(dark_hex.clone()),
                    ),
            )
            .child(
                div()
                    .w(px(140.0))
                    .flex()
                    .items_center()
                    .gap_2()
                    .child(
                        div()
                            .size(px(14.0))
                            .rounded(px(3.0))
                            .bg(l_swatch)
                            .border_1()
                            .border_color(chrome.hairline),
                    )
                    .child(
                        div()
                            .font_family(MONO_FONT)
                            .text_size(px(11.5))
                            .text_color(chrome.text_secondary)
                            .child(light_hex.to_string()),
                    ),
            )
            .into_any_element()
    });

    div()
        .rounded(px(8.0))
        .bg(chrome.rail)
        .border_1()
        .border_color(chrome.hairline)
        .flex()
        .flex_col()
        .child(
            div()
                .h(px(32.0))
                .px_3()
                .border_b_1()
                .border_color(chrome.hairline)
                .flex()
                .items_center()
                .gap_3()
                .child(
                    div()
                        .w(px(190.0))
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_secondary)
                        .child("Noctalia Palette v2 role"),
                )
                .child(
                    div()
                        .w(px(140.0))
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_secondary)
                        .child("Dark"),
                )
                .child(
                    div()
                        .w(px(140.0))
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_secondary)
                        .child("Light"),
                ),
        )
        .children(rows)
}

fn render_contrast_table(app: &StudioApp, chrome: WorkbenchChrome) -> impl IntoElement {
    let pal = app.tokens.active();
    let rows = pal.contrast.iter().map(|(pair, check)| {
        let aa_color = if check.aa {
            chrome.status_ok
        } else {
            chrome.status_err
        };
        let aaa_color = if check.aaa {
            chrome.status_ok
        } else {
            chrome.text_muted
        };

        div()
            .h(px(34.0))
            .px_3()
            .border_b_1()
            .border_color(chrome.hairline)
            .flex()
            .items_center()
            .gap_3()
            .child(
                div()
                    .w(px(280.0))
                    .font_family(MONO_FONT)
                    .text_size(px(12.0))
                    .text_color(chrome.text_primary)
                    .child(pair.clone()),
            )
            .child(
                div()
                    .w(px(90.0))
                    .font_family(MONO_FONT)
                    .text_size(px(12.0))
                    .font_weight(FontWeight::SEMIBOLD)
                    .text_color(chrome.text_primary)
                    .child(format!("{:.2}:1", check.ratio)),
            )
            .child(
                div()
                    .w(px(64.0))
                    .font_family(MONO_FONT)
                    .text_size(px(11.5))
                    .font_weight(FontWeight::SEMIBOLD)
                    .text_color(aa_color)
                    .child(if check.aa { "AA Pass" } else { "AA Fail" }),
            )
            .child(
                div()
                    .w(px(72.0))
                    .font_family(MONO_FONT)
                    .text_size(px(11.5))
                    .text_color(aaa_color)
                    .child(if check.aaa { "AAA Pass" } else { "AAA -" }),
            )
            .child(
                div()
                    .font_family(MONO_FONT)
                    .text_size(px(11.5))
                    .text_color(chrome.text_secondary)
                    .child(SharedString::from(if check.aa_large {
                        "AA Large"
                    } else {
                        "Fail Large"
                    })),
            )
            .into_any_element()
    });

    div()
        .rounded(px(8.0))
        .bg(chrome.rail)
        .border_1()
        .border_color(chrome.hairline)
        .flex()
        .flex_col()
        .child(
            div()
                .h(px(32.0))
                .px_3()
                .border_b_1()
                .border_color(chrome.hairline)
                .flex()
                .items_center()
                .gap_3()
                .child(
                    div()
                        .w(px(280.0))
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_secondary)
                        .child("Token pair"),
                )
                .child(
                    div()
                        .w(px(90.0))
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_secondary)
                        .child("Ratio"),
                )
                .child(
                    div()
                        .w(px(64.0))
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_secondary)
                        .child("AA"),
                )
                .child(
                    div()
                        .w(px(72.0))
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_secondary)
                        .child("AAA"),
                )
                .child(
                    div()
                        .text_size(px(11.5))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_secondary)
                        .child("Large text"),
                ),
        )
        .children(rows)
}
