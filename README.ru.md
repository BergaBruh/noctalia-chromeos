# noctalia-chromeos

[English](README.md) | **Русский**

Порт дизайн-языка **ChromeOS GM3 (Jelly)** на **Noctalia Shell v5.6.0+** (C++20 + Luau) и композитор **Niri 26.04+** с единой схемой `chromeos-theme.json`, детерминированным HCT/Monet-компилятором (`2021` Jelly, `2025` Expressive, `2026` CMF), самодостаточным Luau-плагином и нативным визуальным редактором на Rust GPUI.

Работает поверх стандартной установки Noctalia без форка C++-кода и без правки вашего `~/.config/noctalia/config.toml`.

---

## Скриншоты

### ChromeOS Shelf, Quick Settings и центр уведомлений (`bergabruh/chromeos-shell`)
| Quick Settings Bubble | Центр уведомлений |
|---|---|
| ![ChromeOS Quick Settings](docs/screenshots/quick-settings.png) | ![ChromeOS Notification Center](docs/screenshots/notifications.png) |

### Встроенный кастомайзер (In-Shell Customizer)
![In-Shell ChromeOS Customizer](docs/screenshots/customizer.png)

### Visual Studio (`studio/`)
| Live Stage | Инспектор HCT-токенов и палитры |
|---|---|
| ![ChromeOS Studio Live Stage](docs/screenshots/studio-live-stage.png) | ![ChromeOS Studio Tokens](docs/screenshots/studio-tokens.png) |

---

## Что внутри

| Директория | Назначение |
|---|---|
| `engine/` | Детерминированный HCT/Monet-компилятор (Node.js 24 + TypeScript, 5 схем: `tonal_spot`, `vibrant`, `neutral`, `expressive`, `static`; Color Spec: `2021` Jelly, `2025` Expressive, `2026` CMF). Генерирует Noctalia Palette Format 2 (`palette.json`) с WCAG AA (`>= 4.5:1`) цветами терминала, полные токены (`tokens.json`), drop-in профиль `90-chromeos.toml` и правила размытия для Niri `chromeos-blur.kdl`. |
| `schema/` & `presets/` | JSON Schema (`chromeos-theme.schema.json`) и готовые пресеты ChromeOS (`authentic-dark`, `authentic-light`, `vibrant-dark`, `expressive-dark`, `neutral-dark`, `static-blue`). |
| `chromeos-shell/` | Самодостаточный плагин Noctalia v5 (`bergabruh/chromeos-shell`, чистый Luau `plugin_api = 52`, без обязательных внешних зависимостей; [README плагина](chromeos-shell/README.ru.md) · [EN](chromeos-shell/README.md)): виджет Status Area (`shelf-status`), компактная панель Quick Settings (`quick-settings`) с `FeatureTile`, объединённой плиткой Wi-Fi/LAN, DDC/CI-яркостью по мониторам, опциональной плиткой Packet (Quick Share) и dual-stroke `HighlightBorder`, центр уведомлений (`notifications`), D-Bus сервис (`notif-watcher`) и встроенный HCT-кастомайзер (`customizer`). Готов для подключения как Git-источник Noctalia или публикации в `noctalia-dev/community-plugins`. |
| `studio/` | **Native Rust GPUI Visual Studio** (`noctalia-chromeos-studio`, `gpui 0.3.0`): нативное Wayland-приложение с локальным HCT-движком на Rust (`2021`/`2025`/`2026` CMF), живой сценой рабочего стола ChromeOS, инспектором токенов/WCAG и кнопками `Validate` / `Apply`. |
| `templates/` | Справочные шаблоны: `noctalia/90-chromeos.toml.tmpl`, `niri/chromeos-blur.kdl.tmpl` и опциональные GTK4/libadwaita-стили `gtk-qt/chromeos-overrides.css`. |
| `scripts/` | Безопасные скрипты: `sandbox-run.sh` (песочница в `/tmp`), `install.sh` (установка/удаление с бэкапами и `--dry-run`), `verify.sh` (единая проверка всего репозитория). |
| `docs/` | Исследование Chromium Ash GM3/Jelly (`docs/research/chromeos-design-language.md`), разбор архитектуры Noctalia v5 (`docs/research/noctalia-architecture.md`), спецификация токенов и Color Spec `2021`/`2025`/`2026` (`docs/design/chromeos-tokens-spec.md`) и скриншоты (`docs/screenshots/`). |

### Требования

- **Noctalia Shell** `v5.6.0+` *(проверено на `v5.8.0`)*
- **Niri** `26.04+` *(проверено на `26.12`, для `ext-background-effects` blur; без него всё работает в opaque-режиме)*
- **Node.js** `>= 24` *(запуск `.ts` напрямую без отдельного шага сборки для `engine/`)*
- **Rust / Cargo** *(опционально — нужен только для сборки нативной GPUI-студии `studio/`)*
- **Шрифты:** по умолчанию используется стек `"Google Sans Text, Google Sans, Inter, Roboto, Noto Sans, sans-serif"` (на Arch Linux достаточно `noto-fonts`; при желании установите `inter-font`, `ttf-roboto` или локальный `Google Sans` в `~/.local/share/fonts`).

