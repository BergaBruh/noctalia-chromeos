# ChromeOS GM3 (Jelly) -> Noctalia Shell Design Tokens & Blueprint Specification

> **Source of truth:** Translated directly from verified Chromium `main` (Ash / `ui/chromeos/styles/` / `ash/style/`) findings in [`docs/research/chromeos-design-language.md`](../research/chromeos-design-language.md), exact Material Color Utilities (HCT / CAM16 + CIE `L*`) palette math, and the Noctalia v5.6.0 + Niri 26.04 target architecture in [`docs/research/noctalia-architecture.md`](../research/noctalia-architecture.md).
> **Target consumers:** Noctalia Shell v5.6.0 (native C++20/Cairo/Pango + Luau `plugin_api = 44` + Palette Format 2 JSON), Niri 26.04 compositor blur/window rules, and the two-tier ChromeOS Visual Editor (Web Visual Studio + In-Shell Luau Quick Customizer).
> **Unit convention:** `1 dp == 1 logical px` at `scale = 1.0`. Color notation uses CSS `#RRGGBB` (strict 6-digit hex for Noctalia Palette Format 2 JSON) and `rgba(r, g, b, a)` / `#RRGGBBAA` (for CSS Visual Studio and `cros.sys.*` resolved tokens; Noctalia Luau plugins apply opacity via `role/alpha` such as `"surface_container/0.90"` or hex alpha helpers).

---

## 1. Exact Color Token Model

### 1.1. Seed-to-Palette Pipeline (Monet / HCT)

ChromeOS generates all dynamic UI colors from a single tuple **`ColorPaletteSeed`** (`seedColor`, `scheme`, `colorMode`):

1. **Seed Acquisition**:
   - **Manual / Static / Default**: Defaults to Google Blue 400 **`#669df6`** (`HCT(263.17°, 53.28, 64.64)`, `HSV H = 217°`).
   - **Wallpaper Extraction** (`WallpaperColorCalculator`):
     1. Downscale wallpaper preserving aspect ratio so `max(w, h) <= 256 px`.
     2. Run Material Color Utilities **Celebi** quantizer + scorer to select the single dominant chromatic `seedColor`.
   - **Black Seed Edge Case** (`crbug.com/1457314`): If `seedColor == #000000`, substitute `#010101` before HCT conversion so libmonet resolves to neutral blue instead of pink.
2. **HCT Tonal Palette Construction** (`ui::GeneratePalette` in `ui/color/dynamic_color/palette_factory.cc`):
   - Convert `seedColor` from sRGB -> XYZ (D65) -> **CAM16** (`Hue H ∈ [0, 360)`, `Chroma C`) + **CIE L\*** (`Tone T ∈ [0, 100]`).
   - Map ChromeOS `ColorScheme` to `SchemeVariant`:
     - `tonal_spot` (`kTonalSpot`, default for standard wallpapers)
     - `vibrant` (`kVibrant`, maximum chroma)
     - `neutral` (`kNeutral`, default for Time-of-Day wallpapers)
     - `expressive` (`kExpressive`, `-90°` primary hue shift)
     - `static` (`kStatic`, user-chosen fixed color ignoring wallpaper — maps internally to `kNeutral` transforms)
   - Construct 6 core `TonalPalette(H', C')` generators using the exact lookup tables below (`lower_bound(H)` in `hues_to_*` tables; angles wrap modulo `360°`):

| Scheme | Primary `(H, C)` | Secondary `(H, C)` | Tertiary `(H, C)` | Neutral `C` | NeutralVariant `C` | Error `(H, C)` |
|---|---|---|---|---|---|---|
| `tonal_spot` (`kTonalSpot`) | `(H, 40)` | `(H, 16)` | `(H + 60°, 24)` | `(H, 6)` | `(H, 8)` | `(25°, 84)` |
| `vibrant` (`kVibrant`) | `(H, 200*)` | `(H + rot_v_s(H), 24)` | `(H + rot_v_t(H), 32)` | `(H, 8)` | `(H, 12)` | `(25°, 84)` |
| `neutral` / `static` (`kNeutral`) | `(H, adj_n(H))` | `(H, 8)` | `(H, 16)` | `(H, 2)` | `(H, 2)` | `(25°, 84)` |
| `expressive` (`kExpressive`) | `(H - 90°, 40)` | `(H + rot_e_s(H), 24)` | `(H + rot_e_t(H), 32)` | `(H, 8)` | `(H, 12)` | `(25°, 84)` |

*\*`C = 200` is clamped by the HCT solver to the maximum sRGB-reproducible chroma at each target tone `T`.*

#### Exact `palette_factory.cc` Lookup Tables (`lower_bound(H)`)

- **`kVibrant` Secondary Rotation `rot_v_s(H)`**:
  - `H <= 0`: `+18°`, `<= 41`: `+15°`, `<= 61`: `+10°`, `<= 101`: `+12°`, `<= 131`: `+15°`, `<= 181`: `+18°`, `<= 251`: `+15°`, `<= 301`: `+12°`, `<= 360`: `+12°`
- **`kVibrant` Tertiary Rotation `rot_v_t(H)`**:
  - `H <= 0`: `+35°`, `<= 41`: `+30°`, `<= 61`: `+20°`, `<= 101`: `+25°`, `<= 131`: `+30°`, `<= 181`: `+35°`, `<= 251`: `+30°`, `<= 301`: `+25°`, `<= 360`: `+25°`
- **`kNeutral` / `kStatic` Primary Chroma `adj_n(H)`**:
  - `H <= 260`: `C = 12`, `260 < H <= 315`: `C = 20`, `H > 315`: `C = 12`
- **`kExpressive` Secondary Rotation `rot_e_s(H)`**:
  - `H <= 0`: `+45°`, `<= 21`: `+95°`, `<= 51`: `+45°`, `<= 121`: `+20°`, `<= 151`: `+45°`, `<= 191`: `+90°`, `<= 271`: `+45°`, `<= 321`: `+45°`, `<= 360`: `+45°`
- **`kExpressive` Tertiary Rotation `rot_e_t(H)`**:
  - `H <= 0`: `+120°`, `<= 21`: `+120°`, `<= 51`: `+20°`, `<= 121`: `+45°`, `<= 151`: `+20°`, `<= 191`: `+15°`, `<= 271`: `+20°`, `<= 321`: `+120°`, `<= 360`: `+120°`

3. **Reference Tones (`cros.ref.*`)**:
   - Standard tones for all groups: `0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95, 99, 100`.
   - **ChromeOS-specific intermediate tones** (required for accurate dark window headers & surfaces):
     - `secondary`: **`12`**, **`15`**
     - `neutral`: **`8`**, **`15`**, **`25`**

4. **Harmonized Status Palettes (`ash/style/harmonized_colors.cc`)**:
   - Selected by **HSV hue angle** of `seedColor` (not HCT hue) across 4 sectors, then expanded via `TonalPalette(hct(base))` across standard tones `0..100`:

| Sector (`HSV H`) | `red` Base | `green` Base | `yellow` Base | `blue` Base |
|---|---|---|---|---|
| `0° .. 49°` | `#f95c45` | `#5ba22f` | `#ef9800` | `#3f5aa9` |
| `50° .. 159°` | `#ea7135` | `#4fa834` | `#fbbc04` | `#00829d` |
| `160° .. 219°` *(default `#669df6` = 217°)* | `#ea6235` | `#34a866` | `#fbc104` | `#00829d` |
| `220° .. 360°` | `#ea3553` | `#34a87a` | `#fba904` | `#3f5aa9` |

   - **Non-harmonized exception:** `cros.sys.privacy-indicator` is NEVER tinted: Light `#146c2e`, Dark `#37be5f`.

5. **Sparkle Accent Palettes (`ash/style/sparkle_colors.cc`, optional AI/gradient accents)**:
   - Selected by **HCT hue** of `seedColor`:
     - If `49° < H_hct < 121°`: `analog = (283°, 60)`, `muted = (273°, 35)`, `complement = (170°, 30)`.
     - Otherwise (including default `#669df6` at `263.2°`): `analog = (303°, 60)`, `muted = (293°, 35)`, `complement = (150°, 30)`.

6. **Compositing Rule (`blend(fg @ alpha, bg)`)**:
   - Uses standard sRGB Porter-Duff source-over (`round(fg * a + bg * (1 - a))`, matching Chromium `color_utils::AlphaBlend`).

#### Color Spec Versions (`color.specVersion`: `"2021"` | `"2025"` | `"2026"`)

In addition to the baseline ChromeOS GM3/Jelly specification (`"2021"`), the HCT compiler (TypeScript `engine/`, Rust `studio/`, and Luau `chromeos-shell/`) supports Material 3 Expressive (`"2025"`) and Material Color Utilities 2026 CMF (`"2026"`, modeled on upstream `color_spec_2026.ts` and `scheme_cmf.ts`):

| Spec Version | Label | Core Palette Generation | Surface Base & Elevation (`surface` → `surface5`) | Containers & Content Contrast |
|---|---|---|---|---|
| **`2021`** *(default)* | `2021 (Jelly)` | Exact Chromium `palette_factory.cc` chroma constants (`tonal_spot`: P40 / S16 / T24 / N6 / NV8; `error`: `(25°, 84)`). | Light `N99`, Dark `N10`; `surface1..5` blended with `primary` (`40`/`80`) at `5 / 8 / 11 / 12 / 14%`. | `primaryContainer`: Light `P90`, Dark `blend(P30 @ 8%, S30)`; `systemPrimaryContainer`: `P80`; `onSurface`: `N10`/`N90`; `appBase`: `N99`/`N8`. |
| **`2025`** | `2025 (Expressive)` | Boosted Expressive chroma (`tonal_spot`: P48 / S20 / T30 / N8 / NV12; `vibrant`/`expressive`: S32 / T40 / N12 / NV16; `neutral`/`static`: P`+4` / S10 / T20 / N4 / NV4). | Light `N96`, Dark `N6`; stronger `primary` surface tint (`9/14/20/23/26%` Light, `7/11/16/19/22%` Dark). | `primaryContainer`: Light `P80`, Dark `P30`; `systemPrimaryContainer`: Light `P70`, Dark `P80`; `systemOnBase`: `NV92 @ 65%` / `NV24 @ 60%` (opaque `NV88`/`NV22`). |
| **`2026`** | `2026 (CMF)` | Seed-chroma-preserving CMF palettes (`tonal_spot`: P=`C_seed`, S=`0.5×`, T=`0.75×`, N=`0.2×`, NV=`0.34×` [= `0.2 × 1.7×`]; other schemes scale from `C_seed` with floor/ceiling bounds) + `SchemeCmf.getErrorHue(H_p, H_t)` with `C_err = max(C_seed, 50)`. | Exact `ColorSpecDelegateImpl2026` ramp: `surface` Light `N98` / Dark `N4`; `surface1..5` at tones `96/94/92/90/87` (Light) and `6/9/12/15/18` (Dark) with progressive neutral chroma scaling `1.25× → 1.40× → 1.50× → 1.70× → 1.70×`. | `primaryContainer`: Light `P82`, Dark `P35`; `systemPrimaryContainer`: Light `P72`, Dark `P82`; higher-contrast `onPrimary` (`P100`/`P15`), `onPrimaryContainer` (`P10`/`P95`), `onSurface` (`NV12`/`NV95`), `systemOnBase` (`NV94 @ 70%`/`NV20 @ 65%`, opaque `NV90`/`NV18`), `appBase` (`N98`/`N4`). |

