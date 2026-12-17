use gpui::{
    App, Bounds, TitlebarOptions, WindowBounds, WindowOptions, prelude::*, px, size,
};
use gpui_platform::application;
use noctalia_chromeos_studio::ui::app::{CliOptions, StudioApp};

fn main() {
    let cli_opts = CliOptions::parse(std::env::args());

    application().run(move |cx: &mut App| {
        let bounds = Bounds::centered(None, size(px(1280.0), px(820.0)), cx);
        let task = cx.open_window(
            WindowOptions {
                window_bounds: Some(WindowBounds::Windowed(bounds)),
                app_id: Some("noctalia-chromeos-studio".to_string()),
                titlebar: Some(TitlebarOptions {
                    title: Some("ChromeOS Studio".into()),
                    ..Default::default()
                }),
                ..Default::default()
            },
            move |_, cx| cx.new(|cx| StudioApp::new(cli_opts.clone(), cx)),
        );
        cx.spawn(async move |_cx| {
            if let Err(err) = task.await {
                eprintln!("Failed to open studio window: {err:?}");
            }
        })
        .detach();
        cx.activate(true);
    });
}
