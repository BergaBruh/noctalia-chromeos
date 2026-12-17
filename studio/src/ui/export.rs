use crate::ui::app::{ExportTab, StudioApp};
use crate::ui::theme_chrome::{MONO_FONT, WorkbenchChrome};
use gpui::{Context, FontWeight, IntoElement, SharedString, div, prelude::*, px};

pub fn render_code_export(
    app: &StudioApp,
    chrome: WorkbenchChrome,
    cx: &mut Context<StudioApp>,
) -> impl IntoElement {
    let active_tab = app.export_tab;
    let (filename, content) = app.current_export_content();

    let tab_bar = div()
        .h(px(40.0))
        .px_4()
        .bg(chrome.rail)
        .border_b_1()
        .border_color(chrome.hairline)
        .flex()
        .items_center()
        .justify_between()
        .gap_3()
        .child(
            div()
                .flex()
                .items_center()
                .gap_1p5()
                .child(export_tab_btn(
                    "export-theme-json",
                    "chromeos-theme.json",
                    active_tab == ExportTab::ThemeJson,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.export_tab = ExportTab::ThemeJson;
                        cx.notify();
                    }),
                ))
                .child(export_tab_btn(
                    "export-noctalia-toml",
                    "90-chromeos.toml",
                    active_tab == ExportTab::NoctaliaToml,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.export_tab = ExportTab::NoctaliaToml;
                        this.ensure_export_preview();
                        cx.notify();
                    }),
                ))
                .child(export_tab_btn(
                    "export-niri-kdl",
                    "chromeos-blur.kdl",
                    active_tab == ExportTab::NiriKdl,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.export_tab = ExportTab::NiriKdl;
                        this.ensure_export_preview();
                        cx.notify();
                    }),
                ))
                .child(export_tab_btn(
                    "export-palette-json",
                    "palette.json",
                    active_tab == ExportTab::PaletteJson,
                    chrome,
                    cx.listener(|this, _, _, cx| {
                        this.export_tab = ExportTab::PaletteJson;
                        this.ensure_export_preview();
                        cx.notify();
                    }),
                )),
        )
        .child(
            div()
                .flex()
                .items_center()
                .gap_2()
                .child(
                    div()
                        .id("export-refresh")
                        .cursor_pointer()
                        .h(px(26.0))
                        .px_2p5()
                        .rounded(px(6.0))
                        .bg(chrome.control)
                        .hover(|s| s.bg(chrome.control_hover))
                        .border_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .items_center()
                        .text_size(px(11.5))
                        .text_color(chrome.text_secondary)
                        .on_click(cx.listener(|this, _, _, cx| {
                            this.refresh_export_preview();
                            cx.notify();
                        }))
                        .child("Refresh"),
                )
                .child(
                    div()
                        .id("export-copy")
                        .cursor_pointer()
                        .h(px(26.0))
                        .px_3()
                        .rounded(px(6.0))
                        .bg(chrome.accent)
                        .flex()
                        .items_center()
                        .text_size(px(11.5))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(gpui::rgb(0xffffff))
                        .on_click(cx.listener(|this, _, _, cx| {
                            this.copy_export_to_clipboard(cx);
                        }))
                        .child(format!("Copy {filename}")),
                ),
        );

    let line_rows = content.lines().enumerate().map(|(idx, line)| {
        let line_no = format!("{:>4}", idx + 1);
        let line_str = if line.is_empty() {
            " ".to_string()
        } else {
            line.to_string()
        };
        div()
            .w_full()
            .flex()
            .items_start()
            .gap_3()
            .child(
                div()
                    .w(px(38.0))
                    .flex_shrink_0()
                    .font_family(MONO_FONT)
                    .text_size(px(12.0))
                    .line_height(px(18.0))
                    .text_color(chrome.text_muted)
                    .child(line_no),
            )
            .child(
                div()
                    .flex_1()
                    .min_w_0()
                    .font_family(MONO_FONT)
                    .text_size(px(12.0))
                    .line_height(px(18.0))
                    .text_color(chrome.text_primary)
                    .child(line_str),
            )
            .into_any_element()
    });

    let error_banner = app.export_error.as_ref().map(|err| {
        div()
            .mx_4()
            .mt_3()
            .px_3()
            .py_2()
            .rounded(px(6.0))
            .bg(chrome.control)
            .border_1()
            .border_color(chrome.status_err)
            .font_family(MONO_FONT)
            .text_size(px(11.5))
            .text_color(chrome.status_err)
            .child(err.clone())
    });

    div()
        .flex_1()
        .min_h_0()
        .bg(chrome.canvas)
        .flex()
        .flex_col()
        .child(tab_bar)
        .children(error_banner)
        .child(
            div()
                .id("code-export-scroll")
                .flex_1()
                .min_h_0()
                .overflow_y_scroll()
                .p_4()
                .child(
                    div()
                        .w_full()
                        .p_3p5()
                        .rounded(px(8.0))
                        .bg(chrome.rail)
                        .border_1()
                        .border_color(chrome.hairline)
                        .flex()
                        .flex_col()
                        .children(line_rows),
                ),
        )
}

fn export_tab_btn(
    id: &'static str,
    label: &'static str,
    active: bool,
    chrome: WorkbenchChrome,
    on_click: impl Fn(&gpui::ClickEvent, &mut gpui::Window, &mut gpui::App) + 'static,
) -> impl IntoElement {
    div()
        .id(SharedString::from(id))
        .cursor_pointer()
        .h(px(26.0))
        .px_2p5()
        .rounded(px(6.0))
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
        .font_family(MONO_FONT)
        .text_size(px(11.5))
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
