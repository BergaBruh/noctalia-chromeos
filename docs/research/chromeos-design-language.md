# ChromeOS Design Language (2023–2026): Primary-Source Technical Research

This report documents the ChromeOS design system in the current `main` branch of the Chromium repository and official Google publications (2023–2026). All numeric parameters, token names, palette formulas, and layout rules are taken directly from Chromium source code (`ui/chromeos/styles/`, `ash/style/`, `ash/shelf/`, `ash/system/`, `ash/app_list/`, `chromeos/ui/`, `ui/decoration/`, `ui/color/`, `ui/gfx/`) and official Google documentation (`blog.google`, `m3.material.io`, `chromeos.dev`).

---

## 1. Design System Architecture and Evolution (2023–2026)

### 1.1. Transition from GM2 to Jelly (Material You / GM3) and Status in `main`

The modern ChromeOS visual language took shape in 2023 on top of Material 3 (Google Material 3, GM3) under the internal codename **Jelly** (dynamic colors, typography, and WebUI tokens), alongside the migration of native Ash components (**CrosNext**) and the Quick Settings redesign (**QS Revamp**).

In Chromium's current `main` branch, this transition is architecturally complete:
- Migration flags `kJelly`, `kJellyroll`, `kQsRevamp`, and `kCrosNext` have been removed from [`chromeos/constants/chromeos_features.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/constants/chromeos_features.cc) and [`ash/constants/ash_features.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/constants/ash_features.cc). GM3 semantics are enabled unconditionally.
- Among legacy Jelly flags, only the narrow `kParentAccessJelly` (`FEATURE_DISABLED_BY_DEFAULT`) flag remains for a standalone parent-access widget ([`ash/constants/ash_features.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/constants/ash_features.cc)).
- Legacy GM2 tokens (`cros_colors.json5`, `cros_typography.json5`, `cros_shadows.json5`) remain in the repository for backward compatibility, but are forcibly remapped to GM3 tokens during mixing via `RemapLegacySemanticColors()` in [`ash/style/ash_color_mixer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/ash_color_mixer.cc) and `ConvertToken()` in [`ash/style/typography.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/typography.cc).

### 1.2. 2024–2026 Changes in Chromium Ash and Official Google Strategy

Primary public sources document the following 2024–2026 shifts:

1. **Sparkle Tokens (2024)** for gradients and AI surfaces (Chromebook Plus / system features). [`ash/style/sparkle_colors.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/sparkle_colors.cc) (added in 2024) and [`ui/chromeos/styles/cros_sys_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_sys_colors.json5) introduce three additional HCT tonal palettes (`analog`, `muted`, `complement`) with light and dark theme variants.
2. **Unified `SystemDecoration` / `ui::decoration` Layer (2025–2026)**. The older `ash::SystemShadow` class in `ash/style/` has been replaced by a unified mechanism in [`ash/style/system_decoration.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/system_decoration.cc), built on [`ui/decoration/shadow.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/decoration/shadow.cc) and [`ui/decoration/highlight_border.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/decoration/highlight_border.cc) (dated 2026). Shadows and the dual-stroke `HighlightBorder` are combined into a single nine-patch layer `ShadowWithHighlightBorder` with automatic layer-order switching.
3. **Hardware Gate for System Blur**. In [`chromeos/constants/chromeos_features.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/constants/chromeos_features.cc), `IsSystemBlurEnabled()` enables system background blur only on devices with strictly more than 4 GiB of RAM (`AmountOfTotalPhysicalMemory() > base::GiB(4)`). On devices with 4 GiB or less, the UI automatically falls back to opaque tokens (`cros.sys.system-base-elevated-opaque`, `cros.sys.system-on-base-opaque`).
4. **ChromeOS Shift to the Android Stack (June 2024)**. In the official Google blog post [*Building a faster, smarter, Chromebook experience with the best of Google technologies*](https://blog.google/chromium/building-faster-smarter-chromebook/) (June 12, 2024), Google announced moving ChromeOS onto parts of the Android stack (the Android Linux kernel and Android frameworks) to accelerate AI feature delivery and simplify engineering. In the same announcement, Google emphasized preserving the familiar ChromeOS look and UX.
5. **Material 3 Expressive (2025–2026)**. In May 2025, Google announced [Material 3 Expressive](https://m3.material.io/blog/building-with-m3-expressive) for Android and Wear OS ([official Android blog](https://blog.google/products-and-platforms/platforms/android/material-3-expressive-android-wearos-launch/)) featuring spring-based motion physics, an expanded shape library, and variable typography (Google Sans Flex).
6. **Material Color Utilities Color Spec `2025` & `2026` (CMF)**. Upstream `material-foundation/material-color-utilities` extended `SpecVersion` from `'2021'` to `'2025'` (`color_spec_2025.ts`, Material 3 Expressive tonal shifts & contrast curves) and `'2026'` (`color_spec_2026.ts` + `scheme_cmf.ts`, Color-Material-Finish): seed-chroma-preserving palettes (`primary = C_seed`, `secondary = 0.5×`, `tertiary = 0.75×`, `neutral = 0.2×`), `SchemeCmf.getErrorHue`, deeper dark/crisper light surfaces (`tone 4` / `98`) with progressive neutral chroma multipliers (`1.25×` → `1.70×`), and raised `6:1` / `9:1` / `11:1` foreground contrast curves. All three spec versions (`2021`, `2025`, `2026`) are exposed via `color.specVersion` in `noctalia-chromeos`.

> **Boundary of what is verified in public sources:** at the time of checking Chromium `main`, `ui/chromeos/styles/`, `ash/style/`, `ash/constants/ash_features.cc`, and `chromeos/constants/chromeos_features.cc` contain no tokens, spring physics, or feature flags bringing the Material 3 Expressive specification into the Chromium Ash shell. Private visual redesign details of any future unified OS built on the Android stack (if it replaces Ash) are not published in the public Chromium repository or on `chromeos.dev`. Official app developer documentation at [`chromeos.dev/en/android/design`](https://chromeos.dev/en/android/design) covers large-screen Material 3 adaptation without separate Ash shell specifications.

---

## 2. Color System and Dynamic Color (Monet / `ColorPaletteController`)

### 2.1. Three-Tier Token Architecture

The ChromeOS color system follows the three-tier Material 3 model ([`m3.material.io/styles/color/system/overview`](https://m3.material.io/styles/color/system/overview)), implemented in [`ui/chromeos/styles/`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/) and [`ash/style/ash_color_mixer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/ash_color_mixer.cc):

1. **Reference tokens (`cros.ref.*`)** from [`ui/chromeos/styles/cros_ref_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_ref_colors.json5): base tonal palettes (independent of light/dark mode). These include standard tones `0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95, 99, 100` for `primary`, `secondary`, `tertiary`, `error`, `neutral`, and `neutralvariant`, plus ChromeOS-specific intermediate tones:
   - `secondary12`, `secondary15` (used for dark window headers `cros.sys.header`);
   - `neutral8`, `neutral15`, `neutral25` (used for app backgrounds `cros.sys.app-base`, `base-highlight`, and unfocused headers `header-unfocused`).
   In `AddRefPalette()` ([`ash/style/ash_color_mixer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/ash_color_mixer.cc)), these map 1-to-1 to the base `ui::kColorRef*` tokens.