---

### 1.2. Complete `cros.ref.*` -> `cros.sys.*` Mapping Table

This is the full semantic token surface required by the desktop shell (Shelf, Quick Settings, Notification Center, Launcher, Toasts, Window Chrome, Visual Editor).

| `cros.sys.*` Token | Light Formula | Dark Formula | Desktop Shell Role |
|---|---|---|---|
| **Accents & Containers** | | | |
| `primary` | `ref.primary40` | `ref.primary80` | Primary accents, active switches, links, `PillButton::kPrimary` |
| `on-primary` | `ref.primary100` | `ref.primary20` | Text/icons on `primary` |
| `primary-container` | `ref.primary90` | `blend(ref.primary30 @ 8%, ref.secondary30)` | App-level primary containers |
| `on-primary-container` | `ref.primary10` | `ref.primary90` | Text/icons on `primary-container` |
| `system-primary-container` | **`ref.primary80`** | **`ref.primary80`** | **Active Quick Settings `FeatureTile`, active Status Area pill, filled slider bar, active `IconButton` (identical in Light & Dark for shell legibility)** |
| `system-on-primary-container` | **`ref.primary10`** | **`ref.primary10`** | Text/icons on `system-primary-container` (identical in Light & Dark) |
| `secondary` | `ref.secondary40` | `ref.secondary80` | Secondary accents, running-app indicator (`@ 50%`) |
| `on-secondary` | `ref.secondary100` | `ref.secondary20` | Text/icons on `secondary` |
| `secondary-container` | `ref.secondary90` | `ref.secondary30` | Secondary pills & tags |
| `on-secondary-container` | `ref.secondary10` | `ref.secondary90` | Text/icons on `secondary-container` |
| `tertiary` | `ref.tertiary40` | `ref.tertiary80` | Tertiary highlight accents |
| `on-tertiary` | `ref.tertiary100` | `ref.tertiary20` | Text/icons on `tertiary` |
| `tertiary-container` | `ref.tertiary90` | `ref.tertiary30` | Tertiary containers |
| `on-tertiary-container` | `ref.tertiary10` | `ref.tertiary90` | Text/icons on `tertiary-container` |
| **Tonal Elevation Surfaces** | | | |
| `surface` | `ref.neutral99` | `ref.neutral10` | Base M3 surface |
| `surface1` | `blend(primary40 @ 5%, neutral99)` | `blend(primary80 @ 5%, neutral10)` | Elevation tone +1 |
| `surface2` | `blend(primary40 @ 8%, neutral99)` | `blend(primary80 @ 8%, neutral10)` | Elevation tone +2 |
| `surface3` | `blend(primary40 @ 11%, neutral99)` | `blend(primary80 @ 11%, neutral10)` | Elevation tone +3 (**base for all system bubbles**) |
| `surface4` | `blend(primary40 @ 12%, neutral99)` | `blend(primary80 @ 12%, neutral10)` | Elevation tone +4 |
| `surface5` | `blend(primary40 @ 14%, neutral99)` | `blend(primary80 @ 14%, neutral10)` | Elevation tone +5 |
| **Shell Surfaces (Blur vs Opaque)** | | | |
| `system-base` | `ref.neutralvariant90` | `ref.neutralvariant0` | Opaque Shelf background (maximized window / in-app) |
| `system-base-elevated` | `rgba(sys.surface3, 0.90)` | `rgba(sys.surface3, 0.90)` | Translucent Shelf (desktop), Quick Settings, Notification Center, Launcher, menus (**with blur sigma 30**) |
| `system-base-elevated-opaque` | `sys.surface3` (`100%`) | `sys.surface3` (`100%`) | Fallback when blur is disabled |
| `toast-shield-80` *(Ash `kColorAshShieldAndBase80`)* | `rgba(sys.surface3, 0.80)` | `rgba(sys.surface3, 0.80)` | Floating notification toasts & lock-screen shelf (with blur sigma 30) |
| `system-on-base` | `rgba(ref.neutralvariant99, 0.60)` | `rgba(ref.neutralvariant40, 0.50)` | Inactive `FeatureTile`, inactive Status Area pills, Notification Center cards, `RoundedContainer`, empty slider track (when blur enabled) |
| `system-on-base-opaque` | `ref.neutralvariant95` | `ref.neutralvariant30` | Opaque fallback for `system-on-base` when blur disabled |
| `system-on-base1` | `rgba(ref.neutral10, 0.06)` | `rgba(ref.neutral99, 0.10)` | Second-level subtle container on top of system surfaces |
| **App & Window Surfaces** | | | |
| `app-base` | `ref.neutral99` | `ref.neutral8` | Visual Editor / SWA main window background |
| `app-base-shaded` | `ref.neutralvariant95` | `ref.neutral0` | Sidebar / recessed pane background |
| `base-elevated` | `ref.neutralvariant100` | `blend(primary80 @ 11%, blend(neutral80 @ 2%, neutral10))` | Dialogs & elevated app cards |
| `header` | `ref.secondary90` | `ref.secondary12` | Active window titlebar |
| `header-unfocused` | `blend(secondary90 @ 28%, neutralvariant90)` | `blend(secondary12 @ 60%, neutral25)` | Inactive window titlebar |
| **Content, Strokes & Overlays** | | | |
| `on-surface` | `ref.neutral10` | `ref.neutral90` | Primary text, system icons, active app Shelf indicator |
| `on-surface-variant` | `ref.neutralvariant30` | `ref.neutralvariant80` | Secondary text, subtitles, muted icons |
| `outline` | `ref.neutralvariant50` | `ref.neutralvariant60` | Outlined controls, input borders |
| `separator` | `rgba(ref.neutral10, 0.14)` | `rgba(ref.neutral90, 0.14)` | 1 px dividers (Launcher search divider, menus) |
| `disabled` | `rgba(sys.on-surface, 0.38)` | `rgba(sys.on-surface, 0.38)` | Disabled text & icons |
| `disabled-opaque` | `ref.neutralvariant80` | `ref.neutralvariant30` | Muted slider filled bar |
| `disabled-container` | `rgba(sys.on-surface, 0.12)` | `rgba(sys.on-surface, 0.12)` | Disabled `FeatureTile`, muted slider track |
| `scrim` | `rgba(ref.neutralvariant60, 0.60)` | `rgba(ref.neutralvariant0, 0.60)` | Modal backdrop dimming |
| `scrim2` | `rgba(ref.secondary90, 0.60)` | `rgba(ref.secondary30, 0.48)` | Secondary tinted scrim |
| **HighlightBorder & Shadows** | | | |
| `system-highlight` | `rgba(ref.neutral100, 0.16)` | `rgba(ref.neutral100, 0.06)` | `HighlightBorder` inner 1 px specular stroke |
| `system-border` | `rgba(ref.neutral0, 0.08)` | `rgba(ref.neutral0, 0.08)` | `HighlightBorder` outer 1 px contrast stroke |
| `system-border1` | `rgba(ref.neutral0, 0.06)` | `rgba(ref.neutral0, 0.08)` | `HighlightBorderOnShadow` outer stroke |
| `shadow` | `ref.neutral30` | `ref.neutral0` | Shadow base (`@ 20%` key, `@ 10%` ambient) |
| **State Layers & Focus** | | | |
| `hover-on-prominent` | `rgba(ref.neutral99, 0.10)` | `rgba(ref.neutral10, 0.06)` | Hover overlay on active/accent pills |
| `hover-on-subtle` | `rgba(ref.neutral10, 0.06)` | `rgba(ref.neutral99, 0.10)` | Hover overlay on neutral tiles/buttons |
| `ripple-primary` | `rgba(ref.primary70, 0.32)` | `rgba(ref.primary60, 0.32)` | Press ripple on active `FeatureTile` |
| `ripple-neutral-on-prominent` | `rgba(ref.neutral99, 0.16)` | `rgba(ref.neutral10, 0.08)` | Press ripple on prominent controls |
| `ripple-neutral-on-subtle` | `rgba(ref.neutral10, 0.12)` | `rgba(ref.neutral90, 0.16)` | Press ripple on inactive `FeatureTile` |
| `focus-ring` | `ref.primary40` | `ref.primary80` | 2 px keyboard focus ring |
| `focus-ring-on-primary-container` | `ref.primary40` | `ref.primary40` | 2 px focus ring on `system-primary-container` |
| `highlight-shape` | `rgba(ref.primary70, 0.30)` | `rgba(ref.primary70, 0.30)` | Active audio radio slider track, selection shapes |
| `highlight-text` | `rgba(ref.primary70, 0.60)` | `rgba(ref.primary70, 0.60)` | Text selection background |
| **Harmonized Status & Privacy** | | | |
| `success` *(legacy `positive`)* | `ref.green50` | `ref.green80` | Connected / healthy status icon & label |
| `success-container` | `ref.green95` | `blend(ref.green95 @ 20%, #000000)` | Normal battery pill in Quick Settings footer |
| `on-success-container` | `ref.green30` | `ref.green90` | Content on `success-container` |
| `warning` | `ref.yellow50` | `ref.yellow80` | Warning status |
| `warning-container` | `ref.yellow90` | `blend(ref.yellow90 @ 20%, #000000)` | App warning container |
| `on-warning-container` | `ref.yellow30` | `ref.yellow80` | Content on `warning-container` |
| `system-warning-container` | `ref.yellow80` | `ref.yellow80` | Battery Saver pill in Quick Settings footer |
| `system-on-warning-container` | `ref.yellow10` | `ref.yellow10` | Content on `system-warning-container` |
| `error` *(harmonized override)* | `ref.red50` | `ref.red80` | Destructive / error icon & text *(note: M3 `on-error` uses `ref.error100/20`)* |
| `error-container` | `ref.red90` | `blend(ref.red80 @ 20%, #000000)` | Error container |
| `on-error-container` | `ref.red30` | `ref.red80` | Content on `error-container` |
| `system-error-container` | `ref.red80` | `ref.red80` | Critical shell alert pill (low battery, disconnect) |
| `system-on-error-container` | `ref.red10` | `ref.red10` | Content on `system-error-container` |
| `progress` | `ref.blue50` | `ref.blue80` | Active download / sync indicator |
| `progress-container` | `ref.blue90` | `blend(ref.blue80 @ 20%, #000000)` | Progress pill background |
| `on-progress-container` | `ref.blue30` | `ref.blue80` | Content on `progress-container` |
| `privacy-indicator` | `#146c2e` | `#37be5f` | Camera/mic privacy dot (never tinted) |

