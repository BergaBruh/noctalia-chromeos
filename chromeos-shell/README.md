# ChromeOS Shell

**English** | [Русский](README.ru.md)

A self-contained Noctalia Shell plugin implementing ChromeOS GM3 (Jelly) desktop surfaces in pure Luau: an asymmetric Status Area bar widget, a content-sized Quick Settings bubble, a stacked Notification Center, and an in-shell Material Color Utilities (HCT) Theme Customizer with `2021` (Jelly) / `2025` (Expressive) / `2026` (CMF) specs and WCAG AA terminal palettes.

## Plugin

| Field | Value |
| --- | --- |
| ID | `bergabruh/chromeos-shell` |
| Entries | Bar widget: `shelf-status`; panels: `quick-settings`, `notifications`, `customizer`; service: `notif-watcher` |

## Usage

Install from the repository Git source and enable the plugin in Noctalia Settings (or via CLI):

```sh
noctalia msg plugins source add chromeos git https://github.com/BergaBruh/noctalia-chromeos
noctalia msg plugins enable bergabruh/chromeos-shell
```

Add the `bergabruh/chromeos-shell:shelf-status` widget to any bar (recommended with `capsule = false`; if grouped inside a bar `capsule_group`, use `capsule_thickness = 0.79` with group `padding = 3.0` for concentric 32 px pills). It renders the ChromeOS Status Area:

- **Notification circle**: opens the grouped Notification Center (`notifications`) and shows unread count or Do Not Disturb state.
- **Date pill**: toggles Noctalia's Calendar panel.
- **Status pill** (clock, Wi-Fi/Ethernet, Bluetooth, battery): left-click opens Quick Settings (`quick-settings`); right-click opens the HCT Theme Customizer (`customizer`).

You can also toggle any panel directly via IPC or bind it to a compositor keybind:

```sh
noctalia msg panel-toggle bergabruh/chromeos-shell:quick-settings
noctalia msg panel-toggle bergabruh/chromeos-shell:notifications
noctalia msg panel-toggle bergabruh/chromeos-shell:customizer
```

### Quick Settings (`quick-settings`)

- Click the icon half of a tile to toggle it immediately, or click the text half to open the corresponding control-center tab (or Packet if installed).
- Combines **Wi-Fi and Ethernet (LAN)** state with instant Status Area sync.
- Provides PipeWire **volume** and **per-monitor brightness** sliders (internal backlight plus optional non-blocking DDC/CI sliders for external monitors).
- Automatically displays a **Quick Share (Packet)** tile when Packet is detected; when absent, the row is omitted and the `height = "content"` bubble shrinks cleanly.

### Theme Customizer (`customizer`)

- Pick a preset or switch **Color Source** between **Seed Hex** and live **Wallpaper**.
- In **Seed Hex** mode, pick any seed color, Material Color Scheme (`tonal_spot`, `vibrant`, `neutral`, `expressive`, `static`), Color Spec (`2021` Jelly, `2025` Expressive, `2026` CMF), and status harmonization.
- In **Wallpaper** mode, seed-only controls hide automatically and plugin panels follow Noctalia's live `noctalia.getColor()` wallpaper palette.
- Clicking **Apply** compiles `palettes/ChromeOS.json` (Format 2 with WCAG AA `>= 4.5:1` ANSI terminal colors), `chromeos-tokens.json`, and `chromeos-theme.json`, syncs `theme.shell_mode = "follow"` and panel blur/border/radius settings, clears any pinned per-wallpaper favorite theme override for the active wallpaper (preserving the bookmark), reloads Noctalia, runs `templates-apply`, and refreshes all sibling panels without modifying your bar layout.
- When the native `noctalia-chromeos-studio` binary is built or installed, a **Visual Studio** button appears in the header automatically.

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

- **Zero required external dependencies**: all core UI and HCT theme compilation (`~1 ms` warm-started secant solver) run in pure Luau with `noctalia msg` fallbacks.
- **Optional CLI integrations** (auto-detected via `PATH`, skipped gracefully when absent):
  - `wpctl` for low-latency PipeWire volume reads/writes (falls back to `noctalia msg volume-set`).
  - `brightnessctl` for internal laptop backlight control (falls back to `/sys/class/backlight` and `noctalia msg brightness-set`).
  - `ddcutil` and `python3` for optional non-blocking per-monitor DDC/CI brightness sliders on external displays.
  - `nmcli` and `bluetoothctl` for live SSID, Ethernet link, and connected Bluetooth device names.
  - `busctl` (or `dbus-monitor` fallback) inside `notif-watcher` to mirror `org.freedesktop.Notifications.Notify` traffic into plugin data for the live Notification Center.
  - `gdbus` and `packet` (or Flatpak `io.github.nozwock.Packet`) to automatically display an optional Quick Share tile when Packet is installed.
- **Files written**:
  - Plugin data directory: `chromeos-theme.json` (draft config), `ddc-displays.json` (cached DDC/CI display list), `live_notifications.json` (captured notification history), `notification_state.json`.
  - Noctalia config directory (only when clicking **Apply** in `customizer`): `palettes/ChromeOS.json`, `chromeos-tokens.json`, and `chromeos-theme.json`.
  - Noctalia state directory (only when clicking **Apply** in `customizer` while the active wallpaper has a pinned favorite theme override): removes only the theme override keys from the active wallpaper's `[[wallpaper.favorite]]` entry in `settings.toml` so global theme changes take effect.
- **Network access**: none.
