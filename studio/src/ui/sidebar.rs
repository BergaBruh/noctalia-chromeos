use crate::hct::{ColorScheme, ColorSpecVersion, hex_to_rgb, hex_to_u32, rgb_to_hct};
use crate::theme::{ColorSource, ShelfDensity, ShelfPosition, ShelfStyle};
use crate::ui::app::StudioApp;
use crate::ui::theme_chrome::{MONO_FONT, SEED_SWATCHES, UI_FONT, WorkbenchChrome};
use gpui::{Context, FontWeight, IntoElement, SharedString, div, prelude::*, px, rgb};

pub fn render_sidebar(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    div()
        .id("inspector-rail")
        .w(px(304.0))
        .h_full()
        .bg(chrome.rail)
        .border_r_1()
        .border_color(chrome.hairline)
        .overflow_y_scroll()
        .flex()
        .flex_col()
        .child(render_presets_section(app, chrome, cx))
        .child(render_color_section(app, chrome, cx))
        .child(render_materials_section(app, chrome, cx))
        .child(render_geometry_shelf_section(app, chrome, cx))
        .child(render_typography_section(app, chrome, cx))
}

fn section_container(
    title: &'static str,
    chrome: WorkbenchChrome,
    children: impl IntoIterator<Item = gpui::AnyElement>,
) -> gpui::Div {
    div()
        .w_full()
        .px_3p5()
        .py_3()
        .border_b_1()
        .border_color(chrome.hairline)
        .flex()
        .flex_col()
        .gap_2p5()
        .child(
            div()
                .text_size(px(12.0))
                .font_weight(FontWeight::SEMIBOLD)
                .text_color(chrome.text_primary)
                .child(title),
        )
        .children(children)
}

fn render_presets_section(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let active_preset = app.theme.preset.as_deref().unwrap_or("");
    let buttons = app.presets.iter().map(|entry| {
        let id = entry.id;
        let is_active = active_preset == id;
        let swatch_color = hex_to_u32(&entry.theme.color.seed_color)
            .map(rgb)
            .unwrap_or(chrome.accent);

        div()
            .id(SharedString::from(format!("preset-{id}")))
            .cursor_pointer()
            .h(px(30.0))
            .px_2p5()
            .rounded(px(6.0))
            .bg(if is_active {
                chrome.accent_subtle
            } else {
                chrome.control
            })
            .hover(|s| {
                if is_active {
                    s
                } else {
                    s.bg(chrome.control_hover)
                }
            })
            .border_1()
            .border_color(if is_active {
                chrome.accent
            } else {
                chrome.hairline
            })
            .flex()
            .items_center()
            .gap_2()
            .on_click(cx.listener(move |this, _, _, cx| {
                this.select_preset(id, cx);
            }))
            .child(
                div()
                    .size(px(10.0))
                    .rounded(px(3.0))
                    .bg(swatch_color),
            )
            .child(
                div()
                    .text_size(px(12.0))
                    .font_weight(if is_active {
                        FontWeight::SEMIBOLD
                    } else {
                        FontWeight::NORMAL
                    })
                    .text_color(if is_active {
                        chrome.accent
                    } else {
                        chrome.text_primary
                    })
                    .truncate()
                    .child(entry.label),
            )
            .into_any_element()
    });

    section_container(
        "Presets",
        chrome,
        [div()
            .grid()
            .grid_cols(2)
            .gap_1p5()
            .children(buttons)
            .into_any_element()],
    )
}