---

### 1.3. Ready-to-Use Static Default Palette (Seed `#669df6`, `kTonalSpot`)

Pre-computed with exact CAM16 + CIE `L*` HCT math (max tone error `<= 0.17 L*` across all 174 reference tones) so implementation and tests can run immediately without wallpaper extraction.

#### A. Reference Tonal Scales (`cros.ref.*`, Seed `#669df6`, `H_hct = 263.17°`, `H_hsv = 217°`)

| Group | `0` | `8` | `10` | `12` | `15` | `20` | `25` | `30` | `40` | `50` | `60` | `70` | `80` | `90` | `95` | `99` | `100` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `primary` | `#000000` | — | `#001b3e` | — | — | `#002f64` | — | `#1f467e` | `#3b5e98` | `#5577b2` | `#6f91ce` | `#89acea` | `#aac7ff` | `#d6e3ff` | `#ecf0ff` | `#fdfbff` | `#ffffff` |
| `secondary` | `#000000` | — | `#131c2b` | `#172030` | `#1d2636` | `#283141` | — | `#3e4759` | `#565f71` | `#6e778b` | `#8891a5` | `#a2abc0` | `#bec6dc` | `#dae2f9` | `#ecf0ff` | `#fdfbff` | `#ffffff` |
| `tertiary` | `#000000` | — | `#28132e` | — | — | `#3f2844` | — | `#573e5c` | `#705575` | `#896e8e` | `#a487a9` | `#c0a1c4` | `#dcbce0` | `#fad8fd` | `#ffebfe` | `#fffbfa` | `#ffffff` |
| `neutral` | `#000000` | `#15181c` | `#191c20` | — | `#24262b` | `#2e3036` | `#393b41` | `#45474c` | `#5d5e64` | `#75777d` | `#8f9097` | `#aaabb1` | `#c5c6cd` | `#e2e2e9` | `#f0f0f7` | `#fdfbff` | `#ffffff` |
| `neutralvariant` | `#000000` | — | `#181c22` | — | — | `#2d3038` | — | `#44474e` | `#5b5e66` | `#74777f` | `#8e9099` | `#a9abb4` | `#c4c6d0` | `#e0e2ec` | `#eff0fa` | `#fdfbff` | `#ffffff` |
| `error` *(M3)* | `#000000` | — | `#410002` | — | — | `#690005` | — | `#93000a` | `#ba1a1a` | `#de3730` | `#ff5449` | `#ff897d` | `#ffb4ab` | `#ffdad6` | `#ffedea` | `#fffbfa` | `#ffffff` |
| `green` *(harm.)* | `#000000` | — | `#00210e` | — | — | `#00391c` | — | `#00522b` | `#006d3b` | `#00894c` | `#2fa463` | `#4fc07b` | `#6ddc94` | `#89f9af` | `#c2ffd0` | `#f5fff3` | `#ffffff` |
| `yellow` *(harm.)* | `#000000` | — | `#251a00` | — | — | `#3f2e00` | — | `#5a4300` | `#775a00` | `#967200` | `#b58a00` | `#d6a400` | `#f7be00` | `#ffdf99` | `#ffefd2` | `#fffbfa` | `#ffffff` |
| `red` *(harm.)* | `#000000` | — | `#3a0b00` | — | — | `#5e1700` | — | `#852400` | `#ab3508` | `#cd4d22` | `#ef6638` | `#ff8b66` | `#ffb59e` | `#ffdbd0` | `#ffede8` | `#fffbfa` | `#ffffff` |
| `blue` *(harm.)* | `#000000` | — | `#001f27` | — | — | `#003642` | — | `#004e5f` | `#00677d` | `#00829d` | `#379cb8` | `#57b7d4` | `#75d3f0` | `#b3ebff` | `#dbf5ff` | `#f9fdff` | `#ffffff` |

*Sparkle accents for `#669df6` (`40 / 50 / 80 / 90`): `analog` `#6f46b9 / #8960d4 / #d4bbff / #ebdcff`, `muted` `#5f578f / #7870a9 / #c9bffe / #e5deff`, `complement` `#406743 / #58815b / #a5d2a6 / #c1eec0`.*

#### B. Resolved `cros.sys.*` Opaque Tokens (Light & Dark, Seed `#669df6`, `kTonalSpot`)

| Token | Light (`#RRGGBB`) | Dark (`#RRGGBB`) |
|---|---|---|
| `primary` / `on-primary` | `#3b5e98` / `#ffffff` | `#aac7ff` / `#002f64` |
| `primary-container` / `on-primary-container` | `#d6e3ff` / `#001b3e` | `#3c475c` / `#d6e3ff` |
| `system-primary-container` / `system-on-primary-container` | `#aac7ff` / `#001b3e` | `#aac7ff` / `#001b3e` |
| `secondary` / `on-secondary` | `#565f71` / `#ffffff` | `#bec6dc` / `#283141` |
| `secondary-container` / `on-secondary-container` | `#dae2f9` / `#131c2b` | `#3e4759` / `#dae2f9` |
| `tertiary` / `on-tertiary` | `#705575` / `#ffffff` | `#dcbce0` / `#3f2844` |
| `tertiary-container` / `on-tertiary-container` | `#fad8fd` / `#28132e` | `#573e5c` / `#fad8fd` |
| `surface` | `#fdfbff` | `#191c20` |
| `surface1` / `surface2` / `surface3` | `#f3f3fa` / `#edeef7` / `#e8eaf4` | `#20252b` / `#252a32` / `#292f39` |
| `surface4` / `surface5` | `#e6e8f3` / `#e2e5f1` | `#2a313b` / `#2d343f` |
| `app-base` / `app-base-shaded` / `base-elevated` | `#fdfbff` / `#eff0fa` / `#ffffff` | `#15181c` / `#000000` / `#2c313b` |
| `header` / `header-unfocused` | `#dae2f9` / `#dee2f0` | `#172030` / `#252b37` |
| `system-base` | `#e0e2ec` | `#000000` |
| `system-base-elevated-opaque` | `#e8eaf4` | `#292f39` |
| `system-on-base-opaque` | `#eff0fa` | `#44474e` |
| `on-surface` / `on-surface-variant` | `#191c20` / `#44474e` | `#e2e2e9` / `#c4c6d0` |
| `outline` / `disabled-opaque` | `#74777f` / `#c4c6d0` | `#8e9099` / `#44474e` |
| `focus-ring` / `focus-ring-on-primary-container` | `#3b5e98` / `#3b5e98` | `#aac7ff` / `#3b5e98` |
| `success` / `success-container` / `on-success-container` | `#00894c` / `#c2ffd0` / `#00522b` | `#6ddc94` / `#27332a` / `#89f9af` |
| `warning` / `warning-container` / `on-warning-container` | `#967200` / `#ffdf99` / `#5a4300` | `#f7be00` / `#332d1f` / `#f7be00` |
| `system-warning-container` / `system-on-warning-container` | `#f7be00` / `#251a00` | `#f7be00` / `#251a00` |
| `error` / `error-container` / `on-error-container` | `#cd4d22` / `#ffdbd0` / `#852400` | `#ffb59e` / `#332420` / `#ffb59e` |
| `system-error-container` / `system-on-error-container` | `#ffb59e` / `#3a0b00` | `#ffb59e` / `#3a0b00` |
| `progress` / `progress-container` / `on-progress-container` | `#00829d` / `#b3ebff` / `#004e5f` | `#75d3f0` / `#172a30` / `#75d3f0` |
| `privacy-indicator` | `#146c2e` | `#37be5f` |
| `shadow` | `#45474c` | `#000000` |

#### C. Resolved `cros.sys.*` Translucent Tokens (Light & Dark, Seed `#669df6`)

