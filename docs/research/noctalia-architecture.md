# Noctalia v5.6.0 Environment & Architecture Scout Report

> **Target repository:** `/home/bergamot/Documents/noctalia-chromeos`  
> **Scope:** Local machine environment inventory, Noctalia Shell v5 official architecture, ChromeOS GM3/Jelly integration path, visual editor gap analysis, and recommended repository layout for parallel implementation.

---

## Executive Summary

1. **Critical Platform Finding — Noctalia v5 is Native C++ + Luau, NOT Quickshell/QML:**  
   This machine runs **Noctalia `v5.6.0`** (`/usr/bin/noctalia`, Arch package `noctalia 5.6.0-1`) on **Niri `26.04`**. In v5, Noctalia completely replaced its legacy Quickshell/QML v4 codebase with a native **C++20 / Wayland / OpenGL ES / Cairo / Pango** shell and an embedded **Luau plugin runtime**. `/usr/local/bin/qs` (`noctalia-qs 0.0.12`) is an unused pre-v5 leftover; no QML code is loaded by the running shell.
2. **Optimal Integration Path — Declarative Config + Palette v2 + Luau Plugin Bundle + Niri Blur:**  
   No C++ fork of Noctalia is required. A clean ChromeOS GM3/Jelly port combines:
   - **Palette Format 2 JSON** (`~/.config/noctalia/palettes/ChromeOS-*.json`) generated from an HCT/Monet pipeline + `noctalia theme --theme-json` for full 56-token app theming (GTK3/4, Qt, Niri, Chromium, terminals).
   - **Noctalia drop-in TOML** (e.g., `~/.config/noctalia/90-chromeos.toml`) configuring a 48px bottom Shelf bar with `compositor_blur = true`, Status Area `[[bar.<name>.capsule_group]]`, floating Bubble Launcher (`app_grid = true`), and bottom-right Notifications.
   - **Noctalia v5 Luau Plugin (`chromeos-shell`)** implementing ChromeOS-specific UI surfaces that differ structurally from Noctalia's defaults—most notably the **ChromeOS Quick Settings Bubble** (`[[panel]]` with 2-column `FeatureTile`s, `primary_container` active morphing, pill sliders, dual-stroke `HighlightBorder`), an optional **ChromeOS Notification Center bubble**, a **Shelf Status Pill widget** (`[[widget]]`), and an **in-shell Quick Customizer panel**.
   - **Niri 26.04 Blur & Window Chrome snippet** (`~/.config/niri/chromeos.kdl`) enabling `ext-background-effects` blur (`xray false`) and rounded window geometry.
3. **Visual Editor Recommendation — Two-Tier Editor Over a Shared `chromeos-theme.json` Schema:**  
   Noctalia already ships a 454-control native Settings GUI, drag-and-drop Bar/Capsule Group editor, Palette Inspector, and a community `palette-creator` Luau plugin. However, it lacks an HCT seed-to-palette ChromeOS scheme generator, a unified single-screen ChromeOS preset editor spanning Noctalia + Niri, and a side-by-side multi-component desktop preview. Build a **shared `chromeos-theme.json` schema + compiler** consumed by both:
   - a **Local Web Visual Studio** (rich live preview of Shelf + Quick Settings + Notifications + Launcher + HCT tonal ramps + WCAG contrast + instant live apply via localhost bridge to `noctalia msg`), and
   - an **In-Shell Luau Quick Customizer `[[panel]]`** (zero-browser quick tweaks using native `ui.colorPicker`, `ui.slider`, `ui.select`, `ui.toggle`).

---

## 1. Local Environment Inventory (Read-Only)

### 1.1 OS, Session & Installed Toolchain

| Component | Status | Exact Version / Path | Notes |
|---|---|---|---|
| **OS** | Installed | Arch Linux (rolling) | `x86_64` |
| **Compositor** | **Running** | **Niri `26.04` (`8ed0da4`)** (`/usr/bin/niri`, `local/niri 26.04-1`) | `WAYLAND_DISPLAY=wayland-1`, `NIRI_SOCKET` active. Supports `ext-background-effects` blur (added in 26.04). |
| **Noctalia** | **Running** | **Noctalia `v5.6.0`** (`/usr/bin/noctalia`, `local/noctalia 5.6.0-1`, PID running as `noctalia`) | Native C++20 binary linked to `libwayland-client`, `libEGL`/`libGLESv2`, `libcairo`, `libpango`, `libharfbuzz`, `libtomlplusplus`, `libsdbus-c++`, `libpipewire`, `libwireplumber`, `libqalculate`. |
| **Quickshell (`qs`)** | Unused leftover | `noctalia-qs 0.0.12` (`/usr/local/bin/qs`) | Pre-v5 artifact; not running and not used by Noctalia v5. |
| **Qt6 / QML** | Installed | `qml6`, `qmllint 1.0` (`/usr/bin/qmllint`) | Unused by Noctalia v5. |
| **`matugen`** | Not installed | `NOT_FOUND` | **Not needed** — Noctalia v5 has built-in HCT palette generation (`noctalia theme`) and a Matugen-compatible `TemplateEngine`. |
| **Python** | Installed | **Python `3.14.10`** (`/usr/bin/python3`) | Available for HCT compiler / CLI / tests / local bridge. |
| **Node / pnpm** | Installed | **Node `v24.20.0`**, **pnpm `12.18.0`**, `npm` (via `fnm`) | Available for Web Visual Studio & TypeScript HCT compiler (`@material/material-color-utilities` or pure TS HCT). |
| **Utilities** | Installed | `git`, `jq` | `hyprctl`, `swaymsg`, `bun` not installed. |
| **Hyprland / Sway** | Not installed | `NOT_FOUND` | Primary target compositor on this machine is **Niri 26.04**. |