---

## 1. Быстрая проверка в песочнице (без изменений в `~/.config`)

Скрипт `sandbox-run.sh` поднимает изолированное окружение в `/tmp` через `NOCTALIA_CONFIG_HOME`, `NOCTALIA_STATE_HOME` и `NOCTALIA_DATA_HOME`, компилирует выбранный пресет, линкует `chromeos-shell/` и прогоняет `noctalia config validate`, `noctalia plugins lint` и `niri validate`:

```bash
# Проверка пресета в /tmp (автоочистка после завершения)
./scripts/sandbox-run.sh --preset authentic-dark

# Открыть нативную Rust GPUI Visual Studio, привязанную к песочнице (живой рабочий стол не затрагивается)
./scripts/sandbox-run.sh --preset authentic-dark --studio

# Оставить файлы песочницы в /tmp для ручного осмотра
./scripts/sandbox-run.sh --preset authentic-light --keep
```

---

## 2. Установка (неразрушающая)

`install.sh` **не трогает** существующий `~/.config/noctalia/config.toml` — он записывает отдельный drop-in файл `90-chromeos.toml`, палитру `palettes/ChromeOS.json` и симлинк плагина `~/.local/share/noctalia/plugins/chromeos-shell`. Перед изменением любого существующего файла создаётся бэкап с меткой времени в `~/.local/state/noctalia-chromeos/backups/<YYYYMMDD-HHMMSS>/`.

```bash
# Предпросмотр всех действий без записи на диск
./scripts/install.sh --dry-run --preset authentic-dark --with-niri

# Установка пресета ChromeOS Dark + плагина + Niri blur
./scripts/install.sh --preset authentic-dark --with-niri

# Дополнительно установить лёгкий GTK4/libadwaita override
./scripts/install.sh --preset authentic-dark --with-niri --with-gtk
```

> **Приоритет `settings.toml`:** в Noctalia v5 файл `~/.local/state/noctalia/settings.toml` (переопределения из GUI Settings) загружается *после* `~/.config/noctalia/*.toml`. При живой установке `install.sh` и `engine/src/cli.ts apply` автоматически синхронизируют ключевые визуальные параметры через `noctalia msg config-set` (палитру, `widget.taskbar.colorize_icons = false`, `shell.launcher.colorize_icons = false`, `shell.corner_radius_scale`, флаги рамок, `bar.chromeos_shelf.border_width = 0`, `bar.chromeos_shelf.capsule = false` и `widget.clock.anchor = false`), не перезаписывая ваши пользовательские `bar.order` и `bar.chromeos_shelf.end`.

---

## 3. ChromeOS Visual Studio и встроенный кастомайзер

### Нативная Visual Studio (`studio/`)

Нативный Wayland-редактор без браузера с мгновенным HCT-пересчётом для **Color Spec `2021` (Jelly)**, **`2025` (Expressive)** и **`2026` (CMF)**, интерактивным превью рабочего стола ChromeOS и инспектором токенов/WCAG:

```bash
# Сборка и запуск релизной версии
cargo run --manifest-path studio/Cargo.toml --release

# Или запуск против изолированной песочницы в /tmp
./scripts/sandbox-run.sh --preset authentic-dark --studio
```

После сборки бинарника `studio/target/release/noctalia-chromeos-studio` (или его установки в `PATH` / `~/.local/bin`) в шапке встроенного кастомайзера автоматически появляется кнопка **Visual Studio**, запускающая нативное GPUI-приложение.

### Встроенный кастомайзер, Quick Settings и Status Area (`bergabruh/chromeos-shell`)

Самодостаточный плагин можно установить напрямую как Git-источник Noctalia без запуска `install.sh` (подробнее в [chromeos-shell/README.ru.md](chromeos-shell/README.ru.md) · [English](chromeos-shell/README.md)):

```bash
noctalia msg plugins source add chromeos git https://github.com/BergaBruh/noctalia-chromeos
noctalia msg plugins enable bergabruh/chromeos-shell
```

На нижней панели монтируется виджет `bergabruh/chromeos-shell:shelf-status` со стандартным поведением ChromeOS:
- **Круглый счётчик уведомлений (`[3]`)** → Notification Center (`bergabruh/chromeos-shell:notifications`)
- **Пилюля даты (`Jan 2`)** → Календарь и большие часы (`control-center calendar`)
- **Пилюля статуса (`HH:MM`, Wi-Fi/LAN, BT, батарея)** → Quick Settings Bubble (`bergabruh/chromeos-shell:quick-settings`)
- **Правый клик по Status Area** → In-Shell Customizer (`bergabruh/chromeos-shell:customizer`)