| Token | Light (`rgba` / `#RRGGBBAA`) | Dark (`rgba` / `#RRGGBBAA`) | Alpha |
|---|---|---|---|
| `system-base-elevated` | `rgba(232,234,244,0.90)` / `#e8eaf4e6` | `rgba(41,47,57,0.90)` / `#292f39e6` | `0.90` |
| `toast-shield-80` | `rgba(232,234,244,0.80)` / `#e8eaf4cc` | `rgba(41,47,57,0.80)` / `#292f39cc` | `0.80` |
| `system-on-base` | `rgba(253,251,255,0.60)` / `#fdfbff99` | `rgba(91,94,102,0.50)` / `#5b5e6680` | `0.60` / `0.50` |
| `system-on-base1` | `rgba(25,28,32,0.06)` / `#191c200f` | `rgba(253,251,255,0.10)` / `#fdfbff1a` | `0.06` / `0.10` |
| `disabled` | `rgba(25,28,32,0.38)` / `#191c2061` | `rgba(226,226,233,0.38)` / `#e2e2e961` | `0.38` |
| `disabled-container` | `rgba(25,28,32,0.12)` / `#191c201f` | `rgba(226,226,233,0.12)` / `#e2e2e91f` | `0.12` |
| `separator` | `rgba(25,28,32,0.14)` / `#191c2024` | `rgba(226,226,233,0.14)` / `#e2e2e924` | `0.14` |
| `scrim` | `rgba(142,144,153,0.60)` / `#8e909999` | `rgba(0,0,0,0.60)` / `#00000099` | `0.60` |
| `scrim2` | `rgba(218,226,249,0.60)` / `#dae2f999` | `rgba(62,71,89,0.48)` / `#3e47597a` | `0.60` / `0.48` |
| `system-highlight` | `rgba(255,255,255,0.16)` / `#ffffff29` | `rgba(255,255,255,0.06)` / `#ffffff0f` | `0.16` / `0.06` |
| `system-border` | `rgba(0,0,0,0.08)` / `#00000014` | `rgba(0,0,0,0.08)` / `#00000014` | `0.08` |
| `system-border1` | `rgba(0,0,0,0.06)` / `#0000000f` | `rgba(0,0,0,0.08)` / `#00000014` | `0.06` / `0.08` |
| `highlight-shape` | `rgba(137,172,234,0.30)` / `#89acea4c` | `rgba(137,172,234,0.30)` / `#89acea4c` | `0.30` |
| `highlight-text` | `rgba(137,172,234,0.60)` / `#89acea99` | `rgba(137,172,234,0.60)` / `#89acea99` | `0.60` |
| `hover-on-prominent` | `rgba(253,251,255,0.10)` / `#fdfbff1a` | `rgba(25,28,32,0.06)` / `#191c200f` | `0.10` / `0.06` |
| `hover-on-subtle` | `rgba(25,28,32,0.06)` / `#191c200f` | `rgba(253,251,255,0.10)` / `#fdfbff1a` | `0.06` / `0.10` |
| `ripple-primary` | `rgba(137,172,234,0.32)` / `#89acea52` | `rgba(111,145,206,0.32)` / `#6f91ce52` | `0.32` |
| `ripple-neutral-on-prominent` | `rgba(253,251,255,0.16)` / `#fdfbff29` | `rgba(25,28,32,0.08)` / `#191c2014` | `0.16` / `0.08` |
| `ripple-neutral-on-subtle` | `rgba(25,28,32,0.12)` / `#191c201f` | `rgba(226,226,233,0.16)` / `#e2e2e929` | `0.12` / `0.16` |
| `shadow-key` (`20%`) | `rgba(69,71,76,0.20)` / `#45474c33` | `rgba(0,0,0,0.20)` / `#00000033` | `0.20` |
| `shadow-ambient` (`10%`) | `rgba(69,71,76,0.10)` / `#45474c1a` | `rgba(0,0,0,0.10)` / `#0000001a` | `0.10` |

#### D. Reference Swatches Across Schemes (Seed `#669df6`)

| Scheme | `primary40` (Light) | `primary80` (`sys-primary-container`) | `tertiary40` | `surface3` Light | `surface3` Dark |
|---|---|---|---|---|---|
| `tonal_spot` | `#3b5e98` | `#aac7ff` | `#705575` | `#e8eaf4` | `#292f39` |
| `vibrant` | `#005db9` | `#aac7ff` | `#5b598a` | `#e1eaf7` | `#282f3a` |
| `neutral` / `static` | `#525f77` | `#bac7e3` | `#565f71` | `#ebeaee` | `#2c2e33` |
| `expressive` | `#006b54` | `#7dd7b9` | `#575a8b` | `#e1ebec` | `#233133` |

---

## 2. Visual Measurements & Component Blueprints

### 2.1. Shelf & Status Area

```text
+--------------------------------------------------------------------------------------------+
| (O)  |          [App1]  [App2]  [App3]  [App4]          |  [3]  ( Tue, Dec 12 ][ 13:29 Wi B ) |  48 px
+------+--------------------------------------------------+----------------------------------+
  6px                 _  (6x2)   ==== (12x2)                  r:16  r:16..4        r:4..16  6px
```

- **Bar Geometry & Positioning**:
  - **Clamshell height (default):** `48 px` (`dense: 44 px`, `comfortable / tablet: 56 px`, `in-app: 40 px`).
  - **Position:** Edge-docked bottom (default), left, or right; `0 px` outer margin in docked mode (optional floating pill mode exposed in Visual Editor with `8 px` margin and `24 px` corner radius).
  - **Surface & Blur**:
    - Desktop / non-maximized workspace: `cros.sys.system-base-elevated` (`surface3 @ 90%`) + backdrop blur **sigma `30 px`** (downscale quality `0.33`) + top 1 px `HighlightBorder` (`system-highlight` inner / `system-border` outer).
    - Maximized window present: opaque `cros.sys.system-base` (`blur = 0`).
    - Background transition duration: **`300 ms`**.
- **Left Control Zone (`HomeButton` / Launcher trigger)**:
  - Diameter: `36 px` (clamshell) / `40 px` (comfortable), corner radius `18 px` (`20 px`), inset from screen edge `6 px` (`8 px`).
  - Background: `cros.sys.system-on-base` (inactive) -> `cros.sys.system-primary-container` (Launcher open).
  - Icon: `20 px` concentric circle/launcher glyph in `cros.sys.on-surface` (inactive) / `cros.sys.system-on-primary-container` (active).
- **Center App Dock (`ShelfAppButton`)**:
  - Density presets (`HotseatDensity`):
    - `normal`: cell `56 px`, icon `44 px` (for `56 px` shelf)
    - `semi_dense`: cell `52 px`, icon `40 px`
    - `dense` *(standard 48 px clamshell)*: cell `48 px`, icon `36 px`
  - Inter-button spacing: `8 px`; group outer margin: `12 px` (clamshell) / `16 px` (comfortable).
  - **Running / Active Indicators** (`1 px` from bottom edge of Shelf, centered under icon, radius `1 px`):
    - Running (unfocused): **`6 × 2 px`**, `cros.sys.secondary @ 50%`.
    - Active (focused): **`12 × 2 px`**, `cros.sys.on-surface @ 100%`.
  - **Notification dot badge**: circle diameter `round(iconSize * 14 / 64)` (`8 px` on `36 px` icon), top-right of icon, `cros.sys.primary` with `1 px` surface cutout.
- **Right Status Area (`DateTray` + `UnifiedSystemTray` + `NotificationCenterTray`)**:
  - Pill height: **`32 px`** (vertically centered in `48 px` shelf -> `8 px` top/bottom margin), right edge margin `8 px`, gap between separated pills `4 px` (or `2 px` between paired pills).
  - **Signature Asymmetric Pill Radii** (`16 px` outer / `4 px` adjacent):
    - `DateTray` (date pill, opens Calendar): **`(TL=16, TR=4, BR=4, BL=16)`** (`kStartRounded`).
    - `UnifiedSystemTray` (time + Wi-Fi + Bluetooth/Volume + Battery, opens Quick Settings): **`(TL=4, TR=16, BR=16, BL=4)`** (`kEndRounded`) when paired with `DateTray`; full `16 px` if standalone.
    - `NotificationCenterTray` (shown to the left of `DateTray` when unread notifications > 0 or DND active): height `32 px`, radius `16 px` standalone or `kStartRounded` when grouped; shows unread count badge or DND icon.
  - **Status Area Colors & Icons**:
    - Inactive pill: `cros.sys.system-on-base` (opaque fallback: `system-on-base-opaque`), text/icons `cros.sys.on-surface`.
    - Active pill (its bubble is open): **`cros.sys.system-primary-container`**, text/icons **`cros.sys.system-on-primary-container`**.
    - System icons: **`18 px`**, Battery icon: **`20 px`**, gap between icons: **`6 px`**, horizontal pill padding: **`12 px`**.
    - Clock & date typography: `button_2` (`13 px`, weight `500`, line-height `20 px`).

---

### 2.2. Quick Settings Bubble (`UnifiedSystemTrayBubble`)

```text
+--------------------------------------------------+  width: 400 px, radius: 24 px
|  [       Primary Tile (180x64)      ] [ Primary ] |  pad: 16 px, gap: 8 px
|  [  Icon  Title / Subtitle        > ] [  Tile   ] |
|  [       Primary Tile (180x64)      ] [Cmp] [Cmp] |  Compact: 86x64 px (weight 1)
|  [              Media Player Card               ] |  optional, reduces grid 4 -> 3 rows
|  (  (((o  ======================-----  )  [ > ]  |  Volume pill slider: 32 px filled / 4 px track
|  (  (*)   ================-----------  )         |  Brightness pill slider
|  [Power] [ 84% · 6h 12m ]           [Lock] [Cfg] |  Footer: pad 16 px, gap 8 px
+--------------------------------------------------+
```

- **Outer Bubble Container**:
  - Width: **`400 px`** (`kWideTrayMenuWidth`).
  - Corner radius: **`24 px`** (`kSystemTrayBubbleCornerRadius`).
  - Margin from Shelf and screen edge: **`8 px`**.
  - Detailed subpage height (Wi-Fi, Bluetooth, Audio, Calendar): **`464 px`** (`kDetailedViewHeight`), inner list sections wrapped in `RoundedContainer` (`16 px` outer / `4 px` adjacent corners, fill `cros.sys.system-on-base`).
  - Surface: `cros.sys.system-base-elevated` + blur sigma `30 px` + dual-stroke `HighlightBorder` (shadow disabled by default per `kSystemTrayShadow`, toggleable in Visual Editor).
- **Feature Tile Grid (`FeatureTilesContainerView`)**:
  - Outer horizontal padding: **`16 px`** (`400 - 32 = 368 px` inner width -> `180 + 8 + 180 = 368 px`, or `86 + 8 + 86 = 180 px`).
  - Top/bottom padding: **`16 px`**; row gap **`8 px`**; tile gap **`8 px`**.
  - Row weight budget = **`4`** (max 4 rows per page, or 3 rows when Media widget is visible; pagination dots below if > 1 page with `8 px` bottom margin).
  - **Primary Tile (weight `2`)**:
    - Size: **`180 × 64 px`**, corner radius **`16 px`**.
    - Layout: horizontal. Left toggle button zone **`36 × 52 px`** (radius **`12 px`**, `6 px` inset from tile left/top/bottom, centered **`20 px`** icon); middle stack with `label` (`button_2`: `13 px / 20 px`, Medium) and `sub_label` (`annotation_1`: `12 px / 18 px`, Regular); optional right drill-in chevron (`20 px`, `12 px` right inset).
    - **Split-click behavior**: clicking icon zone toggles state immediately; clicking body/chevron opens detailed subpage.
  - **Compact Tile (weight `1`)**:
    - Size: **`86 × 64 px`**, corner radius **`16 px`**.
    - Layout: vertical centered stack — **`20 × 20 px`** icon above 1–2 line label (`annotation_2`: `11 px`, Regular, tight **`line-height = 14 px`**).
  - **State Morphing Colors**:
    - **Inactive**: fill `cros.sys.system-on-base`, icon & title `cros.sys.on-surface`, subtitle `cros.sys.on-surface-variant`, hover `hover-on-subtle`, ripple `ripple-neutral-on-subtle`.
    - **Active (Toggled ON)**: fill **`cros.sys.system-primary-container`**, icon & title & subtitle **`cros.sys.system-on-primary-container`**, hover `hover-on-prominent`, ripple `ripple-primary`.
    - **Disabled**: fill `cros.sys.disabled-container`, text & icon `cros.sys.disabled`.
