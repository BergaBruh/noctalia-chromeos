# noctalia-chromeos

**English** | [Русский](README.ru.md)

A **ChromeOS GM3 (Jelly)** design language port for **Noctalia Shell v5.6.0+** (C++20 + Luau) and the **Niri 26.04+** Wayland compositor, featuring a unified `chromeos-theme.json` schema, a deterministic HCT/Monet compiler, a native Luau shell plugin, and a native Rust GPUI visual studio.

Works on top of a standard Noctalia installation without forking C++ code or modifying your `~/.config/noctalia/config.toml`.

---

## Screenshots

### ChromeOS Shelf, Quick Settings & Notification Center (`bergabruh/chromeos-shell`)
| Quick Settings Bubble | Notification Center |
|---|---|
| ![ChromeOS Quick Settings](docs/screenshots/quick-settings.png) | ![ChromeOS Notification Center](docs/screenshots/notifications.png) |

### In-Shell Customizer
![In-Shell ChromeOS Customizer](docs/screenshots/customizer.png)

### Visual Studio (`studio/`)
| Live Stage | HCT Tokens & Palette Inspector |
|---|---|
| ![ChromeOS Studio Live Stage](docs/screenshots/studio-live-stage.png) | ![ChromeOS Studio Tokens](docs/screenshots/studio-tokens.png) |

---

## What's Inside

| Directory | Purpose |
|---|---|
| `engine/` | Deterministic HCT/Monet compiler (Node.js 24 + TypeScript, 5 schemes: `tonal_spot`, `vibrant`, `neutral`, `expressive`, `static`; Color Specs: `2021` Jelly, `2025` Expressive, `2026` CMF). Generates Noctalia Palette Format 2 (`palette.json`), full tokens (`tokens.json`), drop-in profile `90-chromeos.toml`, and blur rules `chromeos-blur.kdl`. |
| `schema/` & `presets/` | JSON Schema (`chromeos-theme.schema.json`) and built-in ChromeOS presets (`authentic-dark`, `authentic-light`, `vibrant-dark`, `expressive-dark`, `neutral-dark`, `static-blue`). |
| `chromeos-shell/` | Standalone Noctalia v5 plugin (`bergabruh/chromeos-shell`, pure Luau `plugin_api = 52`, zero external dependencies): Status Area widget (`shelf-status`), Quick Settings popup (`quick-settings`) with `FeatureTile` and dual-stroke `HighlightBorder`, Notification Center (`notifications`), live D-Bus service (`notif-watcher`), and built-in HCT Theme Customizer (`customizer`). Ready for Noctalia custom git sources or `noctalia-dev/community-plugins`. |
| `studio/` | **Native Rust GPUI Visual Studio** (`noctalia-chromeos-studio`, `gpui 0.3.0`): native Wayland app with a local Rust HCT engine, live ChromeOS desktop stage, token/WCAG inspector, and `Validate` / `Apply` actions. |
| `templates/` | Reference templates: `noctalia/90-chromeos.toml.tmpl`, `niri/chromeos-blur.kdl.tmpl`, and optional GTK4/libadwaita overrides `gtk-qt/chromeos-overrides.css`. |
| `scripts/` | Safe automation scripts: `sandbox-run.sh` (`/tmp` sandbox), `install.sh` (non-destructive install/uninstall with backups and `--dry-run`), and `verify.sh` (single repository-wide verification entrypoint). |
| `docs/` | Chromium Ash GM3/Jelly research (`docs/research/chromeos-design-language.md`), Noctalia v5.6.0 architecture notes (`docs/research/noctalia-architecture.md`), token specification (`docs/design/chromeos-tokens-spec.md`), and screenshots (`docs/screenshots/`). |

### Requirements

- **Noctalia Shell** `v5.6.0+`
- **Niri** `26.04+` (for `ext-background-effects` blur; without it, everything works in opaque mode)
- **Node.js** `>= 24` (runs `.ts` directly without a separate build step for `engine/`)
- **Rust / Cargo** (for the native GPUI studio in `studio/`)
- **Fonts:** defaults to `"Google Sans Text, Google Sans, Inter, Roboto, Noto Sans, sans-serif"` (on Arch Linux, `noto-fonts` is enough; optionally install `inter-font`, `ttf-roboto`, or local `Google Sans` in `~/.local/share/fonts`).

---

## 1. Quick Sandbox Check (No Changes to `~/.config`)

`sandbox-run.sh` spins up an isolated environment in `/tmp` via `NOCTALIA_CONFIG_HOME`, `NOCTALIA_STATE_HOME`, and `NOCTALIA_DATA_HOME`, compiles the selected preset, links `chromeos-shell/`, and runs `noctalia config validate`, `noctalia plugins lint`, and `niri validate`:

```bash
# Validate a preset in /tmp (auto-cleaned on exit)
./scripts/sandbox-run.sh --preset authentic-dark

# Launch the Native Rust GPUI Visual Studio bound to the sandbox (live desktop untouched)
./scripts/sandbox-run.sh --preset authentic-dark --studio

# Keep sandbox files in /tmp for manual inspection
./scripts/sandbox-run.sh --preset authentic-light --keep
```

---

## 2. Installation (Non-Destructive)

`install.sh` **does not touch** your existing `~/.config/noctalia/config.toml` — it writes a separate drop-in file `90-chromeos.toml`, the `palettes/ChromeOS.json` palette, and a plugin symlink at `~/.local/share/noctalia/plugins/chromeos-shell`. Before modifying any existing file, a timestamped backup is created in `~/.local/state/noctalia-chromeos/backups/<YYYYMMDD-HHMMSS>/`.