fn render_color_section(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let current_seed = app.tokens.effective_seed.clone();
    let hct = hex_to_rgb(&current_seed)
        .map(rgb_to_hct)
        .unwrap_or(app.tokens.seed_hct);

    let swatches = SEED_SWATCHES.iter().map(|&(hex, _name)| {
        let selected = current_seed.eq_ignore_ascii_case(hex);
        let swatch_rgb = hex_to_u32(hex).map(rgb).unwrap_or(chrome.accent);
        div()
            .id(SharedString::from(format!("swatch-{hex}")))
            .cursor_pointer()
            .size(px(28.0))
            .rounded(px(6.0))
            .bg(swatch_rgb)
            .border_2()
            .border_color(if selected {
                chrome.text_primary
            } else {
                chrome.hairline
            })
            .hover(|s| s.opacity(0.90))
            .on_click(cx.listener(move |this, _, _, cx| {
                this.set_seed_hex(hex, cx);
            }))
            .into_any_element()
    });

    let hex_box = div()
        .id("seed-hex-input")
        .cursor_pointer()
        .h(px(30.0))
        .px_2p5()
        .rounded(px(6.0))
        .bg(chrome.control)
        .border_1()
        .border_color(if app.seed_editing {
            chrome.accent
        } else {
            chrome.hairline
        })
        .flex()
        .items_center()
        .justify_between()
        .on_click(cx.listener(|this, _, window, cx| {
            this.seed_editing = true;
            this.seed_input = this.theme.color.seed_color.clone();
            window.focus(&this.focus_handle, cx);
            cx.notify();
        }))
        .child(
            div()
                .flex()
                .items_center()
                .gap_2()
                .child(
                    div()
                        .size(px(14.0))
                        .rounded(px(4.0))
                        .bg(hex_to_u32(&current_seed).map(rgb).unwrap_or(chrome.accent))
                        .border_1()
                        .border_color(chrome.hairline),
                )
                .child(
                    div()
                        .font_family(MONO_FONT)
                        .text_size(px(12.0))
                        .text_color(chrome.text_primary)
                        .child(if app.seed_editing {
                            format!("{}_", app.seed_input)
                        } else {
                            current_seed.clone()
                        }),
                ),
        )
        .child(
            div()
                .text_size(px(11.0))
                .text_color(chrome.text_muted)
                .child(if app.seed_editing { "Enter" } else { "Edit hex" }),
        )
        .into_any_element();

    let hct_readout = div()
        .flex()
        .flex_col()
        .gap_1p5()
        .child(stepper_row(
            "hct-hue",
            "Hue",
            format!("{:>5.1}°", hct.hue),
            chrome,
            cx.listener(|this, _, _, cx| this.adjust_seed_hct(-10.0, 0.0, 0.0, cx)),
            cx.listener(|this, _, _, cx| this.adjust_seed_hct(10.0, 0.0, 0.0, cx)),
        ))
        .child(stepper_row(
            "hct-chroma",
            "Chroma",
            format!("{:>5.1}", hct.chroma),
            chrome,
            cx.listener(|this, _, _, cx| this.adjust_seed_hct(0.0, -5.0, 0.0, cx)),
            cx.listener(|this, _, _, cx| this.adjust_seed_hct(0.0, 5.0, 0.0, cx)),
        ))
        .child(stepper_row(
            "hct-tone",
            "Tone",
            format!("{:>5.1}", hct.tone),
            chrome,
            cx.listener(|this, _, _, cx| this.adjust_seed_hct(0.0, 0.0, -4.0, cx)),
            cx.listener(|this, _, _, cx| this.adjust_seed_hct(0.0, 0.0, 4.0, cx)),
        ))
        .into_any_element();

    let schemes = ColorScheme::ALL.iter().map(|&scheme| {
        let active = app.theme.color.scheme == scheme;
        pill_option(
            SharedString::from(format!("scheme-{}", scheme.as_str())),
            scheme.display_name(),
            active,
            chrome,
            cx.listener(move |this, _, _, cx| this.set_scheme(scheme, cx)),
        )
        .into_any_element()
    });

    let spec_pills = ColorSpecVersion::ALL.iter().map(|&spec| {
        let active = app.theme.color.spec_version == spec;
        pill_option(
            SharedString::from(format!("spec-{}", spec.as_str())),
            spec.display_name(),
            active,
            chrome,
            cx.listener(move |this, _, _, cx| this.set_spec_version(spec, cx)),
        )
        .into_any_element()
    });

    let spec_row = div()
        .flex()
        .flex_col()
        .gap_1p5()
        .child(
            div()
                .text_size(px(12.0))
                .text_color(chrome.text_secondary)
                .child("Color Spec"),
        )
        .child(div().flex().flex_wrap().gap_1p5().children(spec_pills))
        .into_any_element();

    let source_row = div()
        .flex()
        .items_center()
        .justify_between()
        .gap_2()
        .child(
            div()
                .text_size(px(12.0))
                .text_color(chrome.text_secondary)
                .child("Source"),
        )
        .child(
            div()
                .flex()
                .gap_1()
                .child(pill_option(
                    "source-seed".into(),
                    "Seed",
                    app.theme.color.source == ColorSource::Static,
                    chrome,
                    cx.listener(|this, _, _, cx| this.set_color_source(ColorSource::Static, cx)),
                ))
                .child(pill_option(
                    "source-wallpaper".into(),
                    "Wallpaper",
                    app.theme.color.source == ColorSource::Wallpaper,
                    chrome,
                    cx.listener(|this, _, _, cx| this.set_color_source(ColorSource::Wallpaper, cx)),
                )),
        )
        .into_any_element();

    section_container(
        "Color & HCT",
        chrome,
        [
            div().flex().items_center().justify_between().gap_1p5().children(swatches).into_any_element(),
            hex_box,
            hct_readout,
            div()
                .flex()
                .flex_col()
                .gap_1p5()
                .child(
                    div()
                        .text_size(px(12.0))
                        .text_color(chrome.text_secondary)
                        .child("Scheme"),
                )
                .child(div().flex().flex_wrap().gap_1p5().children(schemes))
                .into_any_element(),
            spec_row,
            source_row,
        ],
    )
}