- **Volume & Brightness Pill Sliders (`QuickSettingsSlider`)**:
  - Container top margin: `4 px`, horizontal padding `16 px`, vertical spacing `8 px` between sliders.
  - **Active filled bar**: thick pill, height **`32 px`**, corner radius **`16 px`**, fill `cros.sys.system-primary-container` (muted: `cros.sys.disabled-opaque`). Leading `20 px` icon sits **inside** the left end of the filled pill (`cros.sys.system-on-primary-container`, or `cros.sys.on-surface` when muted) and acts as mute/toggle button.
  - **Empty track**: thin centered bar, height **`4 px`**, corner radius **`2 px`**, fill `cros.sys.system-on-base` (muted: `cros.sys.disabled-container`).
  - **Audio device radio slider (in Audio subpage)**: height **`36 px`**, radius **`18 px`** (active output) / **`8 px`** (inactive output), active track fill `cros.sys.highlight-shape`.
- **Footer (`QuickSettingsFooter`)**:
  - Padding: **`16 px`**, element gap: **`8 px`**.
  - Left: circular `IconButton` (`32 × 32 px`, radius `16 px`, `system-on-base`) for Power menu + **Battery Pill** (`QsBatteryInfoViewBase`, height `32 px`, radius `16 px`, `button_2` `13 px Medium`; normal fill `cros.sys.success-container` / `on-success-container`, Battery Saver fill `cros.sys.system-warning-container` / `system-on-warning-container`, critical fill `cros.sys.system-error-container` / `system-on-error-container`).
  - Right: Lock / Sign-out `IconButton` (`32 px`) + Settings gear `IconButton` (`32 px`, opens Visual Editor / Noctalia Settings).

---

### 2.3. Notification Center & Floating Toasts

- **Notification Center Bubble (`NotificationCenterBubble`)**:
  - Separate bubble anchored to `NotificationCenterTray` (does not merge into Quick Settings).
  - Width: **`400 px`** (`384 px` card width + `2 × 8 px` horizontal padding).
  - Outer corner radius: **`24 px`**, `8 px` margin from Shelf/edge.
  - Surface: `cros.sys.system-base-elevated` + blur sigma `30 px` + `HighlightBorder`.
  - Scrollable list clip radius: **`16 px`**; scrollbar top/bottom inset `16 px`.
  - Sectioning: Pinned/ongoing notifications above regular notifications, separated by **`8 px`** gap.
  - **Footer (`StackedNotificationBar`)**: height **`32 px`**, left side shows up to 3 `18 px` icons of scrolled-off notifications, right side has `"Clear all"` text/pill button (`button_2`, `cros.sys.primary`).
- **Grouped Card Stack & Dynamic Corner Radii**:
  - Card width: **`384 px`**, vertical gap between stacked cards: **`2 px`** (`kMessageListNotificationSpacing`), card surface `cros.sys.system-on-base` (opaque fallback `system-on-base-opaque`).
  - **Stack Corner Rules (`16 px` outer / `4 px` inner)**:
    - Single card: `(16, 16, 16, 16)`.
    - First card in stack: `(16, 16, 4, 4)`.
    - Middle cards in stack: `(4, 4, 4, 4)`.
    - Last card in stack: `(4, 4, 16, 16)`.
  - **Swipe-to-Dismiss Radius Morph**: While horizontally swiping card `i`, card `i` morphs to `(16, 16, 16, 16)`; card `i - 1` bottom corners morph `4 -> 16 px`; card `i + 1` top corners morph `4 -> 16 px`. On cancel, all revert smoothly (`200 ms`).
  - **Same-App Grouping**: Collapsed summary insets `TLBR(0, 50, 0, 16)`; child gap `4 px` (collapsed) / `0 px` (expanded). Expand/collapse duration: `300 ms` expand / `200 ms` collapse.
- **Notification Card Anatomy (`AshNotificationView`)**:
  - App icon circle: `24 × 24 px` (`16 px` inner glyph), colored by app accent (clamped to **`>= 6.0:1`** contrast ratio against dark card background in Dark Mode).
  - Optional right preview thumbnail: `48 × 48 px`, corner radius `8 px`.
  - Title: `Google Sans` / `Google Sans Text` `13 px Medium` (`cros.sys.on-surface`); body & timestamp: `12 px Regular` (`cros.sys.on-surface-variant`).
  - Action buttons row: `PillButton` (height `32 px`, radius `16 px`, `button_2` `13 px Medium`, `cros.sys.primary` text or `primary-container` accent).
- **Floating Notification Toasts (Popups)**:
  - Width: `360 px`–`384 px`, **all 4 corners `16 px`** (never `4 px`).
  - Surface: **`toast-shield-80`** (`surface3 @ 80%`) + blur sigma `30 px` + `HighlightBorderOnShadow` (`system-highlight` + `system-border1`) + optional `kElevation12` shadow.

---

### 2.4. Bubble Launcher (`AppListBubbleView`)

```text
+--------------------------------------------------------------+  width: 640 px (>=1200) or 544 px
|  ( Q )  Search your apps, files, web...                [Sort]|  SearchBoxView: pad (4,4,4,0)
|--------------------------------------------------------------|  1 px cros.sys.separator
|  Recent / Continue strip (optional)                          |
|   [App]    [App]    [App]    [App]    [App]    [App]         |  Cell: 80x88 px (dense)
|   Name     Name     Name     Name     Name     Name          |  Icon: 48 px (44 px visual)
+--------------------------------------------------------------+  height: 688 px, radius: 16 px
```

- **Outer Bubble**:
  - Width: **`640 px`** when display width `>= 1200 px`, else **`544 px`**.
  - Default height: **`688 px`** (clamped to `workAreaHeight - shelfHeight - 16 px` on compact screens).
  - Anchor: bottom-left (above `HomeButton`), **`8 px`** margin from Shelf and screen edge.
  - Corner radius: **`16 px`** (`kBubbleCornerRadius`).
  - Surface: `cros.sys.system-base-elevated` + blur sigma `30 px` (quality `0.33`) + `HighlightBorder` (no drop shadow by default).
- **Search Pill (`SearchBoxView`)**:
  - Container insets: `TLBR(4, 4, 4, 0)`, height `56 px`, search icon `20 px`, input typography `body_1` (`14 px / 20 px`), placeholder `cros.sys.on-surface-variant`.
  - Focus ring: **`28 px`** corner radius, `2 px` stroke (`cros.sys.focus-ring`), `4 px` inset.
  - Bottom divider: **`1 px`** solid `cros.sys.separator`.
- **App Grid (`AppListConfigType::kDense` for desktop bubble)**:
  - Grid cell: **`80 × 88 px`** (`96 × 120 px` in fullscreen/regular mode).
  - App icon box: **`48 × 48 px`** (`44 px` visual icon footprint).
  - Folder icon: **`50 × 50 px`** circle (`cros.sys.system-on-base`), containing 2×2 grid of `24 px` scaled mini-icons.
  - Label: `annotation_1` (`12 px Regular`, `line-height = 18 px`, 1–2 lines ellipsis).
  - New-install indicator: `8 px` dot (`cros.sys.primary`) left of label.
  - Drag interaction: icon scales to **`1.2×`** over **`200 ms`**.
- **Open / Close Motion**:
  - Open: height scales `75% -> 100%`, vertical offset `+8 px -> 0 px` (`LINEAR_OUT_SLOW_IN`), opacity `0 -> 1` (`LINEAR`), duration **`150 ms`** (`100 ms` for side Shelf).
  - Close: reverse over **`100 ms`** (`FAST_OUT_LINEAR_IN`).

---

### 2.5. Window Chrome & Overview (Compositor Integration Blueprint)

- **Restored / Floating Windows & PiP**: **`12 px`** corner radius on all 4 corners (maximized/fullscreen: `0 px`).
- **Titlebar / Border Colors**: Active `cros.sys.header` (`#dae2f9` Light / `#172030` Dark), inactive `cros.sys.header-unfocused` (`#dee2f0` Light / `#252b37` Dark); activation transition **`240 ms`**.
- **Caption Buttons** (minimize / maximize / close): **`36 × 40 px`** (rounded windows), ink drop opacity `0.06`.
- **Overview Thumbnails (`WindowMiniView`)**: **`12 px`** corner radius, **`40 px`** preview header height, `2 px` focus ring with `2 px` gap.

---

### 2.6. Typography Scale (GM3)

- **Font Stacks (Pango / Fontconfig & CSS)**:
  - **Display (`display_0`..`display_7`)**: `'Google Sans', 'Product Sans', 'Inter', 'Roboto', 'Noto Sans', sans-serif`
  - **UI / Body (`title_*`, `headline_*`, `button_*`, `body_*`, `annotation_*`, `label_*`)**: `'Google Sans Text', 'Google Sans', 'Inter', 'Roboto', 'Noto Sans', sans-serif`
  - **Local Linux/Noctalia note**: `Noto Sans` (full Cyrillic/Latin weight coverage) and `Material Symbols Rounded` are installed locally, while proprietary `Google Sans` is optional (users may drop `.ttf` files into `~/.local/share/fonts` or load via plugin `noctalia.loadFont()`).
  - *Tracking (letter-spacing):* `0` (ChromeOS GM3 omits explicit tracking overrides).