### 1.2 Installed Fonts (Typography Readiness)

| Font Family | Installed Locally? | Notes / Recommendation |
|---|---|---|
| `Google Sans` / `Product Sans` | **No** | Proprietary Google font; not installed. |
| `Roboto` (proportional) | **No** | Only `RobotoMono Nerd Font` (monospace) is installed. |
| `Inter` | **No** | Not installed. |
| `Noto Sans` | **Yes** | Currently configured as `[shell].font_family = "Noto Sans"`. Full weight & multilingual coverage (including Cyrillic — user locale is `lang = "ru"`). |
| `Material Symbols Rounded` | **Yes** | Available system-wide for ChromeOS-authentic iconography alongside Noctalia's bundled Tabler icon font (`/usr/share/noctalia/assets/fonts/noctalia-tabler.ttf`). |

> **Font Strategy Note:** Because Noctalia uses Pango + Fontconfig (`[shell].font_family`), `noctalia-chromeos` should default to a Pango fallback stack such as `"Google Sans, Inter, Roboto, Noto Sans, sans-serif"` (or make it selectable in the Visual Editor) and document optional installation of `inter-font` / `ttf-roboto` (or user-supplied Google Sans `.ttf` loaded via `fc-cache` or plugin `noctalia.loadFont()`).

### 1.3 Existing Local Noctalia & Niri Files (Do Not Overwrite Automatically)

- **System assets:** `/usr/share/noctalia/assets/` (`templates/` with 21 built-in app templates, `fonts/noctalia-tabler.ttf` + `tabler.json`, `translations/`, `firefox_theme/`).
- **Local Noctalia source checkout (reference):** `/home/bergamot/.local/share/noctalia-build/noctalia` (git tag `v5.0.1-13-gf81c030d6`, containing `src/`, `docs/user/`, `docs/plugin-api.json`, `example.toml`). Note: installed `/usr/bin/noctalia` is **v5.6.0**, which is 6 minor releases ahead of the local checkout.
- **User hand-written config:** `/home/bergamot/.config/noctalia/config.toml` — currently configures a macOS-inspired top menu bar (`[bar.menu]`, `thickness = 38`, `background_opacity = 0.82`) and floating bottom dock (`[dock]`, `magnification = true`, `radius = 28`).
- **GUI-managed overrides:** `/home/bergamot/.local/state/noctalia/settings.toml` — currently sets:
  - `[theme]`: `source = "wallpaper"`, `wallpaper_scheme = "m3-rainbow"`, `mode = "light"`, `builtin_ids = ["btop", "gtk3", "gtk4", "ghostty", "niri", "qt", "starship"]`, plus 25 community templates (including `chromium-based`, `zen-browser`, `zed`, `discord`, `telegram`).
  - `[shell]`: `font_family = "Noto Sans"`, `lang = "ru"`, `animation.speed = 0.85`, `panel.transparency_mode = "soft"`, `panel.control_center_placement = "floating"`.
  - `[plugins]`: 12 enabled plugins including **`decksters-lab/palette-creator`** (a v5 Luau palette editor plugin located at `~/.local/state/noctalia/plugins/materialized/community/palette-creator/`).