```bash
# Preview all actions without writing to disk
./scripts/install.sh --dry-run --preset authentic-dark --with-niri

# Install ChromeOS Dark preset + plugin + Niri blur
./scripts/install.sh --preset authentic-dark --with-niri

# Also install lightweight GTK4/libadwaita overrides
./scripts/install.sh --preset authentic-dark --with-niri --with-gtk
```

> **`settings.toml` precedence:** in Noctalia v5.6.0, `~/.local/state/noctalia/settings.toml` (GUI Settings overrides) is loaded *after* `~/.config/noctalia/*.toml`. During live installation, `install.sh` and `engine/src/cli.ts apply` automatically sync key visual parameters via `noctalia msg config-set` (palette, `widget.taskbar.colorize_icons = false`, `shell.launcher.colorize_icons = false`, `shell.corner_radius_scale`, border flags, `bar.chromeos_shelf.border_width = 0`, `bar.chromeos_shelf.capsule = false`, and `widget.clock.anchor = false`). If `settings.toml` already had custom `bar.order`, `bar.chromeos_shelf.end`, or `osd.position`, the installer will print a hint so you can adjust or remove them.

---

## 3. ChromeOS Visual Studio and In-Shell Customizer

### Native Visual Studio (`studio/`)

A native Wayland editor with no browser overhead, instant HCT recalculation, an interactive ChromeOS desktop preview, and a token/WCAG inspector:

```bash
# Build and run the release binary
cargo run --manifest-path studio/Cargo.toml --release

# Or run against an isolated /tmp sandbox
./scripts/sandbox-run.sh --preset authentic-dark --studio
```

Once `studio/target/release/noctalia-chromeos-studio` is built, the **Visual Studio** button inside the In-Shell Customizer automatically launches the native GPUI app.

### In-Shell Customizer & Status Area (`bergabruh/chromeos-shell`)

You can install the standalone plugin directly as a Noctalia Git source without running `install.sh`:

```bash
noctalia msg plugins source add chromeos git https://github.com/BergaBruh/noctalia-chromeos
noctalia msg plugins enable bergabruh/chromeos-shell
```

The bottom Shelf mounts the `bergabruh/chromeos-shell:shelf-status` widget with standard ChromeOS interactions:
- **Notification counter pill (`[3]`)** → Notification Center (`bergabruh/chromeos-shell:notifications`)
- **Date pill (`Dec 17`)** → Calendar and large clock (`control-center calendar`)
- **Status pill (`HH:MM`, Wi-Fi, BT, battery)** → Quick Settings Bubble (`bergabruh/chromeos-shell:quick-settings`)
- **Right-click on Status Area** → In-Shell Customizer (`bergabruh/chromeos-shell:customizer`)

Panels can also be toggled via IPC (handy for Niri keybindings):

```bash
# Built-in quick customizer (seed color, scheme, Color Spec 2021/2025/2026, Light/Dark, blur, Shelf density)
noctalia msg panel-toggle bergabruh/chromeos-shell:customizer

# ChromeOS Quick Settings Bubble
noctalia msg panel-toggle bergabruh/chromeos-shell:quick-settings

# ChromeOS Notification Center
noctalia msg panel-toggle bergabruh/chromeos-shell:notifications
```

---

## 4. Blur and Rounded Corners in Niri 26.04+

If you installed with `--with-niri`, the installer already placed `~/.config/niri/chromeos-blur.kdl` and added `include "chromeos-blur.kdl"` to `~/.config/niri/config.kdl`.

To set it up manually:

```bash
node engine/src/cli.ts compile presets/authentic-dark.json --out-dir /tmp/chromeos-out
cp /tmp/chromeos-out/chromeos-blur.kdl ~/.config/niri/chromeos-blur.kdl
niri validate -c ~/.config/niri/chromeos-blur.kdl
```

In `~/.config/niri/config.kdl`:

```kdl
include "noctalia.kdl"      // focus-ring / border colors from Noctalia template
include "chromeos-blur.kdl" // blur (passes 3, offset 3.0), xray false for ^noctalia-, 12px window radius
```

The `xray false` rule in `layer-rule` for `^noctalia-` is essential: it blurs real windows underneath the Shelf, Quick Settings, and Launcher instead of bleeding the wallpaper through.

---

## 5. Rollback and Uninstall

Remove all files installed by `noctalia-chromeos` (creating a backup first and leaving your `config.toml` untouched):

```bash
# Preview uninstall
./scripts/install.sh --uninstall --dry-run

# Uninstall
./scripts/install.sh --uninstall
```

To restore a previous state from backup, copy the files back from `~/.local/state/noctalia-chromeos/backups/<timestamp>/` and run `noctalia msg config-reload`.

---

## 6. Development and Verification

A single verification command runs all tests and validators strictly inside `/tmp` (zero changes to `~/.config`):

```bash
./scripts/verify.sh
```

What it checks:
1. `bash -n` and `+x` permissions on all scripts in `scripts/`
2. Reference template validation (`templates/noctalia/90-chromeos.toml.tmpl` via `noctalia config validate`, `templates/niri/chromeos-blur.kdl.tmpl` via `niri validate -c`, and syntax check on `templates/gtk-qt/chromeos-overrides.css`)
3. `engine/` unit tests (`node --test`) + compilation and `noctalia config validate` for every preset in `presets/*.json`
4. `noctalia plugins lint chromeos-shell`
5. `cargo test --manifest-path studio/Cargo.toml` and `cargo check --manifest-path studio/Cargo.toml` (when `cargo` is installed)

Manual CLI commands for the theme engine:

```bash
node engine/src/cli.ts presets
node engine/src/cli.ts validate presets/authentic-dark.json
node engine/src/cli.ts compile presets/authentic-dark.json --out-dir /tmp/chromeos-build
```

---

## License

Licensed under the [MIT License](LICENSE).