| Token | Ash C++ Constant | Family | Size (`px`) | Weight | Line Height (`px`) | Primary Shell Usage |
|---|---|---|---|---|---|---|
| `display_0` | `kCrosDisplay0` | Google Sans | `52` | `500` *(400 reg)* | `60` | Lock-screen clock / Hero display |
| `display_1` | `kCrosDisplay1` | Google Sans | `44` | `500` | `52` | Large numeric display |
| `display_2` | `kCrosDisplay2` | Google Sans | `36` | `500` | `44` | Page hero headers |
| `display_3` | `kCrosDisplay3` | Google Sans | `32` | `500` *(400 reg)* | `40` | Editor section display |
| `display_4` | `kCrosDisplay4` | Google Sans | `28` | `500` | `36` | Modal hero title |
| `display_5` | `kCrosDisplay5` | Google Sans | `24` | `500` | `32` | Calendar month / Dialog title |
| `display_6` | `kCrosDisplay6` | Google Sans | `22` | `500` *(400 reg)* | `28` | Subpage header |
| `display_7` | `kCrosDisplay7` | Google Sans | `18` | `500` | `24` | Prominent card header |
| `title_1` | `kCrosTitle1` | Google Sans Text | `16` | `500` | `24` | Quick Settings subpage title, dialog title |
| `title_2` | `kCrosTitle2` | Google Sans Text | `13` | `700` | `20` | Bold section/group headers |
| `headline_1` | `kCrosHeadline1` | Google Sans Text | `15` | `500` | `22` | Card headlines |
| `button_1` | `kCrosButton1` | Google Sans Text | `14` | `500` | `20` | Large `PillButton` (`36 px`) |
| `button_2` | `kCrosButton2` | Google Sans Text | `13` | `500` | `20` | `FeatureTile` primary title, `PillButton` (`32 px`), Status Area clock/date, Battery pill |
| `body_0` | `kCrosBody0` | Google Sans Text | `16` | `400` | `24` | Large `SystemTextfield` |
| `body_1` | `kCrosBody1` | Google Sans Text | `14` | `400` | `20` | Launcher `SearchBoxView`, medium inputs, body copy |
| `body_2` | `kCrosBody2` | Google Sans Text | `13` | `400` | `20` | Notification title (500 in Ash) / list rows |
| `annotation_1` | `kCrosAnnotation1` | Google Sans Text | `12` | `400` | `18` | `FeatureTile` subtitle, tooltips (max 3 lines), notification body, Launcher app labels |
| `annotation_2` | `kCrosAnnotation2` | Google Sans Text | `11` | `400` | `16` *(14 in compact tile)* | `FeatureTile` compact label, micro metadata |
| `label_1` | `kCrosLabel1` | Google Sans Text | `10` | `500` | `10` | Compact badges, notification counters |
| `label_2` | `kCrosLabel2` | Google Sans Text | `10` | `400` | `10` | Dense chart/indicator captions |

---

### 2.7. Motion Curves & Durations

#### Easing Curves (`ui/gfx/animation/tween.cc`)

| Token Name | Chromium `gfx::Tween` | Cubic-Bezier / Curve Definition | CSS / Noctalia Runtime Notes | Usage |
|---|---|---|---|---|
| `emphasized` | `EASE_IN_OUT_EMPHASIZED` | 2-segment `ThreePointCubicBezier(0.05,0, 0.133,0.06, 0.167,0.4, 0.208,0.82, 0.25,1)` | CSS `linear(...)` or fallback `cubic-bezier(0.2, 0, 0, 1)`; scale Noctalia `[shell.animation].speed` via `1 / durationScale` | Prominent on-screen morphs, tile/pill state transitions |
| `emphasized_decelerate` | `ACCEL_5_70_DECEL_90` | `cubic-bezier(0.05, 0.7, 0.1, 1)` | Exact single-segment CSS & Luau `onFrameTick` evaluator | Bubble & panel entrance |
| `emphasized_accelerate` | `ACCEL_30_DECEL_20_85` | `cubic-bezier(0.3, 0, 0.8, 0.15)` | Exact single-segment CSS & Luau evaluator | Bubble & panel exit |
| `standard` | `ACCEL_20_DECEL_100` | `cubic-bezier(0.2, 0, 0, 1)` | Exact single-segment CSS & Luau evaluator | Standard layout & state shifts |
| `standard_decelerate` | `ACCEL_LIN_DECEL_100` | `cubic-bezier(0, 0, 0, 1)` | Exact single-segment CSS & Luau evaluator | Snapping elements into place |
| `standard_accelerate` | `ACCEL_30_DECEL_LIN` | `cubic-bezier(0.3, 0, 1, 1)` | Exact single-segment CSS & Luau evaluator | Standard exits |
| `fast_out_slow_in` | `FAST_OUT_SLOW_IN` | `cubic-bezier(0.4, 0, 0.2, 1)` | Exact single-segment CSS & Luau evaluator | Base widget transitions (sliders, toggles, focus) |
| `linear_out_slow_in` | `LINEAR_OUT_SLOW_IN` | `cubic-bezier(0, 0, 0.2, 1)` | Exact single-segment CSS & Luau evaluator | Launcher bubble open |
| `fast_out_linear_in` | `FAST_OUT_LINEAR_IN` | `cubic-bezier(0.4, 0, 1, 1)` | Exact single-segment CSS & Luau evaluator | Launcher bubble close |

#### Shell Transition Durations

| Transition | Duration (`ms`) | Curve |
|---|---|---|
| Shadow elevation fade | `100` | `standard` |
| Launcher close / Tray bubble dismiss | `100` | `fast_out_linear_in` |
| Launcher open (bottom Shelf / side Shelf) | `150` / `100` | `linear_out_slow_in` (+ linear opacity) |
| Notification collapse / Icon drag scale (`1.2×`) | `200` | `standard` |
| Window header active/inactive recolor | `240` | `fast_out_slow_in` |
| Notification expand / Shelf bg & hotseat / Calendar month | `300` | `emphasized` |

---

### 2.8. Elevation, Shadows & Dual-Stroke `HighlightBorder`

#### ChromeOS System UI Shadow Formula (`MakeChromeOSSystemUIShadowValues`)

Unlike classic MD2 (`blur = 2 * E`), ChromeOS System UI sets **both key and ambient blur equal to elevation `E`** (in CSS px; Skia doubles internally via `kBlurCorrection = 2`):

- **Key shadow**: `offset = (0, E)`, `blur = E`, `spread = 0`, color `cros.sys.shadow @ 20%`.
- **Ambient shadow**: `offset = (0, 0)`, `blur = E`, `spread = 0`, color `cros.sys.shadow @ 10%`.

| Level | `E` (`px`) | CSS `box-shadow` (Light / Dark) | Usage |
|---|---|---|---|
| `elevation_4` | `4` | `0 4px 4px rgba(shadow, 0.20), 0 0 4px rgba(shadow, 0.10)` | Tooltips, elevated inline cards |
| `elevation_12` | `12` | `0 12px 12px rgba(shadow, 0.20), 0 0 12px rgba(shadow, 0.10)` | Floating toasts, optional system bubbles (`kSystemTrayShadow`) |
| `elevation_24` | `24` | `0 24px 24px rgba(shadow, 0.20), 0 0 24px rgba(shadow, 0.10)` | App windows, modal dialogs |

#### Dual-Stroke `HighlightBorder` Rendering Blueprint

Every translucent system surface (`Quick Settings`, `Notification Center`, `Launcher`, `Toast`, desktop `Shelf`) renders a crisp 2-layer glass edge so boundaries stay legible on both bright white and pitch-black wallpapers even without drop shadows:

1. **Outer Stroke (`1 px` on outer perimeter)**:
   - Color: `cros.sys.system-border` (`#000000 @ 8%` Light & Dark; or `system-border1` `#000000 @ 6%` Light when paired with a shadow).
   - Corner radius: `R` (matches container radius: `24 px` for QS/NC, `16 px` for Launcher/Toasts).
2. **Inner Specular Highlight (`1 px` inset by `1 px` inside outer stroke)**:
   - Color: `cros.sys.system-highlight` (`#ffffff @ 16%` Light, `#ffffff @ 6%` Dark).
   - Corner radius: `max(0, R - 1)`.
3. **Noctalia v5 Luau / CSS Implementation Pattern**:
   - **Noctalia v5 Luau (`ui.box`)**: Outer `ui.box({ radius = R, border = tokens.systemBorder, borderWidth = 1, padding = 1, fill = tokens.systemBaseElevated })` wrapping inner `ui.box({ radius = math.max(0, R - 1), border = tokens.systemHighlight, borderWidth = 1, fill = "transparent", children = ... })`.
   - **CSS (Web Visual Studio Preview)**: `border: 1px solid var(--cros-sys-system-border); box-shadow: inset 0 0 0 1px var(--cros-sys-system-highlight);` (optionally appended with `elevation_*` shadow).

---

## 3. Visual Editor Parameter Schema (`chromeos-theme.json`)

Both the **Noctalia v5.6.0 compiler/Luau plugin runtime** and the **Visual Editor** (Web Visual Studio + In-Shell Luau Customizer) read and write a single shared configuration file: **`chromeos-theme.json`**. The Visual Editor mutates the declarative parameters, runs the deterministic HCT/token resolver in real time, updates the live preview canvas, and atomically writes `chromeos-theme.json` (plus optional pre-resolved `resolvedTokens` containing both full `cros.sys.*` tokens and Noctalia Palette Format 2 `#RRGGBB` roles for instant hot reload).

### 3.1. Editable Visual Editor Controls