2. **System tokens (`cros.sys.*`)** from [`ui/chromeos/styles/cros_sys_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_sys_colors.json5): semantic roles for light and dark themes (`light` / `dark`), built via references to `cros.ref.*`, `rgba(...)` alpha values, and `blend(...)` operations.
3. **Legacy layer (`cros.*` and `kColorAsh*`)** from [`ui/chromeos/styles/cros_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_colors.json5) and [`ui/chromeos/styles/cros_palette.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_palette.json5): the older static Google Grey/Blue/Green/Red/Yellow/Orange/Pink/Purple/Cyan palette (GM2). In `AddCrosStylesColorMixer()`, `RemapLegacySemanticColors()` runs on top of it, redirecting values to `cros.sys.*` (e.g., `cros-bg-color` -> `cros.sys.app-base`, `cros-bg-color-elevation-1..5` -> `cros.sys.base-elevated`).

### 2.2. Wallpaper Seed Extraction and Palette Lifecycle

Dynamic theme generation and propagation are managed by `ColorPaletteController` ([`ash/style/color_palette_controller.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/color_palette_controller.h), [`ash/style/color_palette_controller.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/color_palette_controller.cc)). A palette is uniquely defined by `ColorPaletteSeed`:
- `seed_color` (`SkColor`, defaulting to `gfx::kGoogleBlue400` = `#669df6`);
- `scheme` (`ash::style::mojom::ColorScheme`);
- `color_mode` (`ui::ColorProviderKey::ColorMode`: `kLight` or `kDark`).

Wallpaper color extraction runs in [`ash/wallpaper/wallpaper_utils/wallpaper_color_calculator.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/wallpaper/wallpaper_utils/wallpaper_color_calculator.cc):
1. The wallpaper image is downscaled preserving aspect ratio so its largest dimension does not exceed `256 px` (`kWallpaperSizeForColorCalculation = 256`, `RESIZE_GOOD` filter). If area `<= 100 px`, calculation runs synchronously; otherwise it runs on the `USER_VISIBLE` background thread pool.
2. Two colors are computed:
   - **Celebi** (`ComputeWallpaperSeedColor(resized_image)` from Material Color Utilities' quantizer and scorer). Used for all new users, during OOBE, and after any user wallpaper change.
   - **K-Means** (`color_utils::CalculateKMeanColorOfBitmap`, followed by `ColorUtil::AdjustKMeansColor`). Retained only for legacy profiles upgraded from older ChromeOS versions (`prefs::kDynamicColorUseKMeans == true`), and only while `kTonalSpot` is active prior to the first manual wallpaper change.
3. On wallpaper, theme (`DarkLightModeController`), or user setting changes, `ColorPaletteControllerImpl::NotifyObservers()` passes the tuple `(color_mode, seed_color, scheme_variant)` to `ui::OsSettingsProviderAsh`, rebuilding `ui::ColorProvider` for all native windows and WebUI.

### 2.3. Color Schemes (`ColorScheme`) and HCT Math

The `ColorScheme` enum is defined in [`ash/style/mojom/color_scheme.mojom`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/mojom/color_scheme.mojom) with 5 modes:
- `kStatic = 0`: fixed color manually picked by the user (ignores wallpaper). In `ToVariant()` ([`ash/style/color_palette_controller.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/color_palette_controller.cc)), it maps to `SchemeVariant::kNeutral`.
- `kTonalSpot = 1`: default scheme for standard wallpapers.
- `kNeutral = 2`: muted scheme; selected by default for dynamic Time-of-Day wallpapers (`IsTimeOfDayWallpaperEnabled()`).
- `kExpressive = 3`: high-contrast scheme with a primary hue rotation.
- `kVibrant = 4`: maximum-chroma scheme.

