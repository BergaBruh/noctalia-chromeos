# ChromeOS Shell

A self-contained Noctalia Shell plugin implementing ChromeOS GM3 (Jelly) desktop surfaces in pure Luau: an asymmetric Status Area bar widget, a compact Quick Settings bubble, a stacked Notification Center, and an in-shell Material Color Utilities (HCT) Theme Customizer with WCAG AA terminal palettes.

## Plugin

| Field | Value |
| --- | --- |
| ID | `bergabruh/chromeos-shell` |
| Entries | Bar widget: `shelf-status`; panels: `quick-settings`, `notifications`, `customizer`; service: `notif-watcher` |

## Usage

Enable the plugin in Noctalia Settings (or via CLI):

```sh
noctalia msg plugins enable bergabruh/chromeos-shell
```

Add the `bergabruh/chromeos-shell:shelf-status` widget to any bar (recommended with `capsule = false`). It renders the ChromeOS Status Area:

- **Notification circle**: opens the grouped Notification Center (`notifications`) and shows unread count or Do Not Disturb state.
- **Date pill**: toggles Noctalia's Calendar panel.
- **Status pill** (clock, Wi-Fi/Ethernet, Bluetooth, battery): left-click opens Quick Settings (`quick-settings`); right-click opens the HCT Theme Customizer (`customizer`).

You can also toggle any panel directly via IPC or bind it to a compositor keybind:

```sh
noctalia msg panel-toggle bergabruh/chromeos-shell:quick-settings
noctalia msg panel-toggle bergabruh/chromeos-shell:notifications
noctalia msg panel-toggle bergabruh/chromeos-shell:customizer
```

Inside **Quick Settings**, click the icon half of a tile to toggle it immediately, or click the text half to open the corresponding control-center tab (or Packet if installed). Use the sliders for PipeWire volume and per-monitor brightness (internal backlight and optional DDC/CI displays).

Inside **Theme Customizer**, pick a preset or custom seed color (or live Wallpaper source), choose a Material Color Scheme (`tonal_spot`, `vibrant`, `neutral`, `expressive`, `static`), Color Spec (`2021` Jelly, `2025` Expressive, `2026` CMF), Light/Dark mode, and blur/radius parameters, then click **Apply**. The built-in Luau HCT compiler generates a Noctalia Format 2 palette (`ChromeOS.json`) with WCAG AA (>= 4.5:1) ANSI terminal colors and reloads Noctalia without altering your bar layout. When the native `noctalia-chromeos-studio` binary is built or installed, a **Visual Studio** button also appears in the header automatically.

## Settings

| Setting | Type | Default | Description |
| --- | --- | --- | --- |
| `show_date_pill` | `bool` | `true` | Display the paired asymmetric Date pill beside the Status Area pill in horizontal bars. |
| `show_media_card` | `bool` | `true` | Show the active MPRIS media player card inside Quick Settings when media is playing. |
| `show_battery_pill` | `bool` | `true` | Show the harmonized battery status pill in the Quick Settings footer when a battery is detected. |
| `highlight_border` | `bool` | `true` | Draw ChromeOS 1px outer contrast + 1px inner specular highlight borders around panels. |

## IPC

Send plugin events with `noctalia msg plugin`:

```sh
noctalia msg plugin bergabruh/chromeos-shell:shelf-status all refresh
noctalia msg plugin bergabruh/chromeos-shell:shelf-status all toggle-qs
noctalia msg plugin bergabruh/chromeos-shell:shelf-status all toggle-customizer
noctalia msg plugin bergabruh/chromeos-shell:notifications all refresh
noctalia msg plugin bergabruh/chromeos-shell:customizer all reload
noctalia msg plugin bergabruh/chromeos-shell:notif-watcher all sync
```

## Notes

- **Zero required external dependencies**: all core UI and HCT theme compilation run in pure Luau with `noctalia msg` fallbacks.
- **Optional CLI integrations** (auto-detected via `PATH`, skipped gracefully when absent):
  - `wpctl` for low-latency PipeWire volume reads/writes (falls back to `noctalia msg volume-set`).
  - `brightnessctl` for internal laptop backlight control (falls back to `/sys/class/backlight` and `noctalia msg brightness-set`).
  - `ddcutil` and `python3` for optional non-blocking per-monitor DDC/CI brightness sliders on external displays.
  - `nmcli` and `bluetoothctl` for live SSID, Ethernet link, and connected Bluetooth device names.
  - `busctl` (or `dbus-monitor` fallback) inside `notif-watcher` to mirror `org.freedesktop.Notifications.Notify` traffic into plugin data for the live Notification Center.
  - `gdbus` and `packet` (or Flatpak `io.github.nozwock.Packet`) to automatically display an optional Quick Share tile when Packet is installed.
- **Files written**:
  - Plugin data directory: `chromeos-theme.json` (draft config), `live_notifications.json` (captured notification history).
  - Noctalia config directory (only when clicking **Apply** in `customizer`): `palettes/ChromeOS.json`, `chromeos-tokens.json`, and `chromeos-theme.json`.
- **Network access**: none.