fn render_materials_section(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    section_container(
        "Materials & Blur",
        chrome,
        [
            toggle_row(
                "toggle-blur",
                "Backdrop blur",
                app.theme.material.blur_enabled,
                chrome,
                cx.listener(|this, _, _, cx| this.toggle_blur(cx)),
            )
            .into_any_element(),
            stepper_row(
                "step-blur-sigma",
                "Blur sigma",
                format!("{:>2.0} px", app.theme.material.blur_sigma),
                chrome,
                cx.listener(|this, _, _, cx| this.step_blur_sigma(-2.0, cx)),
                cx.listener(|this, _, _, cx| this.step_blur_sigma(2.0, cx)),
            )
            .into_any_element(),
            stepper_row(
                "step-surface-opacity",
                "Surface opacity",
                format!("{:.2}", app.theme.material.surface_opacity),
                chrome,
                cx.listener(|this, _, _, cx| this.step_surface_opacity(-0.02, cx)),
                cx.listener(|this, _, _, cx| this.step_surface_opacity(0.02, cx)),
            )
            .into_any_element(),
            toggle_row(
                "toggle-highlight-border",
                "HighlightBorder",
                app.theme.material.highlight_border.enabled,
                chrome,
                cx.listener(|this, _, _, cx| this.toggle_highlight_border(cx)),
            )
            .into_any_element(),
        ],
    )
}

fn render_geometry_shelf_section(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let density_row = div()
        .flex()
        .flex_col()
        .gap_1p5()
        .child(
            div()
                .text_size(px(12.0))
                .text_color(chrome.text_secondary)
                .child("Shelf density"),
        )
        .child(
            div()
                .flex()
                .gap_1p5()
                .child(pill_option(
                    "density-compact".into(),
                    "Compact",
                    app.theme.shelf.density == ShelfDensity::Dense,
                    chrome,
                    cx.listener(|this, _, _, cx| this.set_shelf_density(ShelfDensity::Dense, cx)),
                ))
                .child(pill_option(
                    "density-standard".into(),
                    "Standard",
                    app.theme.shelf.density == ShelfDensity::SemiDense,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.set_shelf_density(ShelfDensity::SemiDense, cx)
                    }),
                ))
                .child(pill_option(
                    "density-comfortable".into(),
                    "Comfort",
                    app.theme.shelf.density == ShelfDensity::Comfortable,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.set_shelf_density(ShelfDensity::Comfortable, cx)
                    }),
                )),
        )
        .into_any_element();

    let pos_row = div()
        .flex()
        .items_center()
        .justify_between()
        .gap_2()
        .child(
            div()
                .text_size(px(12.0))
                .text_color(chrome.text_secondary)
                .child("Position"),
        )
        .child(
            div()
                .flex()
                .gap_1()
                .child(pill_option(
                    "pos-bottom".into(),
                    "Bottom",
                    app.theme.shelf.position == ShelfPosition::Bottom,
                    chrome,
                    cx.listener(|this, _, _, cx| this.set_shelf_position(ShelfPosition::Bottom, cx)),
                ))
                .child(pill_option(
                    "pos-left".into(),
                    "Left",
                    app.theme.shelf.position == ShelfPosition::Left,
                    chrome,
                    cx.listener(|this, _, _, cx| this.set_shelf_position(ShelfPosition::Left, cx)),
                ))
                .child(pill_option(
                    "pos-right".into(),
                    "Right",
                    app.theme.shelf.position == ShelfPosition::Right,
                    chrome,
                    cx.listener(|this, _, _, cx| this.set_shelf_position(ShelfPosition::Right, cx)),
                )),
        )
        .into_any_element();

    section_container(
        "Geometry & Shelf",
        chrome,
        [
            stepper_row(
                "step-radius-scale",
                "Radius scale",
                format!("{:.2}x", app.theme.geometry.radius_scale),
                chrome,
                cx.listener(|this, _, _, cx| this.step_radius_scale(-0.05, cx)),
                cx.listener(|this, _, _, cx| this.step_radius_scale(0.05, cx)),
            )
            .into_any_element(),
            stepper_row(
                "step-window-radius",
                "Window radius",
                format!("{:>2} px", app.theme.geometry.window_corner_radius),
                chrome,
                cx.listener(|this, _, _, cx| this.step_window_corner_radius(-2, cx)),
                cx.listener(|this, _, _, cx| this.step_window_corner_radius(2, cx)),
            )
            .into_any_element(),
            density_row,
            pos_row,
            toggle_row(
                "toggle-floating-shelf",
                "Floating shelf",
                app.theme.shelf.style == ShelfStyle::Floating,
                chrome,
                cx.listener(|this, _, _, cx| this.toggle_shelf_floating(cx)),
            )
            .into_any_element(),
        ],
    )
}