All tonal palettes are generated in perceptual **HCT (Hue-Chroma-Tone)** space by `material_color_utilities` via `ui::GeneratePalette()` in [`ui/color/dynamic_color/palette_factory.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/color/dynamic_color/palette_factory.cc). The table below lists the exact hue/chroma transformations of the source hue `H` for each scheme:

| `SchemeVariant` | Primary (Hue, Chroma) | Secondary (Hue, Chroma) | Tertiary (Hue, Chroma) | Neutral (Chroma) | NeutralVariant (Chroma) | Error (Hue, Chroma) |
|---|---|---|---|---|---|---|
| `kTonalSpot` | `H`, `C=40` | `H`, `C=16` | `H+60°`, `C=24` | `C=6` | `C=8` | `25°`, `C=84` |
| `kVibrant` | `H`, `C=200`* | `H + rot_s(H)`, `C=24` (`+10°..+18°`) | `H + rot_t(H)`, `C=32` (`+20°..+35°`) | `C=8` | `C=12` | `25°`, `C=84` |
| `kNeutral` (and `kStatic`) | `H`, `C=12` (`C=20` when `H∈(260°,315°]`) | `H`, `C=8` | `H`, `C=16` | `C=2` | `C=2` | `25°`, `C=84` |
| `kExpressive` | `H-90°`, `C=40` | `H + rot_s(H)`, `C=24` (`+20°..+95°`) | `H + rot_t(H)`, `C=32` (`+15°..+120°`) | `C=8` | `C=12` | `25°`, `C=84` |

*\*`C=200` in `kVibrant` is clamped by HCT to the maximum physically reproducible sRGB chroma at each tone.*
*Edge case (`crbug.com/1457314`): if `seed_color == #000000`, `GeneratePalette()` substitutes `#010101` so libmonet does not resolve to pink instead of baseline blue.*

### 2.4. Harmonized, Sparkle, and Gaming Colors

In addition to the six standard Material 3 palettes, `AddCrosStylesColorMixer()` adds three specialized sets:

1. **Harmonized status colors (`red`, `green`, `blue`, `yellow`)** ([`ash/style/harmonized_colors.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/harmonized_colors.cc)): instead of a continuous hue shift, it uses a 4-sector lookup table keyed by the seed color's HSV hue (`≤49°`, `≤159°`, `≤219°`, `≤360°`). Each sector defines base colors for red (`#F95C45`, `#EA7135`, `#EA6235`, `#EA3553`), green (`#5BA22F`, `#4FA834`, `#34A866`, `#34A87A`), yellow (`#EF9800`, `#FBBC04`, `#FBC104`, `#FBA904`), and blue (`#3F5AA9`, `#00829D`, `#00829D`, `#3F5AA9`), from which a `TonalPalette` is built. These back `cros.sys.success`, `cros.sys.warning`, `cros.sys.error`, `cros.sys.progress`, and their containers. Exception: `cros.sys.privacy-indicator` (`#146c2e` light / `#37be5f` dark) is never tinted.
2. **Sparkle tokens (`analog`, `muted`, `complement`)** ([`ash/style/sparkle_colors.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/sparkle_colors.cc)): selected by the seed color's HCT hue angle:
   - when `49° < angle < 121°`: `analog` (`H=283, C=60`), `muted` (`H=273, C=35`), `complement` (`H=170, C=30`);
   - for all other angles (including default blue `217°`): `analog` (`H=303, C=60`), `muted` (`H=293, C=35`), `complement` (`H=150, C=30`).
3. **Gaming colors (`gaming-control-button-*`)** ([`ash/style/ash_color_mixer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/ash_color_mixer.cc)): always computed under `kVibrant` (`primary40/50/80` tones) regardless of the user's selected system scheme.

### 2.5. Key Surface and Accent System Roles (`cros.sys.*`)

Sources: [`ui/chromeos/styles/cros_sys_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_sys_colors.json5) and [`ash/style/ash_color_mixer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/ash_color_mixer.cc).

| Token `cros.sys.*` | Light Theme (`light`) | Dark Theme (`dark`) | Purpose |
|---|---|---|---|
| `primary` / `on-primary` | `primary40` / `primary100` | `primary80` / `primary20` | Primary accents, active buttons (`PillButton::kPrimary`), switches, sliders |
| `primary-container` / `on-primary-container` | `primary90` / `primary10` | `blend(primary30 @ 8%, secondary30)` / `primary90` | Application containers |
| `system-primary-container` / `system-on-primary-container` | `primary80` / `primary10` | `primary80` / `primary10` | Active Quick Settings tiles, active Status Area pills, active slider fill, active `IconButton` (identical in both themes for high shell prominence) |
| `secondary` / `secondary-container` | `secondary40` / `secondary90` | `secondary80` / `secondary30` | Secondary accents, Shelf running-app indicators |
| `app-base` | `neutral99` | `neutral8` | Base window background for apps (SWA / WebUI) |
| `app-base-shaded` | `neutralvariant95` | `neutral0` | Recessed background (sidebars, backing behind app cards) |
| `base-elevated` | `neutralvariant100` | `blend(primary80 @ 11%, blend(neutral80 @ 2%, neutral10))` | Elevated app surfaces and dialogs (`dialog-container`) |
| `header` / `header-unfocused` | `secondary90` / `blend(secondary90 @ 28%, neutralvariant90)` | `secondary12` / `blend(secondary12 @ 60%, neutral25)` | Active and inactive window titlebars (`kColorFrameActive` / `kColorFrameInactive`) |
| `surface` | `neutral99` | `neutral10` | Base M3 surface tone |
| `surface1`..`surface5` | `primary40` @ `5 / 8 / 11 / 12 / 14%` over `neutral99` | `primary80` @ `5 / 8 / 11 / 12 / 14%` over `neutral10` | Tonal elevation (levels 1–5) |
| `system-base` | `neutralvariant90` | `neutralvariant0` | Opaque background for maximized Shelf and tablet in-app Shelf |
| `system-base-elevated` | `surface3 @ 90%` | `surface3 @ 90%` | Translucent background for system bubbles (Quick Settings, Launcher, Notification Center, Shelf, context menus) when blur is enabled |
| `system-base-elevated-opaque` | `surface3` (100%) | `surface3` (100%) | Opaque fallback for system bubbles when blur is disabled (RAM ≤ 4 GiB) |
| `system-on-base` | `neutralvariant99 @ 60%` | `neutralvariant40 @ 50%` | Cards and controls atop system surfaces (inactive `FeatureTile`, `RoundedContainer`, notification cards, inactive Status Area pills) |
| `system-on-base-opaque` | `neutralvariant95` | `neutralvariant30` | Opaque variant of `system-on-base` when blur is disabled |
| `system-on-base1` | `neutral10 @ 6%` | `neutral99 @ 10%` | Subtle secondary highlight atop system surfaces |
| `on-surface` / `on-surface-variant` | `neutral10` / `neutralvariant30` | `neutral90` / `neutralvariant80` | Primary and secondary text, system icons |
| `disabled` / `disabled-container` | `on-surface @ 38%` / `on-surface @ 12%` | `on-surface @ 38%` / `on-surface @ 12%` | Disabled elements and their backgrounds |
| `separator` | `neutral10 @ 14%` | `neutral90 @ 14%` | Dividers in menus, lists, and Launcher |
| `scrim` / `scrim2` | `neutralvariant60 @ 60%` / `secondary90 @ 60%` | `neutralvariant0 @ 60%` / `secondary30 @ 48%` | Backdrop dimming under modals and overlays |
| `system-highlight` / `system-border` | `neutral100 @ 16%` / `neutral0 @ 8%` | `neutral100 @ 6%` / `neutral0 @ 8%` | Inner specular highlight and outer stroke of `HighlightBorder` |
| `highlight-shape` / `highlight-text` | `primary70 @ 30%` / `primary70 @ 60%` | `primary70 @ 30%` / `primary70 @ 60%` | Shape selection, active radio slider track, and text selection |

---

## 3. Typography

The ChromeOS typography system is defined in two synchronized locations:
- For WebUI and System Web Apps: [`ui/chromeos/styles/cros_gm3_typography.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_gm3_typography.json5) (replacing [`ui/chromeos/styles/cros_typography.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_typography.json5)).
- For native Ash UI (Views C++): [`ash/style/typography.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/typography.cc) (`ash::TypographyProvider`).

### 3.1. Font Families and WebUI vs. Ash C++ Divergence

In GM2 (`cros_typography.json5`), `Google Sans` was used for headings while `Roboto` was used for body text, buttons, and labels. In GM3 (`cros_gm3_typography.json5`), the UI moved entirely to the Google Sans family:
- **Display (`display_0`..`display_7`)**: `Google Sans` (`Regular`, `Medium`, `Bold`), fallback `Roboto`, `sans-serif`.
- **Title, Headline, Button, Body, Annotation, Label**: `Google Sans Text` (`Regular`, `Medium`, `Bold`), fallback `Google Sans`, `Roboto`, `sans-serif`.

In native C++ (`ash/style/typography.cc`), an open limitation remains: `TODO(b/256663656): Fix to render in Google Sans Text` — `FontNames()` in `TypographyProviderImpl` returns `{"Google Sans", "Roboto"}` for all `kCros*` tokens (Linux fontconfig handles fallback to `Noto Sans`). All legacy `kLegacy*` tokens automatically map to `kCros*` (`kLegacyTitle2` -> `kCrosTitle1`, `kLegacyHeadline2` -> `kCrosHeadline1`). Neither token file specifies explicit tracking (`letter-spacing`).

### 3.2. Complete GM3 Type Scale

Consolidated from [`ui/chromeos/styles/cros_gm3_typography.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_gm3_typography.json5) and [`ash/style/typography.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/typography.cc):

| Role / WebUI Token | Ash C++ Token | Font Family (WebUI) | Size (px/dp) | Weight | Line-height (px/dp) |
|---|---|---|---|---|---|
| `display_0` | `kCrosDisplay0` | Google Sans Medium | 52 | 500 | 60 |
| `display_0-regular` | *(WebUI only)* | Google Sans Regular | 52 | 400 | 60 |
| `display_1` | `kCrosDisplay1` | Google Sans Medium | 44 | 500 | 52 |
| `display_2` | `kCrosDisplay2` | Google Sans Medium | 36 | 500 | 44 |
| `display_3` / `display_3-regular` | `kCrosDisplay3` / `kCrosDisplay3Regular` | Google Sans Medium / Regular | 32 | 500 / 400 | 40 |
| `display_4` | `kCrosDisplay4` | Google Sans Medium | 28 | 500 | 36 |
| `display_5` | `kCrosDisplay5` | Google Sans Medium | 24 | 500 | 32 |
| `display_6` / `display_6-regular` | `kCrosDisplay6` / `kCrosDisplay6Regular` | Google Sans Medium / Regular | 22 | 500 / 400 | 28 |
| `display_7` | `kCrosDisplay7` | Google Sans Medium | 18 | 500 | 24 |
| `title_1` | `kCrosTitle1` | Google Sans Text Medium | 16 | 500 | 24 |
| `title_2` | `kCrosTitle2` | Google Sans Text Bold | 13 | 700 | 20 |
| `headline_1` | `kCrosHeadline1` | Google Sans Text Medium | 15 | 500 | 22 |
| `button_1` | `kCrosButton1` | Google Sans Text Medium | 14 | 500 | 20 |
| `button_2` | `kCrosButton2` | Google Sans Text Medium | 13 | 500 | 20 |
| `body_0` | `kCrosBody0` | Google Sans Text Regular | 16 | 400 | 24 |
| `body_1` | `kCrosBody1` | Google Sans Text Regular | 14 | 400 | 20 |
| `body_2` | `kCrosBody2` | Google Sans Text Regular | 13 | 400 | 20 |
| `annotation_1` | `kCrosAnnotation1` | Google Sans Text Regular | 12 | 400 | 18 |
| `annotation_2` | `kCrosAnnotation2` | Google Sans Text Regular | 11 | 400 | 16 |
| `label_1` | `kCrosLabel1` | Google Sans Text Medium | 10 | 500 | 10 |
| `label_2` | `kCrosLabel2` | Google Sans Text Regular | 10 | 400 | 10 |

Ash component usage examples:
- `PillButton` and `QsBatteryInfoViewBase`: `kCrosButton2` (13/20, Medium) ([`ash/style/pill_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/pill_button.cc), [`ash/system/unified/quick_settings_footer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/quick_settings_footer.cc)).
- `FeatureTile` (Primary): title `kCrosButton2` (13/20), subtitle `kCrosAnnotation1` (12/18); `FeatureTile` (Compact): `kCrosAnnotation2` (11px) with reduced `line_height = 14` ([`ash/system/unified/feature_tile.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/feature_tile.cc)).
- System tooltips (`StyleUtil::CreateAshStyleTooltipView`): `kCrosAnnotation1` (12/18, max 3 lines) ([`ash/style/style_util.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/style_util.cc)).
- `SystemTextfield`: `Small` -> `kCrosAnnotation1`, `Medium` -> `kCrosBody1`, `Large` -> `kCrosBody0` ([`ash/style/system_textfield.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/system_textfield.cc)).
- Notifications (`AshNotificationView`): title `Google Sans` 13px Medium, body and secondary labels 12px Regular ([`ash/system/notification_center/message_center_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/message_center_constants.h), [`ash/system/notification_center/views/ash_notification_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/views/ash_notification_view.cc)).

---

## 4. Geometry, Shapes, Shadows, and Materials (Blur / Translucency)

### 4.1. Corner Radius Hierarchy

ChromeOS uses a strict radius hierarchy from 2 dp up to full pills (`height / 2`), applying the signature **"16 dp outer / 4 dp inner"** pattern to grouped lists and paired controls:

| Surface / Component | Radius (dp) | Source |
|---|---|---|
| Quick Settings bubble (`UnifiedSystemTrayBubble`) | **24** | [`ash/system/unified/unified_system_tray_bubble.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/unified_system_tray_bubble.cc) |
| Notification Center bubble (`NotificationCenterBubble`) | **24** | [`ash/system/notification_center/notification_center_bubble.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/notification_center_bubble.cc) |
| Launcher bubble (`AppListBubbleView`) and standard `TrayBubbleView` | **16** (`kBubbleCornerRadius`) | [`ash/bubble/bubble_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/bubble/bubble_constants.h), [`ash/app_list/views/app_list_bubble_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/views/app_list_bubble_view.cc) |
| `FeatureTile` (Primary and Compact) | **16** (inner icon button: **12**) | [`ash/system/unified/feature_tile.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/feature_tile.cc) |
| `RoundedContainer` (list cards in detailed views) | **16** outer / **4** adjacent | [`ash/style/rounded_container.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/rounded_container.h) |
| Notification cards (popup toasts and outer cards in center) | **16** outer / **4** adjacent in stack | [`ash/system/notification_center/message_center_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/message_center_constants.h), [`ash/system/notification_center/views/message_view_container.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/views/message_view_container.cc) |
| Application windows (when `IsRoundedWindowsEnabled()`) and PiP | **12** (all 4 corners); fallback: **2** top / **0** bottom | [`chromeos/ui/base/chromeos_ui_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/base/chromeos_ui_constants.h), [`chromeos/ui/frame/frame_utils.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/frame/frame_utils.cc) |
| Window thumbnails in Overview (`WindowMiniView`) | **12** | [`ash/wm/wm_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/wm/wm_constants.h) |
| Status Area pills (`TrayBackgroundView`, `DateTray`, `UnifiedSystemTray`) | **16** (`32 / 2`) outer side / **4** (`kUnifiedTrayNonRoundedSideRadius`) adjacent side | [`ash/system/tray/tray_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/tray/tray_constants.h), [`ash/system/tray/tray_background_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/tray/tray_background_view.cc) |
| Shelf control buttons (`ShelfControlButton`, `HomeButton`) | **18** in clamshell (`36 / 2`), **20** in tablet (`40 / 2`) | [`ash/shelf/shelf_config.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_config.cc) |
| `PillButton` (height 32 or 36 dp) and `IconButton` (20–48 dp) | Full pill (`min(w, h) / 2`) | [`ash/style/pill_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/pill_button.cc), [`ash/style/icon_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/icon_button.cc), [`ash/style/style_util.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/style_util.cc) |
| Quick Settings sliders (`QuickSettingsSlider`) | Filled track **16** (height 32 dp), empty track **2** (height 4 dp); audio radio: **18** active / **8** inactive | [`ash/system/unified/quick_settings_slider.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/quick_settings_slider.cc) |
| Tooltips (`TooltipViewAura`) | **6** (padding `5 × 8 dp`) | [`ash/style/style_util.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/style_util.cc) |
| `SystemTextfield` | **4** | [`ash/style/system_textfield.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/system_textfield.cc) |
| Shelf drag handle (`DragHandle`, `80 × 4 dp`) | **2** | [`ash/shelf/shelf_widget.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_widget.cc), [`ash/shelf/shelf_config.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_config.cc) |

### 4.2. Elevation, Shadows (`SystemDecoration`), and `HighlightBorder`

In Chromium `main`, system shadows and outline borders are unified in [`ash/style/system_decoration.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/system_decoration.cc), which wraps `ui::decoration::ShadowWithHighlightBorder`.

#### ChromeOS System UI Shadow Levels
`SystemDecoration::ShadowType` defines exactly three non-zero levels:
- `kElevation4` (elevation = `4`)
- `kElevation12` (elevation = `12`, used by `kBubbleShadowType` for system bubbles)
- `kElevation24` (elevation = `24`, top level: windows, modal dialogs)

`ShadowValue::MakeChromeOSSystemUIShadowValues()` in [`ui/gfx/shadow_value.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/gfx/shadow_value.cc) differs from classic Material Design (`MakeMdShadowValues`, where key shadow blur is `2 * elevation`):
- **Key shadow**: offset `(0, elevation)`, CSS blur `= elevation` (`2 * elevation` passed to Skia due to `kBlurCorrection = 2`).
- **Ambient shadow**: offset `(0, 0)`, CSS blur `= elevation`.

Shadow colors are defined in [`ash/style/ash_color_mixer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/ash_color_mixer.cc) (lines 631–649) and [`ui/chromeos/styles/cros_sys_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_sys_colors.json5):
- Base shadow color `cros.sys.shadow`: `neutral30` (light theme) / `neutral0` (dark theme).
- In native Ash for levels 4, 12, and 24: `ambient` = 10% (`kAlpha10`), `key` = 20% (`kAlpha20`). In dark theme, levels 4 and 12 force the base color to `neutral0`. Elevation changes animate shadow opacity over `100 ms` (`kShadowAnimationDuration` in [`ui/decoration/shadow.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/decoration/shadow.cc)).
- In WebUI GM3 ([`ui/chromeos/styles/cros_gm3_shadows.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_gm3_shadows.json5)), the equivalent three levels are:
  - `app_elevation_1_shadow`: `0px 0px 4px 0px var(--cros-sys-shadow_key), 0px 4px 4px 0px var(--cros-sys-shadow_ambient)`
  - `app_elevation_3_shadow`: `0px 0px 12px 0px var(--cros-sys-shadow_key), 0px 12px 12px 0px var(--cros-sys-shadow_ambient)`
  - `app_elevation_5_shadow`: `0px 0px 24px 0px var(--cros-sys-shadow_key), 0px 24px 24px 0px var(--cros-sys-shadow_ambient)`
  *(Note: in [`ash/constants/ash_features.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/constants/ash_features.cc), `kSystemTrayShadow` is disabled by default (`FEATURE_DISABLED_BY_DEFAULT`), so `TrayBubbleView` system bubbles rely on blur, tonal contrast, and `HighlightBorder` rather than drop shadows.)*

#### Dual-Stroke `HighlightBorder`
Translucent and dark system surfaces (Quick Settings, Notification Center, Launcher, toasts, translucent Shelf) are outlined by a dual stroke in [`ui/decoration/highlight_border.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/decoration/highlight_border.cc):
- **Inner highlight (`cros.sys.system-highlight`)**: `neutral100` at **16%** opacity in light theme and **6%** in dark theme (simulating a glass specular edge).
- **Outer border (`cros.sys.system-border` / `system-border1`)**: `neutral0` at **8%** opacity (or **6%** in light theme for `system-border1` over shadows).
This pair guarantees a crisp bubble edge on both light and dark wallpapers even without a shadow.

### 4.3. Background Blur and Translucency

The ChromeOS shell material model uses shared constants from [`ash/style/style_util.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/style_util.h):
- **Blur sigma**: `StyleUtil::kBackgroundBlurSigma = 30.f` (`kShelfBlurRadius = 30` in [`ash/shelf/shelf_widget.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_widget.cc)).
- **Backdrop filter quality**: `StyleUtil::kBackgroundBlurQuality = 0.33f` (1/3 downsampling for compositor performance).
- **Standard blurred layer opacities**:
  - System bubbles (`TrayBubbleView`, `AppListBubbleView`, default `Shelf`, Ash context menus): `cros.sys.system-base-elevated` = `surface3` at **90% opacity** (`rgba($cros.sys.surface3.rgb, 0.9)`).
  - Popup notification toasts: `kColorAshShieldAndBase80` = `surface3` at **80% opacity** ([`ash/system/notification_center/notification_style_utils.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/notification_style_utils.cc)).
  - Lock/login screen background over unblurred wallpaper: `kColorAshShieldAndBase80` (`surface3 @ 80%`) ([`ash/shelf/shelf_background_animator.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_background_animator.cc)).
- [`ash/style/blurred_background_shield.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/blurred_background_shield.cc) automatically disables blur (`0.0f`) if the resulting color is opaque (`alpha == 255`). On devices with `<= 4 GiB` RAM (`!IsSystemBlurEnabled()`), blur is disabled system-wide and backgrounds fall back to `cros.sys.system-base-elevated-opaque`.

---

## 5. Key ChromeOS Shell Components (System UI)

### 5.1. Shelf and Status Area

Sources: [`ash/shelf/shelf_config.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_config.cc), [`ash/shelf/shelf_widget.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_widget.cc), [`ash/shelf/shelf_app_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_app_button.cc), [`ash/system/tray/tray_background_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/tray/tray_background_view.cc), [`ash/system/unified/date_tray.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/date_tray.cc).

- **Shelf height (`ShelfConfig::GetShelfSize`)**:
  - Clamshell (laptop) mode: fixed **48 dp**.
  - Tablet mode (home screen / Hotseat): **56 dp** (normal) or **48 dp** (dense when screen width or height `<= 600 dp`, `kDenseShelfScreenSizeThreshold = 600`).
  - Tablet in-app shelf: **40 dp** (normal) or **36 dp** (dense). Shows `DragHandle` at `80 × 4 dp` (`120 × 4 dp` on lock screen), corner radius `2 dp`.
- **App buttons and icons**:
  - Button cell size (`HotseatDensity`): `56 dp` (normal) / `52 dp` (semi-dense) / `48 dp` (dense).
  - App icon size: `44 dp` (normal) / `40 dp` (semi-dense) / `36 dp` (dense); spacing between buttons `8 dp` (`shelf_button_spacing_`); outer group margin `12 dp` (clamshell) or `16 dp` (tablet).
  - System control buttons (`HomeButton`, `BackButton`): `36 dp` in clamshell (`6 dp` edge margin), `40 dp` in tablet (`8 dp` edge margin).
- **App state indicators on Shelf (`ShelfAppButton`)**:
  - Running (inactive) app: **6 dp** bar, **2 dp** thick, color `cros.sys.secondary` (`0x80` = 50% alpha when inactive).
  - Active (focused) app: **12 dp** bar, **2 dp** thick, color `cros.sys.on-surface` (100% opacity).
  - Indicator offset from Shelf edge: `1 dp`. Notification badge on icon: circle of diameter `14/64` of icon size.
- **Shelf background**:
  - On desktop: `cros.sys.system-base-elevated` (`surface3 @ 90%`) + blur sigma `30`.
  - With maximized window or tablet in-app: opaque `cros.sys.system-base`.
  - Shelf and hotseat background transition duration: `300 ms`.
- **Status Area (right-side system area)**:
  - Base pill height (`kTrayItemSize`): **32 dp**, outer corner radius **16 dp**, inner adjoining corner radius **4 dp** (`kUnifiedTrayNonRoundedSideRadius`).
  - Corner grouping: `DateTray` (date pill opening Calendar / Glanceables) uses `kStartRounded` (16 dp left, 4 dp right), `UnifiedSystemTray` (time, Wi-Fi, battery) mates with it on the opposite end, and when notifications are present `NotificationCenterTray` is also styled as `kStartRounded`.
  - Pill colors (`TrayBackgroundView::UpdateBackgroundColor`):
    - Inactive on opaque/normal Shelf: `cros.sys.system-on-base`; on translucent Shelf (tablet home / lock screen): `cros.sys.system-base-elevated` + `HighlightBorder` + blur `30`.
    - Active (bubble open): `cros.sys.system-primary-container` (icons and text switch to `cros.sys.system-on-primary-container`).
  - Status Area icon sizes: system icons `18 dp` (`kUnifiedTrayIconSize`), battery `20 dp` (`kUnifiedTrayBatteryIconSize`), spacing between icons `6 dp`, container horizontal padding `12 dp`.

### 5.2. Quick Settings (`UnifiedSystemTrayBubble` / `QuickSettingsView`)

Sources: [`ash/system/unified/unified_system_tray_bubble.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/unified_system_tray_bubble.cc), [`ash/system/unified/quick_settings_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/quick_settings_view.cc), [`ash/system/unified/feature_tile.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/feature_tile.cc), [`ash/system/unified/feature_tiles_container_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/feature_tiles_container_view.cc), [`ash/system/unified/quick_settings_slider.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/quick_settings_slider.cc), [`ash/system/unified/quick_settings_footer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/quick_settings_footer.cc).

- **Bubble geometry**: width **400 dp** (`kWideTrayMenuWidth`), corner radius **24 dp** (`kSystemTrayBubbleCornerRadius`), detailed subpage height (Wi-Fi, Bluetooth, Audio, Calendar) **464 dp** (`kDetailedViewHeight`). Background `cros.sys.system-base-elevated` + blur sigma `30` + `HighlightBorder`.
- **Vertical layout of `QuickSettingsView`**:
  1. `QuickSettingsHeader` (managed device indicators / channels).
  2. `FeatureTilesContainerView` (tile grid, up to 4 rows per page, or up to 3 rows when media player is shown; top/bottom page padding `16 dp`, horizontal row padding `16 dp`, row spacing `8 dp`, tile spacing `8 dp`).
  3. `PaginationView` (shown when > 1 tile page exists, bottom margin `8 dp`).
  4. `QuickSettingsMediaViewContainer` (embedded media controls).
  5. `sliders_container_` (volume and brightness sliders, top margin `4 dp`).
  6. `QuickSettingsFooter` (padding `16 dp`, item spacing `8 dp`: power button, battery pill `QsBatteryInfoViewBase` using `cros.sys.positive-container` or `cros.sys.system-warning-container` in Battery Saver, sign-out / user avatar, settings button).
- **`FeatureTile` tiles**:
  - Row weight grid (max row weight = `4`):
    - **Primary tile**: `180 × 64 dp` (weight `2`), horizontal layout. Left icon zone `36 × 52 dp` (radius `12 dp`, padding `6 dp`, icon `20 dp`), center `label_` (`kCrosButton2`) and `sub_label_` (`kCrosAnnotation1`), optional right drill-in chevron (`20 dp`). Supports split click: icon toggles state, tile body opens detailed view.
    - **Compact tile**: `86 × 64 dp` (weight `1`), vertical layout: `20 × 20 dp` icon on top, `kCrosAnnotation2` label (1–2 lines, `line_height = 14 dp`) below.
  - Tile corner radius: `16 dp`. Colors:
    - Off: background `cros.sys.system-on-base`, icon & title `cros.sys.on-surface`, subtitle `cros.sys.on-surface-variant`, ripple `cros.sys.ripple-neutral-on-subtle`.
    - On: background `cros.sys.system-primary-container`, text & icon `cros.sys.system-on-primary-container`, ripple `cros.sys.ripple-primary`.
    - Disabled: background `cros.sys.disabled-container`, text & icon `cros.sys.disabled`.
- **Sliders (`QuickSettingsSlider`)**:
  - Active (filled) bar: thick pill of height **32 dp** (`kFullSliderRoundedRadius = 16 dp`), color `cros.sys.system-primary-container` (when muted: `cros.sys.disabled-opaque`).
  - Unfilled track: thin bar of height **4 dp** (`kEmptySliderRoundedRadius = 2 dp`), color `cros.sys.system-on-base` (when muted: `cros.sys.disabled-container`).
  - In Audio subpage (`kRadioActive` / `kRadioInactive`): track and thumb height `36 dp`, active radius `18 dp`, inactive `8 dp`, active track `cros.sys.highlight-shape`.

### 5.3. Notification Center and Popup Toasts

Sources: [`ash/system/notification_center/notification_center_bubble.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/notification_center_bubble.cc), [`ash/system/notification_center/views/notification_center_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/views/notification_center_view.cc), [`ash/system/notification_center/views/message_view_container.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/views/message_view_container.cc), [`ash/system/notification_center/message_center_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/message_center_constants.h), [`ash/system/notification_center/notification_style_utils.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/notification_style_utils.cc).

- **Notification Center bubble**: separate from Quick Settings (has its own `NotificationCenterTray` pill button). Width **400 dp** (`kNotificationInMessageCenterWidth = 384 dp` + `2 × 8 dp` inner `kMessageCenterPadding`), corner radius **24 dp**, translucent background `cros.sys.system-base-elevated` + blur `30` + `HighlightBorder`.
- **List structure and stack**:
  - Scrollable region (`scroller_`) with `16 dp` clipping and `16 dp` top/bottom scrollbar insets.
  - Pinned notifications (ongoing processes) and regular notifications are separated by `8 dp` spacing.
  - Bottom `StackedNotificationBar` (`32 dp` tall, shows up to 3 `18 dp` icons of scrolled-off notifications plus the "Clear all" button).
- **Card geometry and dynamic corner rounding**:
  - Card width in center: `384 dp`, vertical gap between cards `2 dp` (`kMessageListNotificationSpacing`).
  - The first card has top radius **16 dp**, the last card has bottom radius **16 dp**, and adjacent inner corners in the stack use **4 dp**.
  - **Swipe micro-interaction** (`MessageViewContainer::OnSlideStarted` / `OnSlideEnded`): while swiping, the dragged card transitions to **16 dp** on all four corners, and neighboring cards above/below temporarily round their facing edges from `4 dp` to `16 dp`. If the swipe is cancelled, corners revert to `4 dp`.
  - Grouped app notifications: collapsed group shows a compact summary (`kGroupedCollapsedSummaryInsets = TLBR(0, 50, 0, 16)`), spacing between child items `4 dp` (collapsed) / `0 dp` (expanded).
- **Popup toasts vs. center cards**:
  - Toast: all corners `16 dp`, background `kColorAshShieldAndBase80` (`surface3 @ 80%`) + blur sigma `30` + `HighlightBorderOnShadow`.
  - Center card: background `cros.sys.system-on-base` (or `system-on-base-opaque` without blur). App icon `24 dp` (inner glyph `16 dp`), large right-side preview image `48 × 48 dp`. In dark theme, notification accent colors are boosted to a minimum contrast ratio of `6.0:1` (`kDarkModeMinContrastRatio = 6.0`).

### 5.4. Launcher (App List Bubble)

Sources: [`ash/app_list/app_list_bubble_presenter.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/app_list_bubble_presenter.cc), [`ash/app_list/views/app_list_bubble_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/views/app_list_bubble_view.cc), [`ash/app_list/views/search_box_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/views/search_box_view.cc), [`ash/public/cpp/app_list/app_list_config.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/public/cpp/app_list/app_list_config.cc).

- **Dimensions and positioning (clamshell bubble launcher)**:
  - Width: **640 dp** when work area width `>= 1200 dp`, or **544 dp** when `< 1200 dp`.
  - Default height: **688 dp** (adaptively shrinks on small screens leaving `shelf_size + 16 dp` headroom, or expands up to half work-area height on tall displays).
  - Margin from work area edge and Shelf: **8 dp** (`kWorkAreaPadding = 8`).
  - Corner radius: **16 dp** (`kBubbleCornerRadius`), background `cros.sys.system-base-elevated` (or `opaque`) + blur sigma `30` (quality `0.33`) + `SystemDecoration` with `HighlightBorder` (no shadow).
  - Inner separator below search box: `1 dp`, color `cros.sys.separator`.
- **Search box (`SearchBoxView`)**: bubble-mode insets `TLBR(4, 4, 4, 0)`, focus ring radius **28 dp** (`2 dp` stroke, `4 dp` inset).
- **App grid (`AppListConfig`)**:
  - Clamshell bubble launcher uses dense configuration `AppListConfigType::kDense`: cell **80 × 88 dp**, icon **48 dp** (visible size `44 dp`), folder icon `50 dp` (inner mini-icons `24 dp`), label `line_height = 18 dp`.
  - Fullscreen tablet launcher uses `AppListConfigType::kRegular`: cell **96 × 120 dp**, icon **64 dp** (visible size `60 dp`), folder icon `68 dp` (mini-icons `32 dp`), label `line_height = 20 dp`, max `20` items per page.
  - New-install indicator: `8 dp` blue dot to the left of the label (`kNewInstallDotSize`). When dragged, the icon scales to `1.2×` over `200 ms`.
- **Open and close animations (`AppListBubbleView`)**:
  - Open: height grows from **75% to 100%** with `8 px` Y offset, curve `Tween::LINEAR_OUT_SLOW_IN`, opacity `0 -> 1` (`LINEAR`), duration **150 ms** (`100 ms` for side Shelf).
  - Close: reverse transition in **100 ms**, curve `Tween::FAST_OUT_LINEAR_IN`.

### 5.5. Windows (Window Frame / Chrome) and Overview

Sources: [`chromeos/ui/base/chromeos_ui_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/base/chromeos_ui_constants.h), [`chromeos/ui/frame/frame_utils.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/frame/frame_utils.cc), [`chromeos/ui/frame/default_frame_header.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/frame/default_frame_header.cc), [`ui/views/window/caption_button_layout_constants.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/views/window/caption_button_layout_constants.cc), [`ash/wm/wm_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/wm/wm_constants.h), [`ash/style/ash_color_mixer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/ash_color_mixer.cc).

- **Window corner radii (`GetWindowRoundedCorners`)**:
  - With `kFeatureManagementRoundedWindows` enabled: all 4 corners of restored and PiP windows are rounded to **12 dp** (`kRoundedWindowCornerRadius = 12`).
  - With flag disabled: top corners **2 dp** (`kRoundedWindowSmallCornerRadius`), bottom **0 dp**.
  - Maximized and fullscreen windows use flat frames without rounding.
- **Titlebar and active/inactive colors**:
  - ChromeOS windows have no visible side or bottom borders: content extends to the window edge, with the resize hit-test extending `6 dp` outward (`6 × 5 = 30 dp` for touch) and `1 dp` inward (`kResizeAreaCornerSize = 16 dp` at corners).
  - Without a third-party theme, titlebar colors are dynamically sourced from the palette (`ash_color_mixer.cc`): active windows use `cros.sys.header` (`secondary90` light / `secondary12` dark), inactive windows use `cros.sys.header-unfocused`.
  - Titlebar color transition on activation/deactivation animates over **240 ms** (`kDefaultFrameColorChangeAnimationDuration`).
  - Title text and button contrast are computed via `color_utils::IsDark(frame_color)` with contrast enforcement (`BlendForMinContrast`). For System Web Apps, caption buttons are dynamically colored with `ui::kColorSysPrimary` (active) and `ui::kColorFrameCaptionButtonUnfocused` (inactive).
- **Window caption buttons (minimize, maximize/multitask, close)**:
  - With rounded windows (`IsRoundedWindowsEnabled()`): width **36 dp**, height **40 dp** (normal and non-browser windows) or **34 dp** (maximized browser).
  - Without rounded windows: width **32 dp**, height **32 dp** (non-browser windows), **34 dp** (maximized browser, `41 dp` in touch mode), `+8 dp` for restored browser.
  - Ink drop on caption buttons: opacity `0.06` (`kInkDropVisibleOpacity` in [`ui/views/window/frame_caption_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/views/window/frame_caption_button.cc)).