- **Niri config:** `/home/bergamot/.config/niri/config.kdl` autostarting `noctalia --daemon`, binding `Mod+D` (launcher), `Mod+S` (control-center), `Mod+Comma` (settings), and `include "noctalia.kdl"` (generated by Noctalia's Niri template).

---

## 2. Noctalia v5.6.0 Official Architecture

### 2.1 Configuration Layering, Drop-Ins & Hot Reload

Noctalia merges configuration in three layers (last wins):

1. **Built-in defaults** (inspectable via `noctalia config export full --credentials omit`).
2. **User config directory** (`$NOCTALIA_CONFIG_HOME/noctalia/` → `$XDG_CONFIG_HOME/noctalia/` → `~/.config/noctalia/`): every top-level `*.toml` is loaded and merged in **alphabetical order**. Supports `[include]` (`files = [...]`, `autoload = false` for profile switching).
3. **GUI-managed override file** (`$NOCTALIA_STATE_HOME/noctalia/settings.toml` → `~/.local/state/noctalia/settings.toml`): written whenever the user edits settings in the GUI or runs persisting IPC commands.

**Key operational properties:**
- **Hot reload:** Both `~/.config/noctalia/*.toml` and `settings.toml` are file-watched and hot-reloaded automatically (or explicitly via `noctalia msg config-reload`).
- **Precedence trap:** Because `settings.toml` loads *after* `~/.config/noctalia/*.toml`, any key previously touched in Settings GUI overrides `~/.config/noctalia/90-chromeos.toml` unless either:
  - cleared/updated via `noctalia msg config-set <path> <value>` / `color-scheme-set` / `theme-mode-set`, or
  - deployed cleanly into an isolated profile using `NOCTALIA_CONFIG_HOME` + `NOCTALIA_STATE_HOME` (ideal for safe non-destructive testing and CI!).
- **Offline validation:** `noctalia config validate [file-or-dir]` checks syntax, types, color role names, and cross-field constraints with exit code `0` (valid, even with warnings) or `1` (error).

### 2.2 Theming, 28 Color Roles, Palette Format 2 & Template Engine

#### `[theme]` Configuration (`v5.6.0`)

```toml
[theme]
mode              = "dark"           # dark | light | auto (sunrise/sunset)
shell_mode        = "follow"         # follow | dark | light | auto (independent shell mode!)
source            = "custom"         # builtin | wallpaper | community | custom
builtin           = "Noctalia"
community_palette = "Oxocarbon"
custom_palette    = "ChromeOS-Blue"  # loads ~/.config/noctalia/palettes/ChromeOS-Blue.json
wallpaper_scheme  = "m3-tonal-spot"  # see 10 schemes below
pure_black_dark   = false
sync_color_scheme = true             # syncs GNOME/XDG color-scheme preference
terminal_colors   = "palette"        # palette | standard
```

#### The 28 Color Roles (v5.4+ / v5.6.0)

Noctalia v5.6.0 exposes **28 `snake_case` color roles** across all UI surfaces, widgets, and Luau plugins (in v5.4.0, legacy `surface_variant` was renamed to `surface_container`, and `outline` was renamed to `outline_variant`):

| Category | Explicit in Palette Format 2 JSON (15 roles) | Derived Automatically / From M3 Wallpaper Scheme (13 roles) |
|---|---|---|
| **Primary** | `primary`, `on_primary` | `primary_container`, `on_primary_container` |
| **Secondary** | `secondary`, `on_secondary` | `secondary_container`, `on_secondary_container` |
| **Tertiary** | `tertiary`, `on_tertiary` | `tertiary_container`, `on_tertiary_container` |
| **Error** | `error`, `on_error` | `error_container`, `on_error_container` |
| **Surfaces** | `surface`, `on_surface`, `surface_container`, `on_surface_variant` | `surface_container_low`, `surface_container_high`, `surface_container_highest` |
| **Chrome & States** | `outline_variant`, `hover`, `on_hover` | `shadow` (black), `scrim` (black) |

#### Palette Format 2 JSON Schema (`~/.config/noctalia/palettes/<Name>.json`)

```json
{
  "version": 2,
  "base": "ChromeOS",
  "dark": {
    "primary": "#8ab4f8",
    "on_primary": "#062e6f",
    "secondary": "#c2e7ff",
    "on_secondary": "#003355",
    "tertiary": "#c4eed0",
    "on_tertiary": "#072711",
    "error": "#f2b8b5",
    "on_error": "#601410",
    "surface": "#202124",
    "on_surface": "#e8eaed",
    "surface_container": "#292a2d",
    "on_surface_variant": "#bdc1c6",
    "outline_variant": "#5f6368",
    "hover": "#3c4043",
    "on_hover": "#e8eaed",
    "terminal": {
      "background": "#202124",
      "foreground": "#e8eaed",
      "cursor": "#8ab4f8",
      "cursor_text": "#202124",
      "selection_bg": "#3c4043",
      "selection_fg": "#e8eaed",
      "normal": { "black": "#202124", "red": "#f28b82", "green": "#81c995", "yellow": "#fdd663", "blue": "#8ab4f8", "magenta": "#c58af9", "cyan": "#78d9ec", "white": "#e8eaed" },
      "bright": { "black": "#5f6368", "red": "#f6aea9", "green": "#a8dab5", "yellow": "#fde293", "blue": "#aecbfa", "magenta": "#d7aefb", "cyan": "#a1e4f2", "white": "#ffffff" }
    }
  },
  "light": {
    "...": "same 15 roles + terminal object for light mode"
  }
}
```

**Important Palette Format 2 constraints (verified in v5.6.0):**
- **`"base": "ChromeOS"`** groups all ChromeOS palettes under one collapsible family entry in Noctalia's built-in palette picker.
- **Strict 6-digit `#RRGGBB` only:** Palette JSON rejects/drops 8-digit `#RRGGBBAA` alpha channels. Surface translucency is controlled separately via `background_opacity`, `capsule_opacity`, `shell.panel.transparency_mode`, and plugin `role/alpha` syntax (e.g., `"surface_container/0.74"`).
- **15 explicit roles only:** Custom palette files set 15 roles and Noctalia derives `*_container` and `surface_container_{low,high,highest}` internally. Exact ChromeOS `cros.sys.*` surface container / accent container fidelity in custom plugin UIs can be loaded directly from our `chromeos-theme.json` token map while keeping Noctalia's native shell surfaces closely matched via the 15 Palette v2 roles.

#### Built-In Wallpaper Color Generator & Template Engine (`noctalia theme`)

Noctalia embeds a Material You HCT generator and Matugen-compatible `TemplateEngine`:
- **Wallpaper schemes (`--scheme` / `wallpaper_scheme`):** `m3-tonal-spot`, `m3-content`, `m3-fruit-salad`, `m3-rainbow`, `m3-monochrome`, plus custom schemes `vibrant`, `faithful`, `soft`, `dysfunctional`, `muted`.  
  *(Gap vs ChromeOS: Noctalia does not natively expose ChromeOS's exact `kExpressive` or `kNeutral` HCT variants, nor CLI generation from a single hex seed without an image.)*
- **Full 56-token + 22-terminal-token JSON map:** `noctalia theme <image> --both` (or `noctalia theme --theme-json <file>`) produces/accepts all Material 3 tokens (`surface_dim`, `surface_bright`, `surface_container_lowest..highest`, `primary_fixed`, `primary_container`, `inverse_surface`, `source_color`, `scrim`, etc.).
- **Template syntax:** `{{ colors.<name>.<mode>.<format> }}` with `<* for ... *>` / `<* if ... *>` control blocks. Ships 21 built-in app templates (`gtk3`, `gtk4`, `qt`, `niri`, `ghostty`, `alacritty`, `kitty`, `foot`, `btop`, `hyprland`, `sway`, etc.) plus community templates (`chromium-based`, `zen-browser`, `zed`, `discord`, `obsidian`, etc.). Triggered at runtime via `noctalia msg templates-apply`.

### 2.3 Geometry, Typography, Borders, Shadows, Opacity & Blur (`v5.6.0`)

- **Typography:** Global `[shell].font_family`, `[accessibility].font_scale`, `[accessibility].ui_scale`, plus per-bar and per-widget `font_family`, `font_scale`, `font_weight` (`100–1000`).
- **Rounding:** Global `[shell].corner_radius_scale` (`0.0` square, `1.0` default, `2.0` extra rounded) plus explicit pixel radii on `[bar.*]` (`radius`, `radius_top_left`, `radius_top_right`, `radius_bottom_left`, `radius_bottom_right`, `concave_edge_corners`, `capsule_radius`) and `[dock]`.
- **Borders & Shadows:** `[shell]` `button_borders`, `input_borders`, `popup_borders`, `card_borders`, `popup_shadows`; `[shell.panel]` `borders`, `border_color`, `border_width`, `shadow`; `[shell.shadow]` `direction`, `alpha` (fixed 12px blur); `[bar.*]` `border`, `border_width`, `shadow`, `contact_shadow`.
- **Panel Translucency:** `[shell.panel].transparency_mode = "solid" | "soft" | "glass"`.
- **Compositor Blur (Niri 26.04 + Noctalia v5.6.0):**
  - Noctalia v5.6.0 automatically publishes `ext-background-effects` blur regions when `compositor_blur = true` (available on `[bar.*]` and `[dock]`, automatic on panels/notifications/OSD).
  - Niri 26.04 supports real background blur behind windows and Noctalia surfaces via `layer-rule` (`match namespace="^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd)$"` with `background-effect { blur true; xray false; }`) and global `blur { passes; offset; noise; saturation; }`.

### 2.4 Noctalia v5 Plugin Architecture (Luau VM)

Noctalia v5 plugins are **trusted Luau scripts** running in isolated VMs, described by a `plugin.toml` manifest + `translations/<lang>.json` + `.luau` entry scripts.

- **Verified Plugin API Level in local `v5.6.0`:** Supports up to **API ~56/57** (verified in `/usr/bin/noctalia`: includes `noctalia.getColor` [API 31], `[[layer]]` [API 36], `ui.dragSource`/`ui.dropZone` [API 38], `noctalia.osd.show` [API 39], `ui.colorPicker` [API 41], `height = "content"` [API 42], 28 container roles [API 43], Palette Format 2 [API 44], `noctalia.mediaPlayer` [API 51], `translateX/Y/scale/rotation/clip` [API 52], `noctalia.nightlight` [API 53], `noctalia.compositor.subscribe` [API 54], `ui.ring` [API 55], `noctalia.openPath` [API 56]; does **not** yet include `ui.segmented` [API 60] or `selectAll` [API 61]).
- **Recommended target `plugin_api`:** `44` (for Palette Format 2 + `ui.colorPicker` + `height = "content"` + 28 color roles + `getColor`), or `52` if using composited transforms/animations.

#### Supported Plugin Entry Kinds (`plugin.toml`)

| Manifest Table | Entry Kind | Capabilities |
|---|---|---|
| `[[widget]]` | Bar widget | Imperative (`setText`/`setGlyph`) OR declarative `barWidget.render(ui.*)` tree; gesture actions; per-instance settings. |
| `[[panel]]` | Pop-up shell panel | Floating or attached, keyboard focus (`on_demand`/`exclusive`/`none`), fixed `width` + fixed or `"content"`/`"fill"` `height`, `persistent`, `dismiss_on_outside_click`, `capture_keys`, `panel.openContextMenu()`, frame ticks (`onFrameTick`), opened via `noctalia msg panel-toggle <author>/<plugin>:<entry>`. |
| `[[layer]]` | Custom layer-shell surface (API 36+) | Plugin-owned Wayland layer-shell surface (`noctalia.layer.show/hide/configure`), usable for custom overlays/drawers. |
| `[[shortcut]]` | Control Center tile | Toggle tile embedded in Noctalia's built-in Control Center Home tab. |
| `[[launcher_provider]]` | Launcher provider | Custom prefixed or global search provider inside Noctalia's launcher. |
| `[[desktop_widget]]` | Desktop widget | Canvas-placed desktop widget using `ui.*` trees. |
| `[[service]]` | Headless background service | Singleton background loop (`onOutputsChanged`, `onSuspend`/`onResume`, compositor event subscriptions, shared `noctalia.state`). |

#### Declarative `ui.*` Controls & Runtime APIs Available to Plugins

- **Layout & Primitives:** `ui.column`, `ui.row`, `ui.scroll`, `ui.box`, `ui.separator`, `ui.spacer`, `ui.label`, `ui.markdown`, `ui.glyph` (Tabler / Nerd Font), `ui.image` (local file + `noctalia.appIconPath`), `ui.progress`, `ui.ring` (API 55), `ui.graph`.
- **Interactive Controls:** `ui.button` (`default`/`primary`/`secondary`/`destructive`/`outline`/`ghost`, `selected`, `tooltip`, `onClick`, `onRightClick`, `onHover`), `ui.toggle`, `ui.slider` (`min`, `max`, `step`, `value`, `onChange`, `onDragEnd`), `ui.select`, `ui.input` (`frameVisible`, `multiline`, `focus`), **`ui.colorPicker`** (API 41 — inline color picker with swatches & `onChange`/`onChangeEnd`!), clickable containers (`onClick`/`onHover` on `ui.row`/`ui.column`/`ui.box`).
- **Styling & Live Theme Tracking:** Every container accepts `fill`, `radius`, `border`, `borderWidth`, `padding`/`paddingH`/`paddingV`, `gap`, `width`/`height`, `flexGrow`, `opacity` (group alpha), and live role+alpha fills such as `fill = "surface_container/0.74"` or `fill = "primary_container"` (keeps child text 100% opaque while background is translucent!). Nested `ui.box` / `ui.column` containers can draw **authentic ChromeOS dual-stroke `HighlightBorder`** (outer 1px dark/outline stroke + inner 1px luminous highlight stroke).
- **Runtime Host APIs:** `noctalia.getColor(role)`, `noctalia.getSetting(tomlPath)`, `noctalia.getConfig(key)`, `noctalia.isDarkMode()`, `noctalia.readFile` / `writeFile` / `mkdirAll` / `listDir`, `noctalia.json.encode/decode`, `noctalia.runAsync(argv, cb)`, `noctalia.runStream(cmd, onLine)`, `noctalia.togglePanel(id)`, `noctalia.openColorPicker(hex, cb)`, `noctalia.loadFont(path)`, `noctalia.mediaPlayer()`, `noctalia.nightlight`, `noctalia.compositor.subscribe`, `noctalia.systemStats()`, `noctalia.calendarEvents()`, `noctalia.notify()`.
- **Development & Hot Reload:**
  - Local drop-in path `~/.local/share/noctalia/plugins/<plugin>/` (highest precedence, overrides git sources) OR `noctalia msg plugins source add chromeos-dev path /path/to/repo/plugin`.
  - Editing any `.luau` file **hot-reloads automatically**; manifest changes reload on `noctalia msg config-reload`.
  - Static validation via `noctalia plugins lint <path>`.
  - Important write model: plugins cannot directly mutate Noctalia's in-memory shell config struct; instead they write `~/.config/noctalia/palettes/<name>.json` and/or a dedicated drop-in TOML (e.g., `~/.config/noctalia/90-chromeos.toml`) via `noctalia.writeFile()`, then invoke `noctalia msg config-reload` / `color-scheme-set` / `config-set` via `noctalia.runAsync({...})`. (This is the exact pattern proven by `decksters-lab/palette-creator`.)

---

## 3. ChromeOS GM3/Jelly Capability Matrix

How far declarative Noctalia TOML + Palette v2 goes vs where Luau plugins are needed vs hard C++ boundaries:

| ChromeOS Component / Feature | Declarative Noctalia TOML + Palette v2 + Niri KDL | Noctalia v5 Luau Plugin (`chromeos-shell`) | Remaining Hard C++ Limits (No Fork) |
|---|---|---|---|
| **Dynamic Color (HCT / Monet `ColorScheme`: TonalSpot, Vibrant, Neutral, Expressive, Static)** | Palette v2 JSON (`source = "custom"`) sets 15 base roles; `noctalia theme --theme-json` renders 56 tokens to GTK3/4, Qt, Niri, Chromium, Ghostty. Built-in wallpaper extraction supports `m3-tonal-spot`, `m3-content`, `m3-rainbow`, `m3-monochrome`, `m3-fruit-salad`. | Plugin + CLI compiler runs exact ChromeOS HCT math from any seed color (default `#669df6`) or active wallpaper, emits Palette v2 JSON + full `chromeos-theme.json` tokens (including exact `cros.sys.*` containers for plugin panels) and calls `color-scheme-set`. | Built-in C++ surfaces derive the 13 secondary/container roles from the 15 Palette v2 roles rather than reading all 28 from JSON directly. |
| **Shelf (48px bottom bar, blur, launcher button, app icons, Status Area & Date pills)** | **~85% achievable natively:** `[bar.chromeos_shelf]` with `position = "bottom"`, `thickness = 48`, `background_opacity = 0.74`, `compositor_blur = true`, `border_width = 1.0`, `start = ["launcher"]`, `center = ["taskbar"]`, `end = ["group:date_pill", "group:status_pill"]` using `[[bar.chromeos_shelf.capsule_group]]` with auto-pill radius! Optional `[dock]` can alternatively provide magnification + `show_dots = true`. | Optional `[[widget]]` for **ChromeOS Status Area Pill** (unified pill showing notification count badge + Wi-Fi + Bluetooth + Battery + Clock that opens our ChromeOS Quick Settings Bubble on click) and **ChromeOS Shelf App Button** if custom running-pill underlines are desired. | Built-in `taskbar` does not animate ChromeOS's exact 8px→16px active pill underline; built-in bar has a single-stroke border rather than dual-stroke `HighlightBorder`. |
| **Quick Settings Bubble (`UnifiedSystemTrayBubble` / `QuickSettingsView`)** | Built-in `[control_center]` is a wide multi-tab dashboard (`width = 600..1200`), visually quite different from ChromeOS's compact 400–440px Quick Settings bubble. | **High-value `[[panel]]` (`chromeos/shell:quick-settings`):** `width = 420`, `height = "content"`, `placement = "floating"`, `position = "bottom_right"`, `radius = 24`, nested dual-stroke `HighlightBorder`, 2-column primary `FeatureTile`s morphing `surface_container` ↔ `primary_container` pill on active, compact utility tiles, Volume & Brightness `ui.slider` pills, active MPRIS card (`noctalia.mediaPlayer()`), power/settings/lock footer wired to `noctalia msg` / D-Bus / `wpctl` / `nmcli`. | Built-in `ui.slider` uses Noctalia's native thumb/track geometry rather than ChromeOS's full-height embedded-icon pill slider (can be approximated closely with a custom `ui.row` + `ui.progress` + `ui.slider` or `controlSize = "lg"`). |
| **Notification Center & Toasts** | Built-in `[notification]` covers toasts cleanly (`position = "bottom_right"`, `width = 360`, `group_by_app = true`, `background_opacity = 0.80`, `show_actions = true`, `collapse_on_dismiss = true`). | Optional `[[panel]]` (`chromeos/shell:notifications`) reading `~/.local/state/noctalia/notification_history.json` (or D-Bus history) to render ChromeOS's stacked grouped Notification Center cards with exact `16px` outer / `4px` inner corner radii and Clear All / DND bar above Quick Settings. | Built-in live floating toast cards use Noctalia's global `corner_radius_scale` rather than ChromeOS's grouped stack top/middle/bottom asymmetric radii. |
| **Bubble Launcher (App List Bubble)** | **~90% achievable natively:** `[shell.panel]` `launcher_placement = "floating"`, `launcher_position = "bottom_left"`, `transparency_mode = "glass"`, plus `[shell.launcher]` `app_grid = true`, `search_position = "top"`, `width = 640`, `categories = true`, `sort_by_usage = true`. | Optional `[[panel]]` only if exact 5-column paged ChromeOS grid + recent-files strip is desired later; built-in launcher is already fast, fuzzy, keyboard-driven, and calculator/emoji/window-aware. | Native launcher has single-stroke `border_color`/`border_width` instead of dual-stroke `HighlightBorder`. |
| **Blur, Translucency & Window Chrome** | **Fully supported on Niri 26.04:** `blur { passes 3; offset 3.0; noise 0.02; saturation 1.1; }`, `layer-rule` with `xray false` on `^noctalia-`, `window-rule { geometry-corner-radius 16; clip-to-geometry true; }`, plus Noctalia's `niri.kdl` template for focus-ring/border colors. | Plugin panels inherit `ext-background-effects` blur automatically when `shell.panel.transparency_mode = "glass"` or `"soft"`, and draw crisp dual-stroke `HighlightBorder` wrappers inside the `ui.*` tree. | True Chromium Ash dual-stroke `HighlightBorder` on arbitrary client app windows is compositor-owned (Niri draws a single focus-ring + border). |

**Architectural Verdict:** Build `noctalia-chromeos` as a **declarative Noctalia v5 theme + drop-in TOML profile + Niri 26.04 blur config + Luau plugin bundle (`chromeos-shell`) + Visual Editor**. No C++ fork of Noctalia and no Quickshell/QML code.

---

## 4. Visual Editor Analysis: Built-In Capabilities vs Gaps

### 4.1 What Noctalia v5.6.0 Already Provides Out of the Box

Noctalia already has one of the richest built-in configuration UIs among Wayland shells:
- **Settings Window (`noctalia msg settings-toggle`)**: 22 sections, **454 live controls** writing directly to `~/.local/state/noctalia/settings.toml` with instant preview:
  - *Appearance (25)*: Theme source, mode, shell mode, wallpaper scheme, pure black dark, **Palette Inspector** (searchable grid of all palette + ANSI terminal swatches with click-to-copy), font family picker, UI/font scale, corner radius scale, borders, shadows, animation speed, app icon colorization.
  - *Bar (56)*: Full interactive drag-and-drop widget lane editor and **Capsule Group editor** (drag one widget onto another to form a pill group; live fill/opacity/border/radius/padding/accordion editors), thickness, opacity, blur, per-corner radius, per-monitor overrides.
  - *Dock (40)*, *Panels (18)*, *Launcher (38)*, *Control Center (11)*, *Notifications (24)*, *OSD (31)*, *Plugins* (auto-generated typed forms from `plugin.toml` `[[setting]]`).
- **Canvas Editors:** `noctalia msg desktop-widgets-edit` and `noctalia msg lockscreen-widgets-edit` (interactive grid, drag, resize, rotate).
- **Existing Community Precedent (installed locally):** `decksters-lab/palette-creator` demonstrates a live Luau `[[panel]]` editor that writes Palette Format 2 JSON and calls `noctalia msg color-scheme-set custom _live_preview` for live preview.

### 4.2 Remaining Gaps for a ChromeOS GM3/Jelly Visual Editor

1. **No HCT / Monet Seed-to-Palette ChromeOS Generator UI:** Neither Settings nor `palette-creator` lets a user pick a single seed color (e.g., `#669df6` or wallpaper extraction), choose ChromeOS `ColorScheme` (`kTonalSpot`, `kVibrant`, `kNeutral`, `kExpressive`, `kStatic`), inspect generated Light & Dark `cros.sys.*` ramps + WCAG contrast ratios, and export a complete Palette Format 2 JSON + app templates.
2. **Fragmented Controls Across 7+ Tabs + Niri KDL:** Tuning a ChromeOS look requires editing Appearance, Bar, Dock, Panels, Launcher, Notifications, OSD, *and* `~/.config/niri/config.kdl` (blur passes/offset/noise, corner radius). There is no unified single-surface ChromeOS Design Editor backed by a portable `chromeos-theme.json` preset file.
3. **No Safe Multi-Component Sandbox Preview:** Editing Noctalia Settings mutates the live desktop directly, and you cannot see Shelf + Quick Settings Bubble + Notification Stack + Bubble Launcher + HighlightBorder side by side while dragging sliders.
4. **No Dual-Stroke `HighlightBorder` / ChromeOS Surface Token Controls:** Noctalia's built-in settings do not model ChromeOS-specific concepts (HighlightBorder inner/outer stroke opacity, shelf density presets, translucent blur vs opaque fallback toggle, Quick Settings tile radius morphing).

### 4.3 Recommended Visual Editor Architecture

Adopt a **Single Schema (`chromeos-theme.json`) + Shared Compiler + Two Complementary Surfaces**:

```text
                  chromeos-theme.json (portable preset schema)
                                      │
                   ┌──────────────────┴──────────────────┐
                   ▼                                     ▼
   [Tier 2: Web Visual Studio]             [Tier 1: In-Shell Luau Panel]
   (Local Vite/TS + tiny bridge)           (chromeos/shell:customizer)
   - Full live ChromeOS desktop            - Native ui.colorPicker, sliders,
     canvas preview (Shelf, QS,              scheme/mode/blur/density controls
     Notifs, Launcher, Blur,               - Zero browser needed; instant
     HighlightBorder, WCAG audit)            hotkey toggle on desktop
   - Seed picker + wallpaper upload        - Invokes shared CLI compiler
   - Preset gallery + JSON import/export     via noctalia.runAsync()
                   │                                     │
                   └──────────────────┬──────────────────┘
                                      ▼
                     [chromeos-theme Compiler CLI]
               (Python 3.14 or Node 24 — zero-dep or lightweight)
                                      │
        ┌─────────────────────────────┼─────────────────────────────┐
        ▼                             ▼                             ▼
~/.config/noctalia/          ~/.config/noctalia/           ~/.config/niri/
palettes/ChromeOS-*.json     90-chromeos.toml              chromeos-blur.kdl
(Palette Format 2,           (Shelf, Launcher,             (Niri 26.04 blur +
 Dark + Light + terminal)     Notifs, Panel glass,          window radii)
                              Plugin settings)
                                      │
                                      ▼
        Live Apply: noctalia msg color-scheme-set / config-reload / templates-apply
```

**Why this dual-tier design wins:**
- **Zero wasted effort duplicating Noctalia's 454-control Settings GUI:** The editor focuses strictly on ChromeOS GM3/Jelly design tokens & shell layout parameters (`chromeos-theme.json`), while delegating general system settings (Wi-Fi, calendar accounts, keybinds, monitors) to Noctalia's native Settings window.
- **Best-in-class visual fidelity in the Studio:** HTML/CSS (`backdrop-filter: blur(...)`, real dual-stroke box-shadows, interactive HCT tonal palette inspector, WCAG AA/AAA contrast badges) renders a pixel-accurate interactive ChromeOS preview that Luau's `ui.*` cannot simulate—and with a tiny localhost HTTP bridge it still applies live to the real running Noctalia v5.6.0 shell in <200ms.
- **Native convenience in-shell:** Everyday tweaks (switching seed color, Light/Dark, `kTonalSpot` vs `kVibrant` vs `kExpressive`, blur strength, shelf density) work right inside a Noctalia Luau `[[panel]]` using `ui.colorPicker` + `ui.slider` without opening a browser.

---

## 5. Recommended Repo Structure & Parallel Implementation Split

Designed so multiple implementation agents can work concurrently on `/home/bergamot/Documents/noctalia-chromeos` with clean module boundaries and zero overlapping file writes:

```text
noctalia-chromeos/
├── docs/
│   ├── research/
│   │   ├── chromeos-design-language.md   # (existing) Chromium Ash GM3/Jelly research
│   │   └── noctalia-architecture.md      # (this file) Noctalia v5.6.0 scout report
│   └── design/
│       └── chromeos-tokens-spec.md       # (design-mapper) Exact token math, dimensions & chromeos-theme.json schema
├── schema/
│   └── chromeos-theme.schema.json        # JSON Schema for chromeos-theme.json
├── presets/
│   ├── chromeos-default-blue.json        # Seed #669df6 (kTonalSpot, Light & Dark)
│   ├── chromeos-vibrant.json
│   ├── chromeos-expressive.json
│   └── chromeos-neutral.json
├── engine/                               # Workstream A: HCT / Monet Token Compiler & Noctalia Emitter
│   ├── package.json (or pyproject.toml)  # Pure TS (Node 24) or Python 3.14 — deterministic, unit-tested
│   ├── src/
│   │   ├── hct/                          # HCT color space + kTonalSpot/kVibrant/kNeutral/kExpressive/kStatic
│   │   ├── compile-palette.ts            # chromeos-theme.json -> Noctalia Palette Format 2 + full 56-token JSON
│   │   ├── compile-noctalia-toml.ts      # chromeos-theme.json -> 90-chromeos.toml (Shelf, Launcher, Notifs, OSD)
│   │   ├── compile-niri-kdl.ts           # chromeos-theme.json -> chromeos-blur.kdl (Niri 26.04)
│   │   └── cli.ts                        # `compile`, `apply`, `validate` (runs `noctalia config validate`)
│   └── tests/                            # Golden tests against default #669df6 & `noctalia config validate`
├── plugin/                               # Workstream B: Noctalia v5 Luau Plugin (`chromeos/shell`)
│   ├── catalog.toml                      # Noctalia git/path plugin source catalog
│   └── shell/
│       ├── plugin.toml                   # plugin_api = 44 (or 52), entries below
│       ├── translations/en.json
│       ├── lib/
│       │   ├── theme.luau                # Reads chromeos-theme.json + noctalia.getColor() + HighlightBorder helper
│       │   └── system.luau               # Async wrappers for noctalia msg / nmcli / bluetoothctl / wpctl
│       ├── shelf_status.luau             # [[widget]] ChromeOS Status Area + Date pill widget
│       ├── quick_settings.luau           # [[panel]] ChromeOS Quick Settings Bubble (FeatureTiles, sliders, media, footer)
│       ├── notifications.luau            # [[panel]] ChromeOS grouped Notification Center bubble (16px/4px stack)
│       └── customizer.luau               # [[panel]] In-shell Quick Customizer (ui.colorPicker, scheme, blur, density)
├── editor/                               # Workstream C: Web Visual Studio + Local Apply Bridge
│   ├── package.json                      # Vite + TypeScript + Tailwind/CSS (pnpm)
│   ├── server/
│   │   └── bridge.ts                     # Localhost API: load/save chromeos-theme.json, invoke engine CLI, trigger noctalia msg
│   └── src/
│       ├── components/                   # Live interactive preview: ChromeOSShelf, QuickSettingsBubble,
│       │                                 # NotificationStack, BubbleLauncher, HighlightBorderBox, PaletteInspector
│       └── controls/                     # Seed picker, scheme selector, blur/translucency, radius, density, typography
├── templates/                            # Workstream D: App Theming & Compositor Integration
│   ├── niri/chromeos-blur.kdl.tmpl       # Niri 26.04 blur + layer-rule + window-rule template
│   ├── noctalia/90-chromeos.toml.tmpl    # Reference declarative Shelf/Launcher/Notification profile
│   └── gtk-qt/                           # Optional ChromeOS GTK4/Qt overrides if beyond Noctalia built-ins
└── scripts/                              # Workstream E: Non-Destructive Installer & Sandbox Runner
    ├── sandbox-run.sh                    # Runs isolated test via NOCTALIA_CONFIG_HOME / NOCTALIA_STATE_HOME
    ├── install.sh                        # Links plugin source, installs palette + drop-in TOML (backs up safely)
    └── verify.sh                         # Runs `noctalia config validate`, `noctalia plugins lint`, & engine tests
```

### Parallel Implementation Split (Zero File Collisions)

1. **Stream A — Theme Engine & Compiler (`engine/`, `schema/`, `presets/`):**  
   Implements ChromeOS HCT math (`kTonalSpot`, `kVibrant`, `kNeutral`, `kExpressive`, `kStatic`), compiles `chromeos-theme.json` into Palette Format 2 JSON, full 56-token JSON, `90-chromeos.toml`, and `chromeos-blur.kdl`, and validates emitted TOML with `noctalia config validate <file>`.
2. **Stream B — Noctalia v5 Luau Plugin (`plugin/`):**  
   Builds `chromeos/shell` (`shelf_status.luau`, `quick_settings.luau`, `notifications.luau`, `customizer.luau`), verified offline with `noctalia plugins lint plugin/shell`.
3. **Stream C — Web Visual Studio (`editor/`):**  
   Builds the interactive ChromeOS live-preview studio and localhost bridge calling the Stream A compiler and `noctalia msg`.
4. **Stream D — Niri & App Templates + Sandbox/Installer (`templates/`, `scripts/`):**  
   Builds safe non-destructive install/uninstall scripts, Niri 26.04 blur rules, and an isolated `NOCTALIA_CONFIG_HOME` test harness so nothing touches the user's active `~/.config/noctalia` until explicitly applied.

---

## 6. Key Commands & Verification References

```bash
# Inspect live Noctalia v5.6.0 state & full default schema
noctalia --version
noctalia msg status
noctalia config export full --credentials omit

# Offline validation (safe in CI & agent verification, no running shell needed)
noctalia config validate ./path/to/90-chromeos.toml
noctalia plugins lint ./plugin/shell

# Generate full 56-token palette JSON or render templates from a custom token map
noctalia theme --theme-json ./compiled-tokens.json --builtin-config

# Live runtime switching via IPC
noctalia msg color-scheme-set custom ChromeOS-Blue
noctalia msg theme-mode-set dark          # or light | auto
noctalia msg config-reload
noctalia msg templates-apply
noctalia msg panel-toggle chromeos/shell:quick-settings
noctalia msg panel-toggle chromeos/shell:customizer

# Register local plugin dev source (without copying into ~/.local/state)
noctalia msg plugins source add chromeos-dev path /home/bergamot/Documents/noctalia-chromeos/plugin
noctalia msg plugins enable chromeos/shell
```