fn render_typography_section(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let current_font = app.theme.typography.ui_family.clone();
    let dropdown_open = app.font_dropdown_open;

    let trigger = div()
        .id("font-family-dropdown-trigger")
        .cursor_pointer()
        .w_full()
        .h(px(30.0))
        .px_2p5()
        .rounded(px(6.0))
        .bg(chrome.control)
        .hover(|s| s.bg(chrome.control_hover))
        .border_1()
        .border_color(if dropdown_open {
            chrome.accent
        } else {
            chrome.hairline
        })
        .flex()
        .items_center()
        .justify_between()
        .gap_2()
        .on_click(cx.listener(|this, _, _, cx| this.toggle_font_dropdown(cx)))
        .child(
            div()
                .text_size(px(12.0))
                .text_color(chrome.text_primary)
                .truncate()
                .child(current_font.clone()),
        )
        .child(
            div()
                .font_family(MONO_FONT)
                .text_size(px(11.0))
                .text_color(chrome.text_muted)
                .child(if dropdown_open { "^" } else { "v" }),
        );

    let mut children: Vec<gpui::AnyElement> = vec![
        div()
            .flex()
            .flex_col()
            .gap_1()
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .text_size(px(11.0))
                            .text_color(chrome.text_muted)
                            .child("Font family"),
                    )
                    .child(
                        div()
                            .font_family(MONO_FONT)
                            .text_size(px(10.0))
                            .text_color(chrome.text_muted)
                            .child(format!("{} installed", app.font_families.len())),
                    ),
            )
            .child(trigger)
            .into_any_element(),
    ];

    if dropdown_open {
        let items = app.font_families.iter().enumerate().map(|(idx, family)| {
            let active = *family == current_font;
            let family_owned = family.clone();
            div()
                .id(SharedString::from(format!("font-opt-{idx}")))
                .cursor_pointer()
                .w_full()
                .min_h(px(26.0))
                .px_2p5()
                .py_1()
                .rounded(px(4.0))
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
                .justify_between()
                .gap_2()
                .on_click(cx.listener(move |this, _, _, cx| {
                    this.set_font_family(&family_owned, cx);
                }))
                .child(
                    div()
                        .font_family(UI_FONT)
                        .text_size(px(11.5))
                        .font_weight(if active {
                            FontWeight::SEMIBOLD
                        } else {
                            FontWeight::NORMAL
                        })
                        .text_color(if active {
                            chrome.accent
                        } else {
                            chrome.text_primary
                        })
                        .truncate()
                        .child(family.clone()),
                )
                .when(active, |el| {
                    el.child(
                        div()
                            .font_family(MONO_FONT)
                            .text_size(px(10.5))
                            .text_color(chrome.accent)
                            .child("*"),
                    )
                })
                .into_any_element()
        });

        children.push(
            div()
                .id("font-family-dropdown-list")
                .w_full()
                .max_h(px(220.0))
                .overflow_y_scroll()
                .p_1()
                .rounded(px(6.0))
                .bg(chrome.canvas)
                .border_1()
                .border_color(chrome.hairline)
                .flex()
                .flex_col()
                .gap_0p5()
                .children(items)
                .into_any_element(),
        );
    }

    children.push(
        stepper_row(
            "step-ui-scale",
            "UI scale",
            format!("{:.2}x", app.theme.typography.scale),
            chrome,
            cx.listener(|this, _, _, cx| this.step_ui_scale(-0.05, cx)),
            cx.listener(|this, _, _, cx| this.step_ui_scale(0.05, cx)),
        )
        .into_any_element(),
    );

    section_container("Typography", chrome, children)
}