- **Overview**:
  - `WindowMiniView` thumbnails have corner radius **12 dp** (`kWindowMiniViewCornerRadius`), preview header height **40 dp** (`kWindowMiniViewHeaderHeight`), and a `2 dp` focus ring with `2 dp` gap (`halo_inset = -3`, `-2` inside SnapGroup).

---

## 6. Interactive States and Motion

### 6.1. State Layers (Hover, Ripple, Pressed, Focus Ring)

Sources: [`ui/chromeos/styles/cros_sys_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_sys_colors.json5), [`ash/style/style_util.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/style_util.h), [`ash/style/style_util.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/style_util.cc).

In GM3 (`cros.sys.*`) tokens, state layers are split into two groups by backdrop contrast: prominent/accented surfaces (`prominent`) and neutral/subtle surfaces (`subtle`):

| State / Token `cros.sys.*` | Light Theme | Dark Theme |
|---|---|---|
| `hover-on-prominent` | `neutral99 @ 10%` | `neutral10 @ 6%` |
| `hover-on-subtle` | `neutral10 @ 6%` | `neutral99 @ 10%` |
| `ripple-primary` | `primary70 @ 32%` | `primary60 @ 32%` |
| `ripple-neutral-on-prominent` | `neutral99 @ 16%` | `neutral10 @ 8%` |
| `ripple-neutral-on-subtle` | `neutral10 @ 12%` | `neutral90 @ 16%` |
| `pressed-on-prominent` | `blend(hover-on-prominent, ripple-neutral-on-prominent)` | same |
| `pressed-on-subtle` | `blend(hover-on-subtle, ripple-neutral-on-subtle)` | same |
| `focus-ring` / `focus-ring-on-primary-container` | `primary40` / `primary40` | `primary80` / `primary40` |

Native Ash rules (`StyleUtil`):
- Base ink-drop opacities for buttons without an explicit token: `kLightInkDropOpacity = 0.08f` (light ink drop on dark background), `kDarkInkDropOpacity = 0.06f` (dark ink drop on light background), using `FloodFillInkDropRipple`.
- **Focus Ring**: configured via `StyleUtil::SetUpFocusRingForView()` with `SetOutsetFocusRingDisabled(true)` and color `cros.sys.focus-ring` (`ui::kColorAshFocusRing`). Standard stroke width is **2 dp** with a **2 dp** gap between the control edge and focus ring (e.g., `PillButton`, `IconButton`, `QuickSettingsSlider`, `Switch`, `SystemTextfield`, `WindowMiniView`; `FeatureTile` uses `3 dp`, `SearchBoxView` uses `4 dp`).

### 6.2. Animation Curves (Motion / `gfx::Tween`)

Sources: [`ui/gfx/animation/tween.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/gfx/animation/tween.h), [`ui/gfx/animation/tween.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/gfx/animation/tween.cc), and [Material 3 Motion](https://m3.material.io/styles/motion/easing-and-duration/tokens-specs).

Chromium Ash uses both classic named curves and the unified `ACCEL_<x>_DECEL_<y>` naming scheme, which directly encodes cubic Bezier control points `(0.01*x, 0, 1 - 0.01*y, 1)`. All core Material 3 curves exist in `gfx::Tween`:

| `gfx::Tween::Type` Identifier | Bezier Parameters | Material 3 Equivalent and Usage |
|---|---|---|
| `EASE_IN_OUT_EMPHASIZED` | `ThreePointCubicBezier(0.05, 0, 0.133333, 0.06, 0.166666, 0.4, 0.208333, 0.82, 0.25, 1)` | **M3 Emphasized**: two-segment curve for expressive on-screen transitions |
| `ACCEL_5_70_DECEL_90` | `CubicBezier(0.05, 0.7, 0.1, 1)` | **M3 Emphasized Decelerate**: starts at peak velocity, smooth deceleration (element entry) |
| `ACCEL_30_DECEL_20_85` | `CubicBezier(0.3, 0, 0.8, 0.15)` | **M3 Emphasized Accelerate**: rapid exit off-screen |
| `ACCEL_90_DECEL_5_70` | `CubicBezier(0.9, 0, 0.95, 0.3)` | Mirrored exit counterpart to `ACCEL_5_70_DECEL_90` |
| `ACCEL_20_DECEL_100` | `CubicBezier(0.2, 0, 0, 1)` | **M3 Standard**: standard transitions |
| `ACCEL_LIN_DECEL_100` | `CubicBezier(0, 0, 0, 1)` | **M3 Standard Decelerate**: quick snap into place |
| `ACCEL_30_DECEL_LIN` | `CubicBezier(0.3, 0, 1, 1)` | **M3 Standard Accelerate** |
| `ACCEL_45_DECEL_88` | `CubicBezier(0.45, 0, 0.12, 1)` | Snappy high-energy transition |
| `FAST_OUT_SLOW_IN` | `CubicBezier(0.4, 0, 0.2, 1)` | Classic M2 Standard (widely retained in base widgets) |
| `LINEAR_OUT_SLOW_IN` | `CubicBezier(0, 0, 0.2, 1)` | Enter stage (e.g., `AppListBubbleView` show) |
| `FAST_OUT_LINEAR_IN` | `CubicBezier(0.4, 0, 1, 1)` | Exit stage (e.g., `AppListBubbleView` hide) |

### 6.3. Typical Shell Transition Durations

| Transition | Duration | Source |
|---|---|---|
| Shadow elevation change (`ui::decoration::Shadow`) | `100 ms` | [`ui/decoration/shadow.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/decoration/shadow.cc) |
| `AppListBubbleView` / `TrayBackgroundView` hide | `100 ms` | [`ash/app_list/views/app_list_bubble_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/views/app_list_bubble_view.cc), [`ash/system/tray/tray_background_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/tray/tray_background_view.cc) |
| `AppListBubbleView` open (bottom / side Shelf) | `150 ms` / `100 ms` | [`ash/app_list/views/app_list_bubble_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/views/app_list_bubble_view.cc) |
| Notification card collapse / expand | `200 ms` / `300 ms` | [`ash/system/notification_center/message_center_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/message_center_constants.h) |
| Window titlebar color change (active <-> inactive) | `240 ms` | [`chromeos/ui/base/chromeos_ui_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/base/chromeos_ui_constants.h) |
| Shelf/hotseat background transition and calendar scroll | `300 ms` | [`ash/shelf/shelf_config.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_config.cc), [`ash/system/time/calendar_utils.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/time/calendar_utils.h) |

---

## Primary Source Index

### Chromium Source Code (`refs/heads/main`)
- ChromeOS style tokens:
  - [`ui/chromeos/styles/cros_ref_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_ref_colors.json5)
  - [`ui/chromeos/styles/cros_sys_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_sys_colors.json5)
  - [`ui/chromeos/styles/cros_colors.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_colors.json5)
  - [`ui/chromeos/styles/cros_palette.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_palette.json5)
  - [`ui/chromeos/styles/cros_gm3_typography.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_gm3_typography.json5)
  - [`ui/chromeos/styles/cros_typography.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_typography.json5)
  - [`ui/chromeos/styles/cros_gm3_shadows.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_gm3_shadows.json5)
  - [`ui/chromeos/styles/cros_shadows.json5`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/chromeos/styles/cros_shadows.json5)