| Control Group | Parameter Path | Widget Type | Range / Options | Default |
|---|---|---|---|---|
| **Presets** | `preset` | Preset Card Grid | `authentic_dark`, `authentic_light`, `opaque_performance`, `vibrant_dark`, `expressive_dark`, `compact_dark`, `custom` | `authentic_dark` |
| **Color & Monet** | `color.mode` | Segmented Toggle | `dark`, `light`, `auto` | `dark` |
| | `color.source` | Segmented Toggle | `wallpaper`, `static` | `static` |
| | `color.seedColor` | Color Picker + 6 ChromeOS Swatches | Hex `#RRGGBB` (`#669df6`, `#12b5cb`, `#34a853`, `#fbbc04`, `#ee675c`, `#a142f4`) | `#669df6` |
| | `color.scheme` | 5-Option Pill Picker | `tonal_spot`, `vibrant`, `neutral`, `expressive`, `static` | `tonal_spot` |
| | `color.specVersion` | 3-Option Pill Picker | `2021` (`Jelly`), `2025` (`Expressive`), `2026` (`CMF`) | `2021` |
| | `color.harmonizeStatus` | Switch | `true` / `false` | `true` |
| **Material & Blur** | `material.blurEnabled` | Switch | `true` / `false` *(auto-switches `system-base-elevated` <-> `-opaque`)* | `true` |
| | `material.blurSigma` | Slider | `0` .. `60` px (step `2`) | `30` |
| | `material.surfaceOpacity` | Slider | `0.65` .. `1.00` (step `0.02`) | `0.90` |
| | `material.toastOpacity` | Slider | `0.65` .. `1.00` (step `0.02`) | `0.80` |
| | `material.highlightBorder.enabled` | Switch | `true` / `false` | `true` |
| | `material.highlightBorder.innerOpacityScale` | Slider | `0.0` .. `2.0` (step `0.1`) | `1.0` |
| | `material.bubbleShadow` | Select | `none`, `elevation_4`, `elevation_12`, `elevation_24` | `none` |
| **Geometry & Radii** | `geometry.radiusScale` | Slider | `0.0` .. `1.5` (step `0.05`; multiplies `24/16/12/4` tokens) | `1.0` |
| | `geometry.bubbleRadius` | Numeric / Slider | `8` .. `32` px | `24` |
| | `geometry.launcherRadius` | Numeric / Slider | `8` .. `28` px | `16` |
| | `geometry.cardRadius` | Numeric / Slider | `4` .. `24` px | `16` |
| | `geometry.stackedInnerRadius` | Numeric / Slider | `0` .. `12` px | `4` |
| | `geometry.windowCornerRadius` | Numeric / Slider | `0` .. `20` px | `12` |
| **Shelf** | `shelf.position` | Segmented Toggle | `bottom`, `left`, `right` | `bottom` |
| | `shelf.density` | Segmented Toggle | `dense` (`48px`), `semi_dense` (`52px`), `comfortable` (`56px`) | `dense` |
| | `shelf.style` | Segmented Toggle | `docked`, `floating` | `docked` |
| | `shelf.opaqueOnMaximized` | Switch | `true` / `false` | `true` |
| | `shelf.showDatePill` | Switch | `true` / `false` | `true` |
| | `shelf.autoHide` | Switch | `true` / `false` | `false` |
| **Quick Settings** | `quickSettings.width` | Slider | `360` .. `440` px (step `8`) | `400` |
| | `quickSettings.showMediaPlayer` | Switch | `true` / `false` | `true` |
| | `quickSettings.showBatteryPill` | Switch | `true` / `false` | `true` |
| **Typography** | `typography.displayFamily` | Font Picker | Installed fonts (default `Google Sans`) | `Google Sans` |
| | `typography.uiFamily` | Font Picker | Installed fonts (default `Google Sans Text`) | `Google Sans Text` |
| | `typography.scale` | Slider | `0.85` .. `1.25` (step `0.05`) | `1.0` |
| **Motion** | `motion.enabled` | Switch | `true` / `false` | `true` |
| | `motion.durationScale` | Slider | `0.5` .. `1.5` (step `0.1`) | `1.0` |

### 3.2. Live Preview Canvas Requirements

The Visual Editor must render an interactive **mini desktop preview** over a selectable sample/current wallpaper containing all 5 core ChromeOS surfaces reacting live (`< 16 ms` on slider drag):

1. **Shelf + Status Area Strip**: `HomeButton`, 4 sample app icons (1 pinned, 1 running `6×2`, 1 active `12×2`, 1 with notification badge), `NotificationCenterTray` counter, paired asymmetric `DateTray` + `UnifiedSystemTray` (clickable to toggle active `system-primary-container` state).
2. **Quick Settings Bubble**: 2 Primary `FeatureTile`s (1 active, 1 inactive) + 2 Compact `FeatureTile`s (1 active, 1 disabled), interactive Volume & Brightness `32 px` pill sliders, and Footer with Battery pill (toggleable Normal / Battery Saver preview).
3. **Notification Center Stack + Floating Toast**: 3 stacked notification cards demonstrating `16 px` outer / `4 px` inner radii + interactive hover/swipe radius morph, plus 1 floating `80%` toast.
4. **Bubble Launcher Snippet**: `SearchBoxView` with `28 px` focus ring, `1 px` separator, and 4-column dense app grid with folder circle.
5. **Token Swatch Inspector**: Live grid of `cros.sys.*` resolved hex/rgba values with WCAG contrast ratio badges for `on-surface` / `system-on-primary-container` / `on-primary`.

---

### 3.3. Shared JSON Schema (`chromeos-theme.schema.json`, Draft 2020-12)

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "https://noctalia-chromeos.local/schemas/chromeos-theme.schema.json",
  "title": "ChromeOS Theme Configuration for Noctalia Shell",
  "type": "object",
  "required": ["schemaVersion", "color", "material", "geometry", "shelf", "quickSettings", "typography", "motion"],
  "additionalProperties": false,
  "properties": {
    "schemaVersion": { "type": "integer", "const": 1 },
    "preset": {
      "type": "string",
      "enum": [
        "authentic_dark",
        "authentic_light",
        "opaque_performance",
        "vibrant_dark",
        "expressive_dark",
        "compact_dark",
        "custom"
      ],
      "default": "authentic_dark"
    },
    "color": {
      "type": "object",
      "required": ["mode", "source", "seedColor", "scheme", "harmonizeStatus"],
      "additionalProperties": false,
      "properties": {
        "mode": { "type": "string", "enum": ["dark", "light", "auto"], "default": "dark" },
        "source": { "type": "string", "enum": ["wallpaper", "static"], "default": "static" },
        "seedColor": { "type": "string", "pattern": "^#[0-9a-fA-F]{6}$", "default": "#669df6" },
        "scheme": {
          "type": "string",
          "enum": ["tonal_spot", "vibrant", "neutral", "expressive", "static"],
          "default": "tonal_spot"
        },
        "specVersion": {
          "type": "string",
          "enum": ["2021", "2025", "2026"],
          "default": "2021"
        },
        "harmonizeStatus": { "type": "boolean", "default": true }
      }
    },
    "material": {
      "type": "object",
      "required": ["blurEnabled", "blurSigma", "blurQuality", "surfaceOpacity", "toastOpacity", "highlightBorder", "bubbleShadow"],
      "additionalProperties": false,
      "properties": {
        "blurEnabled": { "type": "boolean", "default": true },
        "blurSigma": { "type": "number", "minimum": 0, "maximum": 60, "default": 30 },
        "blurQuality": { "type": "number", "minimum": 0.1, "maximum": 1.0, "default": 0.33 },
        "surfaceOpacity": { "type": "number", "minimum": 0.65, "maximum": 1.0, "default": 0.9 },
        "toastOpacity": { "type": "number", "minimum": 0.65, "maximum": 1.0, "default": 0.8 },
        "highlightBorder": {
          "type": "object",
          "required": ["enabled", "innerOpacityScale"],
          "additionalProperties": false,
          "properties": {
            "enabled": { "type": "boolean", "default": true },
            "innerOpacityScale": { "type": "number", "minimum": 0.0, "maximum": 2.0, "default": 1.0 }
          }
        },
        "bubbleShadow": {
          "type": "string",
          "enum": ["none", "elevation_4", "elevation_12", "elevation_24"],
          "default": "none"
        }
      }
    },
    "geometry": {
      "type": "object",
      "required": ["radiusScale", "bubbleRadius", "launcherRadius", "cardRadius", "stackedInnerRadius", "windowCornerRadius", "workAreaPadding"],
      "additionalProperties": false,
      "properties": {
        "radiusScale": { "type": "number", "minimum": 0.0, "maximum": 1.5, "default": 1.0 },
        "bubbleRadius": { "type": "integer", "minimum": 8, "maximum": 32, "default": 24 },
        "launcherRadius": { "type": "integer", "minimum": 8, "maximum": 28, "default": 16 },
        "cardRadius": { "type": "integer", "minimum": 4, "maximum": 24, "default": 16 },
        "stackedInnerRadius": { "type": "integer", "minimum": 0, "maximum": 12, "default": 4 },
        "windowCornerRadius": { "type": "integer", "minimum": 0, "maximum": 20, "default": 12 },
        "workAreaPadding": { "type": "integer", "minimum": 0, "maximum": 24, "default": 8 }
      }
    },
    "shelf": {
      "type": "object",
      "required": ["position", "density", "style", "opaqueOnMaximized", "showDatePill", "autoHide"],
      "additionalProperties": false,
      "properties": {
        "position": { "type": "string", "enum": ["bottom", "left", "right"], "default": "bottom" },
        "density": { "type": "string", "enum": ["dense", "semi_dense", "comfortable"], "default": "dense" },
        "style": { "type": "string", "enum": ["docked", "floating"], "default": "docked" },
        "opaqueOnMaximized": { "type": "boolean", "default": true },
        "showDatePill": { "type": "boolean", "default": true },
        "autoHide": { "type": "boolean", "default": false }
      }
    },
    "quickSettings": {
      "type": "object",
      "required": ["width", "detailedViewHeight", "showMediaPlayer", "showBatteryPill"],
      "additionalProperties": false,
      "properties": {
        "width": { "type": "integer", "minimum": 360, "maximum": 440, "default": 400 },
        "detailedViewHeight": { "type": "integer", "minimum": 380, "maximum": 560, "default": 464 },
        "showMediaPlayer": { "type": "boolean", "default": true },
        "showBatteryPill": { "type": "boolean", "default": true }
      }
    },
    "typography": {
      "type": "object",
      "required": ["displayFamily", "uiFamily", "fallbackStack", "scale"],
      "additionalProperties": false,
      "properties": {
        "displayFamily": { "type": "string", "default": "Google Sans" },
        "uiFamily": { "type": "string", "default": "Google Sans Text" },
        "fallbackStack": {
          "type": "array",
          "items": { "type": "string" },
          "default": ["Product Sans", "Roboto", "Inter", "Noto Sans", "sans-serif"]
        },
        "scale": { "type": "number", "minimum": 0.85, "maximum": 1.25, "default": 1.0 }
      }
    },
    "motion": {
      "type": "object",
      "required": ["enabled", "durationScale"],
      "additionalProperties": false,
      "properties": {
        "enabled": { "type": "boolean", "default": true },
        "durationScale": { "type": "number", "minimum": 0.5, "maximum": 1.5, "default": 1.0 }
      }
    },
    "resolvedTokens": {
      "type": "object",
      "description": "Optional pre-computed token snapshot written by the engine/Visual Editor for instant Luau plugin loading and Noctalia Palette Format 2 export without recomputing HCT.",
      "properties": {
        "activeMode": { "type": "string", "enum": ["light", "dark"] },
        "colors": {
          "type": "object",
          "description": "Resolved cros.sys.* tokens for activeMode formatted as #RRGGBB or CSS #RRGGBBAA.",
          "additionalProperties": { "type": "string" }
        },
        "noctaliaPaletteV2": {
          "type": "object",
          "description": "Strict 6-digit #RRGGBB 15-role mapping ready to emit ~/.config/noctalia/palettes/ChromeOS-*.json (version 2).",
          "properties": {
            "dark": { "type": "object", "additionalProperties": { "type": "string", "pattern": "^#[0-9a-fA-F]{6}$" } },
            "light": { "type": "object", "additionalProperties": { "type": "string", "pattern": "^#[0-9a-fA-F]{6}$" } }
          }
        }
      }
    }
  }
}
```

---

### 3.4. Default `chromeos-theme.json` Instance (Authentic Dark, Seed `#669df6`)