fn pill_option(
    id: SharedString,
    label: &'static str,
    active: bool,
    chrome: WorkbenchChrome,
    on_click: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    div()
        .id(id)
        .cursor_pointer()
        .h(px(26.0))
        .px_2p5()
        .rounded(px(5.0))
        .bg(if active {
            chrome.accent_subtle
        } else {
            chrome.control
        })
        .hover(|s| {
            if active {
                s
            } else {
                s.bg(chrome.control_hover)
            }
        })
        .border_1()
        .border_color(if active {
            chrome.accent
        } else {
            chrome.hairline
        })
        .flex()
        .items_center()
        .text_size(px(11.5))
        .font_weight(if active {
            FontWeight::SEMIBOLD
        } else {
            FontWeight::NORMAL
        })
        .text_color(if active {
            chrome.accent
        } else {
            chrome.text_secondary
        })
        .on_click(on_click)
        .child(label)
}

fn toggle_row(
    id: &'static str,
    label: &'static str,
    enabled: bool,
    chrome: WorkbenchChrome,
    on_click: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    div()
        .id(id)
        .cursor_pointer()
        .h(px(30.0))
        .flex()
        .items_center()
        .justify_between()
        .on_click(on_click)
        .child(
            div()
                .text_size(px(12.0))
                .text_color(chrome.text_secondary)
                .child(label),
        )
        .child(
            div()
                .w(px(36.0))
                .h(px(20.0))
                .rounded(px(10.0))
                .px(px(2.0))
                .bg(if enabled {
                    chrome.accent
                } else {
                    chrome.control
                })
                .border_1()
                .border_color(if enabled {
                    chrome.accent
                } else {
                    chrome.hairline
                })
                .flex()
                .items_center()
                .justify_end()
                .when(!enabled, |s| s.justify_start())
                .child(
                    div()
                        .size(px(14.0))
                        .rounded(px(7.0))
                        .bg(if enabled {
                            chrome.on_accent
                        } else {
                            chrome.text_muted
                        }),
                ),
        )
}

fn stepper_row(
    id_prefix: &'static str,
    label: &'static str,
    value_text: String,
    chrome: WorkbenchChrome,
    on_dec: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
    on_inc: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    div()
        .h(px(30.0))
        .flex()
        .items_center()
        .justify_between()
        .gap_2()
        .child(
            div()
                .text_size(px(12.0))
                .text_color(chrome.text_secondary)
                .child(label),
        )
        .child(
            div()
                .flex()
                .items_center()
                .gap_1()
                .child(
                    div()
                        .id(SharedString::from(format!("{id_prefix}-dec")))
                        .cursor_pointer()
                        .size(px(24.0))
                        .rounded(px(5.0))
                        .bg(chrome.control)
                        .hover(|s| s.bg(chrome.control_hover))
                        .border_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .justify_center()
                        .text_size(px(13.0))
                        .text_color(chrome.text_primary)
                        .on_click(on_dec)
                        .child("-"),
                )
                .child(
                    div()
                        .w(px(62.0))
                        .text_center()
                        .font_family(MONO_FONT)
                        .text_size(px(11.5))
                        .text_color(chrome.text_primary)
                        .child(value_text),
                )
                .child(
                    div()
                        .id(SharedString::from(format!("{id_prefix}-inc")))
                        .cursor_pointer()
                        .size(px(24.0))
                        .rounded(px(5.0))
                        .bg(chrome.control)
                        .hover(|s| s.bg(chrome.control_hover))
                        .border_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .justify_center()
                        .text_size(px(13.0))
                        .text_color(chrome.text_primary)
                        .on_click(on_inc)
                        .child("+"),
                ),
        )
}