**Возможности Quick Settings:**
- Объединённая плитка **Wi-Fi + Ethernet (LAN)** с мгновенной синхронизацией Status Area.
- Неблокирующие ползунки **яркости по мониторам (DDC/CI)** для внешних экранов наряду с внутренней подсветкой (`brightnessctl` / sysfs).
- Автоматическая плитка **Quick Share (Packet)** при установленном `packet` или Flatpak `io.github.nozwock.Packet` (если не установлен — скрывается, и панель с `height = "content"` аккуратно сжимается по высоте).

**Возможности встроенного кастомайзера:**
- **Color Source:** переключение между **Seed Hex** (встроенный чистый Luau HCT-компилятор для `2021` Jelly / `2025` Expressive / `2026` CMF) и режимом **Wallpaper** (панели берут живую палитру обоев напрямую из `noctalia.getColor()`).
- **Полное применение в Noctalia по кнопке Apply:** записывает `palettes/ChromeOS.json` (с WCAG AA терминальной палитрой), `chromeos-tokens.json` и `chromeos-theme.json`, ставит `theme.shell_mode = "follow"`, снимает закреплённый override темы у закладки активных обоев (сохраняя саму закладку), перезагружает Noctalia, вызывает `templates-apply` (обновляя GTK/Qt/Niri/терминалы) и обновляет все панели плагина.

Панели также можно открывать по IPC (удобно повесить на хоткеи в Niri):

```bash
# Встроенный быстрый кастомайзер (Seed Hex / Wallpaper, схема, Color Spec 2021/2025/2026, Light/Dark/Auto, blur, плотность Shelf)
noctalia msg panel-toggle bergabruh/chromeos-shell:customizer

# ChromeOS Quick Settings Bubble
noctalia msg panel-toggle bergabruh/chromeos-shell:quick-settings

# ChromeOS Notification Center
noctalia msg panel-toggle bergabruh/chromeos-shell:notifications
```

---

## 4. Настройка размытия и скругления в Niri 26.04+

Если вы ставили с флагом `--with-niri`, скрипт уже положил `~/.config/niri/chromeos-blur.kdl` и добавил `include "chromeos-blur.kdl"` в `~/.config/niri/config.kdl`.

Для ручного подключения сгенерируйте файл и подключите его в `~/.config/niri/config.kdl`:

```bash
node engine/src/cli.ts compile presets/authentic-dark.json --out-dir /tmp/chromeos-out
cp /tmp/chromeos-out/chromeos-blur.kdl ~/.config/niri/chromeos-blur.kdl
niri validate -c ~/.config/niri/chromeos-blur.kdl
```

В `~/.config/niri/config.kdl`:

```kdl
include "noctalia.kdl"      // цвета focus-ring / border от шаблона Noctalia
include "chromeos-blur.kdl" // blur (passes 3, offset 3.0), xray false для ^noctalia-, окна 12px
```

> **Почему только `xray false` без `blur true`:** Noctalia v5 сама передаёт в Niri точные регионы размытия через `ext-background-effect` строго по скруглённой геометрии и анимации панелей. Правило с одним `xray false` размывает реальные окна под Shelf, Quick Settings и Launcher, не заставляя Niri блюрить всю высоту layer-surface до отрисовки панели.

---

## 5. Откат и удаление

Полное удаление файлов, установленных `noctalia-chromeos` (с сохранением бэкапа перед удалением и без изменения вашего `config.toml`):

```bash
# Предпросмотр удаления
./scripts/install.sh --uninstall --dry-run

# Удаление
./scripts/install.sh --uninstall
```

Если нужно вернуть предыдущую версию из бэкапа, скопируйте файлы обратно из нужного каталога `~/.local/state/noctalia-chromeos/backups/<timestamp>/` и выполните `noctalia msg config-reload`.

---

## 6. Разработка и проверка

Единая команда проверки запускает все тесты и валидаторы строго внутри `/tmp` (нулевые изменения в `~/.config`):

```bash
./scripts/verify.sh
```

Что проверяется:
1. `bash -n` и права `+x` на всех скриптах в `scripts/`
2. Валидация справочных шаблонов (`templates/noctalia/90-chromeos.toml.tmpl` через `noctalia config validate`, `templates/niri/chromeos-blur.kdl.tmpl` через `niri validate -c`, проверка синтаксиса `templates/gtk-qt/chromeos-overrides.css`)
3. Unit-тесты `engine/` (`node --test`, включая `2021`/`2025`/`2026` CMF и проверку WCAG AA терминала) + компиляция и `noctalia config validate` для каждого пресета из `presets/*.json`
4. `noctalia plugins lint chromeos-shell`
5. `cargo test --manifest-path studio/Cargo.toml` и `cargo check --manifest-path studio/Cargo.toml` (если установлен `cargo`)

Ручные команды CLI-движка:

```bash
node engine/src/cli.ts presets
node engine/src/cli.ts validate presets/authentic-dark.json
node engine/src/cli.ts compile presets/authentic-dark.json --out-dir /tmp/chromeos-build
```

---

## Лицензия

Проект распространяется под лицензией [MIT](LICENSE).