- Ash / UI style, color, and decoration subsystems:
  - [`ash/style/ash_color_mixer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/ash_color_mixer.cc)
  - [`ash/style/color_palette_controller.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/color_palette_controller.h), [`ash/style/color_palette_controller.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/color_palette_controller.cc)
  - [`ash/style/mojom/color_scheme.mojom`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/mojom/color_scheme.mojom)
  - [`ui/color/dynamic_color/palette_factory.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/color/dynamic_color/palette_factory.cc)
  - [`ash/wallpaper/wallpaper_utils/wallpaper_color_calculator.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/wallpaper/wallpaper_utils/wallpaper_color_calculator.cc)
  - [`ash/style/harmonized_colors.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/harmonized_colors.cc)
  - [`ash/style/sparkle_colors.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/sparkle_colors.cc)
  - [`ash/style/typography.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/typography.cc)
  - [`ash/style/style_util.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/style_util.h), [`ash/style/style_util.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/style_util.cc)
  - [`ash/style/blurred_background_shield.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/blurred_background_shield.cc)
  - [`ash/style/rounded_container.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/rounded_container.h), [`ash/style/rounded_container.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/rounded_container.cc)
  - [`ash/style/pill_button.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/pill_button.h), [`ash/style/pill_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/pill_button.cc)
  - [`ash/style/icon_button.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/icon_button.h), [`ash/style/icon_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/icon_button.cc)
  - [`ash/style/switch.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/switch.cc), [`ash/style/system_textfield.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/system_textfield.cc)
  - [`ash/style/system_decoration.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/style/system_decoration.cc)
  - [`ui/decoration/shadow.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/decoration/shadow.cc), [`ui/decoration/highlight_border.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/decoration/highlight_border.cc)
  - [`ui/gfx/shadow_value.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/gfx/shadow_value.cc)
  - [`ui/gfx/animation/tween.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/gfx/animation/tween.h), [`ui/gfx/animation/tween.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/gfx/animation/tween.cc)
  - [`chromeos/constants/chromeos_features.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/constants/chromeos_features.cc), [`ash/constants/ash_features.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/constants/ash_features.cc)
- Shell components (Shelf, Quick Settings, Notification Center, Launcher, Window Frame):
  - [`ash/bubble/bubble_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/bubble/bubble_constants.h)
  - [`ash/shelf/shelf_config.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_config.cc), [`ash/shelf/shelf_widget.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_widget.cc), [`ash/shelf/shelf_app_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_app_button.cc), [`ash/shelf/shelf_background_animator.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/shelf/shelf_background_animator.cc)
  - [`ash/system/tray/tray_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/tray/tray_constants.h), [`ash/system/tray/tray_background_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/tray/tray_background_view.cc), [`ash/system/tray/tray_bubble_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/tray/tray_bubble_view.cc)
  - [`ash/system/unified/unified_system_tray_bubble.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/unified_system_tray_bubble.cc), [`ash/system/unified/quick_settings_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/quick_settings_view.cc), [`ash/system/unified/feature_tile.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/feature_tile.cc), [`ash/system/unified/feature_tiles_container_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/feature_tiles_container_view.cc), [`ash/system/unified/quick_settings_slider.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/quick_settings_slider.cc), [`ash/system/unified/quick_settings_footer.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/quick_settings_footer.cc), [`ash/system/unified/date_tray.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/unified/date_tray.cc)
  - [`ash/system/time/calendar_utils.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/time/calendar_utils.h)
  - [`ash/system/notification_center/message_center_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/message_center_constants.h), [`ash/system/notification_center/notification_center_bubble.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/notification_center_bubble.cc), [`ash/system/notification_center/notification_style_utils.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/notification_style_utils.cc), [`ash/system/notification_center/views/notification_center_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/views/notification_center_view.cc), [`ash/system/notification_center/views/message_view_container.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/views/message_view_container.cc), [`ash/system/notification_center/views/ash_notification_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/system/notification_center/views/ash_notification_view.cc)
  - [`ash/app_list/app_list_bubble_presenter.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/app_list_bubble_presenter.cc), [`ash/app_list/views/app_list_bubble_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/views/app_list_bubble_view.cc), [`ash/app_list/views/search_box_view.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/app_list/views/search_box_view.cc), [`ash/public/cpp/app_list/app_list_config.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/public/cpp/app_list/app_list_config.cc)
  - [`chromeos/ui/base/chromeos_ui_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/base/chromeos_ui_constants.h), [`chromeos/ui/frame/frame_utils.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/frame/frame_utils.cc), [`chromeos/ui/frame/default_frame_header.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chromeos/ui/frame/default_frame_header.cc), [`ui/views/window/caption_button_layout_constants.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/views/window/caption_button_layout_constants.cc), [`ui/views/window/frame_caption_button.cc`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ui/views/window/frame_caption_button.cc), [`ash/wm/wm_constants.h`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/ash/wm/wm_constants.h)

### Official Google Documentation and Publications
- [Google Blog: Building a faster, smarter, Chromebook experience with the best of Google technologies (June 12, 2024)](https://blog.google/chromium/building-faster-smarter-chromebook/)
- [Material Design 3: Color System Overview](https://m3.material.io/styles/color/system/overview)
- [Material Design 3: Motion: Easing and Duration Tokens](https://m3.material.io/styles/motion/easing-and-duration/tokens-specs)
- [Material Design 3 Blog: Building with Material 3 Expressive](https://m3.material.io/blog/building-with-m3-expressive)
- [Google Blog: Material 3 Expressive launch for Android and Wear OS](https://blog.google/products-and-platforms/platforms/android/material-3-expressive-android-wearos-launch/)
- [ChromeOS.dev: Android Design for Large Screens / ChromeOS](https://chromeos.dev/en/android/design)