```json
{
  "schemaVersion": 1,
  "preset": "authentic_dark",
  "color": {
    "mode": "dark",
    "source": "static",
    "seedColor": "#669df6",
    "scheme": "tonal_spot",
    "specVersion": "2021",
    "harmonizeStatus": true
  },
  "material": {
    "blurEnabled": true,
    "blurSigma": 30,
    "blurQuality": 0.33,
    "surfaceOpacity": 0.9,
    "toastOpacity": 0.8,
    "highlightBorder": {
      "enabled": true,
      "innerOpacityScale": 1.0
    },
    "bubbleShadow": "none"
  },
  "geometry": {
    "radiusScale": 1.0,
    "bubbleRadius": 24,
    "launcherRadius": 16,
    "cardRadius": 16,
    "stackedInnerRadius": 4,
    "windowCornerRadius": 12,
    "workAreaPadding": 8
  },
  "shelf": {
    "position": "bottom",
    "density": "dense",
    "style": "docked",
    "opaqueOnMaximized": true,
    "showDatePill": true,
    "autoHide": false
  },
  "quickSettings": {
    "width": 400,
    "detailedViewHeight": 464,
    "showMediaPlayer": true,
    "showBatteryPill": true
  },
  "typography": {
    "displayFamily": "Google Sans",
    "uiFamily": "Google Sans Text",
    "fallbackStack": ["Product Sans", "Roboto", "Inter", "Noto Sans", "sans-serif"],
    "scale": 1.0
  },
  "motion": {
    "enabled": true,
    "durationScale": 1.0
  },
  "resolvedTokens": {
    "activeMode": "dark",
    "colors": {
      "primary": "#aac7ff",
      "onPrimary": "#002f64",
      "primaryContainer": "#3c475c",
      "onPrimaryContainer": "#d6e3ff",
      "systemPrimaryContainer": "#aac7ff",
      "systemOnPrimaryContainer": "#001b3e",
      "secondary": "#bec6dc",
      "onSecondary": "#283141",
      "secondaryContainer": "#3e4759",
      "onSecondaryContainer": "#dae2f9",
      "tertiary": "#dcbce0",
      "onTertiary": "#3f2844",
      "surface": "#191c20",
      "surface3": "#292f39",
      "appBase": "#15181c",
      "appBaseShaded": "#000000",
      "baseElevated": "#2c313b",
      "header": "#172030",
      "headerUnfocused": "#252b37",
      "systemBase": "#000000",
      "systemBaseElevated": "#292f39e6",
      "systemBaseElevatedOpaque": "#292f39",
      "toastShield80": "#292f39cc",
      "systemOnBase": "#5b5e6680",
      "systemOnBaseOpaque": "#44474e",
      "systemOnBase1": "#fdfbff1a",
      "onSurface": "#e2e2e9",
      "onSurfaceVariant": "#c4c6d0",
      "outline": "#8e9099",
      "separator": "#e2e2e924",
      "disabled": "#e2e2e961",
      "disabledOpaque": "#44474e",
      "disabledContainer": "#e2e2e91f",
      "scrim": "#00000099",
      "systemHighlight": "#ffffff0f",
      "systemBorder": "#00000014",
      "systemBorder1": "#00000014",
      "focusRing": "#aac7ff",
      "focusRingOnPrimaryContainer": "#3b5e98",
      "highlightShape": "#89acea4c",
      "hoverOnProminent": "#191c200f",
      "hoverOnSubtle": "#fdfbff1a",
      "ripplePrimary": "#6f91ce52",
      "rippleNeutralOnSubtle": "#e2e2e929",
      "success": "#6ddc94",
      "successContainer": "#27332a",
      "onSuccessContainer": "#89f9af",
      "warning": "#f7be00",
      "systemWarningContainer": "#f7be00",
      "systemOnWarningContainer": "#251a00",
      "error": "#ffb59e",
      "systemErrorContainer": "#ffb59e",
      "systemOnErrorContainer": "#3a0b00",
      "progress": "#75d3f0",
      "privacyIndicator": "#37be5f",
      "shadowKey": "#00000033",
      "shadowAmbient": "#0000001a"
    },
    "noctaliaPaletteV2": {
      "dark": {
        "primary": "#aac7ff",
        "on_primary": "#002f64",
        "secondary": "#bec6dc",
        "on_secondary": "#283141",
        "tertiary": "#dcbce0",
        "on_tertiary": "#3f2844",
        "error": "#ffb59e",
        "on_error": "#3a0b00",
        "surface": "#191c20",
        "on_surface": "#e2e2e9",
        "surface_container": "#292f39",
        "on_surface_variant": "#c4c6d0",
        "outline_variant": "#44474e",
        "hover": "#393b41",
        "on_hover": "#e2e2e9"
      },
      "light": {
        "primary": "#3b5e98",
        "on_primary": "#ffffff",
        "secondary": "#565f71",
        "on_secondary": "#ffffff",
        "tertiary": "#705575",
        "on_tertiary": "#ffffff",
        "error": "#cd4d22",
        "on_error": "#ffffff",
        "surface": "#fdfbff",
        "on_surface": "#191c20",
        "surface_container": "#e8eaf4",
        "on_surface_variant": "#44474e",
        "outline_variant": "#c4c6d0",
        "hover": "#e0e2ec",
        "on_hover": "#191c20"
      }
    }
  }
}
```

### 3.5. Built-in Visual Editor Presets

| Preset ID | Overrides over `authentic_dark` |
|---|---|
| `authentic_dark` | Default ChromeOS Dark (`#669df6`, `tonal_spot`, blur `30`, `48 px` docked bottom Shelf, `HighlightBorder` on) |
| `authentic_light` | `color.mode = "light"` (Light `cros.sys.*` palette, `system-highlight` `#ffffff @ 16%`) |
| `opaque_performance` | `material.blurEnabled = false`, `material.surfaceOpacity = 1.0` (matches ChromeOS `<= 4 GiB` opaque fallback) |
| `vibrant_dark` | `color.scheme = "vibrant"`, `color.source = "wallpaper"` |
| `expressive_dark` | `color.scheme = "expressive"`, `color.source = "wallpaper"` |
| `compact_dark` | `shelf.density = "dense"`, `geometry.radiusScale = 0.85`, `quickSettings.width = 368`, `typography.scale = 0.95` |

### 3.6. Runtime Resolution Contract (Noctalia Shell <-> Visual Editor)

1. **Effective Radius Calculation**: Any configurable radius `R` resolves to `Math.round(R * geometry.radiusScale)`. Pill shapes (`Shelf` Status Area pills, `QuickSettingsSlider` filled bar, `PillButton`, `IconButton`) remain `Math.min(w, h) / 2` unless `radiusScale == 0`.
2. **Blur / Opaque Switching**: When `material.blurEnabled == false` OR `material.surfaceOpacity >= 1.0`, the runtime disables backdrop blur (`sigma = 0`) and substitutes `systemBaseElevatedOpaque` / `systemOnBaseOpaque` (matching `BlurredBackgroundShield` in Ash).
3. **Shelf Density Resolution**:
   - `dense` -> `shelfHeight = 48`, `cellSize = 48`, `iconSize = 36`, `controlSize = 36`, `controlMargin = 6`
   - `semi_dense` -> `shelfHeight = 52`, `cellSize = 52`, `iconSize = 40`, `controlSize = 38`, `controlMargin = 7`
   - `comfortable` -> `shelfHeight = 56`, `cellSize = 56`, `iconSize = 44`, `controlSize = 40`, `controlMargin = 8`
4. **Noctalia v5.6.0 & Niri 26.04 Compilation Mapping**:
   - **Palette Format 2 JSON** (`~/.config/noctalia/palettes/ChromeOS-*.json`, `"version": 2`, `"base": "ChromeOS"`, strict 6-digit `#RRGGBB`):
     - `primary` / `on_primary` <- `cros.sys.primary` / `on-primary`
     - `secondary` / `on_secondary` <- `cros.sys.secondary` / `on-secondary`
     - `tertiary` / `on_tertiary` <- `cros.sys.tertiary` / `on-tertiary`
     - `error` / `on_error` <- harmonized `cros.sys.error` / `system-on-error-container` (dark) or `#ffffff` (light)
     - `surface` / `on_surface` <- `cros.sys.surface` / `on-surface`
     - `surface_container` / `on_surface_variant` <- `cros.sys.surface3` (`system-base-elevated-opaque`) / `on-surface-variant`
     - `outline_variant` <- `ref.neutralvariant30` (dark) / `ref.neutralvariant80` (light)
     - `hover` / `on_hover` <- `ref.neutral25` (dark) / `cros.sys.system-base` (light) & `cros.sys.on-surface`
     - Plus 16-color `terminal` block derived from `app-base` / `on-surface` + harmonized `red`/`green`/`yellow`/`blue` + `primary`/`tertiary`.
   - **Noctalia Drop-In TOML (`90-chromeos.toml`)**:
     - `[bar.chromeos_shelf]`: `position = shelf.position`, `thickness = shelfHeight`, `background_opacity = material.blurEnabled ? material.surfaceOpacity : 1.0`, `compositor_blur = material.blurEnabled`.
     - `[shell]`: `font_family = typography.uiFamily`, `corner_radius_scale = geometry.radiusScale`, `panel.transparency_mode = material.blurEnabled ? "glass" : "solid"`, `animation.speed = motion.enabled ? (1.0 / motion.durationScale) : 0.0`.
   - **Niri 26.04 KDL (`chromeos-blur.kdl`)**:
     - `blur { passes = clamp(round(blurSigma / 10), 1, 5); offset = round(blurSigma / 10, 1); noise = 0.02; saturation = 1.1; }` + `layer-rule` (`xray false`) on `^noctalia-` + `window-rule { geometry-corner-radius <windowCornerRadius>; clip-to-geometry true; }`.
   - **Luau Plugin (`chromeos/shell`, `plugin_api = 44`)**:
     - Reads full `resolvedTokens.colors` directly from `chromeos-theme.json` for exact ChromeOS-only roles (`systemPrimaryContainer`, `systemOnPrimaryContainer`, `systemBaseElevated`, `systemOnBase`, `systemHighlight`, `systemBorder`, `toastShield80`, harmonized status containers) while staying synchronized with `noctalia.getColor()`.
