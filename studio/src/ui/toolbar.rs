use crate::theme::ResolvedColorMode;
use crate::ui::app::{StatusKind, StudioApp, StudioView};
use crate::ui::theme_chrome::{MONO_FONT, WorkbenchChrome};
use gpui::{Context, FontWeight, IntoElement, div, prelude::*, px};

pub fn render_toolbar(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let preset_label = app.active_preset_label();
    let mode_label = match app.tokens.active_mode {
        ResolvedColorMode::Dark => "Dark",
        ResolvedColorMode::Light => "Light",
    };

    let status_el = app.status.as_ref().map(|banner| {
        let text_color = match banner.kind {
            StatusKind::Neutral => chrome.text_secondary,
            StatusKind::Success => chrome.status_ok,
            StatusKind::Warning => chrome.status_warn,
            StatusKind::Error => chrome.status_err,
        };
        div()
            .flex_shrink(1.0)
            .min_w_0()
            .px_2p5()
            .h(px(26.0))
            .rounded(px(6.0))
            .bg(chrome.control)
            .border_1()
            .border_color(chrome.hairline)
            .flex()
            .items_center()
            .max_w(px(260.0))
            .overflow_hidden()
            .child(
                div()
                    .text_size(px(12.0))
                    .text_color(text_color)
                    .truncate()
                    .child(banner.message.clone()),
            )
    });

    div()
        .h(px(44.0))
        .w_full()
        .px_3()
        .bg(chrome.rail)
        .border_b_1()
        .border_color(chrome.hairline)
        .flex()
        .items_center()
        .justify_between()
        .gap_3()
        .child(
            div()
                .flex_shrink_0()
                .flex()
                .items_center()
                .gap_2p5()
                .child(
                    div()
                        .text_size(px(14.0))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.text_primary)
                        .child("ChromeOS Studio"),
                )
                .child(
                    div()
                        .px_2()
                        .h(px(22.0))
                        .rounded(px(5.0))
                        .bg(chrome.control)
                        .border_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .text_size(px(11.0))
                        .text_color(chrome.text_secondary)
                        .child(preset_label),
                )
                .child(
                    div()
                        .px_2()
                        .h(px(22.0))
                        .rounded(px(5.0))
                        .bg(chrome.control)
                        .border_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .font_family(MONO_FONT)
                        .text_size(px(11.0))
                        .text_color(chrome.text_muted)
                        .child(app.tokens.effective_seed.clone()),
                ),
        )
        .child(
            div()
                .flex_shrink_0()
                .flex()
                .items_center()
                .gap_1()
                .p(px(2.0))
                .rounded(px(7.0))
                .bg(chrome.canvas)
                .border_1()
                .border_color(chrome.hairline)
                .child(view_tab_button(
                    "view-live-stage",
                    "Live Stage",
                    app.view == StudioView::LiveStage,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.view = StudioView::LiveStage;
                        cx.notify();
                    }),
                ))
                .child(view_tab_button(
                    "view-tokens",
                    "Tokens",
                    app.view == StudioView::Tokens,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.view = StudioView::Tokens;
                        cx.notify();
                    }),
                ))
                .child(view_tab_button(
                    "view-code-export",
                    "Code Export",
                    app.view == StudioView::CodeExport,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.view = StudioView::CodeExport;
                        this.ensure_export_preview();
                        cx.notify();
                    }),
                )),
        )
        .child(
            div()
                .flex_1()
                .min_w_0()
                .flex()
                .items_center()
                .justify_end()
                .gap_2()
                .children(status_el)
                .child(
                    div()
                        .id("btn-toggle-mode")
                        .flex_shrink_0()
                        .cursor_pointer()
                        .h(px(30.0))
                        .px_2p5()
                        .rounded(px(6.0))
                        .bg(chrome.control)
                        .hover(|s| s.bg(chrome.control_hover))
                        .border_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .text_size(px(12.0))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(chrome.text_primary)
                        .on_click(cx.listener(|this, _, _, cx| {
                            this.toggle_color_mode(cx);
                        }))
                        .child(mode_label),
                )
                .child(
                    div()
                        .id("btn-validate")
                        .flex_shrink_0()
                        .cursor_pointer()
                        .h(px(30.0))
                        .px_3()
                        .rounded(px(6.0))
                        .bg(chrome.control)
                        .hover(|s| s.bg(chrome.control_hover))
                        .border_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .text_size(px(12.0))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(chrome.text_primary)
                        .on_click(cx.listener(|this, _, _, cx| {
                            this.validate_current(cx);
                        }))
                        .child("Validate"),
                )
                .child(
                    div()
                        .id("btn-apply")
                        .flex_shrink_0()
                        .cursor_pointer()
                        .h(px(30.0))
                        .px_3p5()
                        .rounded(px(6.0))
                        .bg(chrome.accent)
                        .hover(|s| s.opacity(0.90))
                        .flex()
                        .items_center()
                        .text_size(px(12.0))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(chrome.on_accent)
                        .on_click(cx.listener(|this, _, _, cx| {
                            this.apply_current(cx);
                        }))
                        .child("Apply"),
                ),
        )
}

fn view_tab_button(
    id: &'static str,
    label: &'static str,
    active: bool,
    chrome: WorkbenchChrome,
    on_click: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    div()
        .id(id)
        .cursor_pointer()
        .h(px(26.0))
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
