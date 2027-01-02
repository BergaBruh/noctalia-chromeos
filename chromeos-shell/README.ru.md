# ChromeOS Shell

[English](README.md) | **Русский**

Самодостаточный плагин для Noctalia Shell, реализующий элементы рабочего стола **ChromeOS GM3 (Jelly)** на чистом Luau: асимметричный виджет Status Area на полке, компактную панель Quick Settings с автоподстройкой высоты, центр уведомлений со стековыми карточками и встроенный HCT-кастомайзер тем с поддержкой спецификаций **`2021` (Jelly)**, **`2025` (Expressive)** и **`2026` (CMF)** и терминальных палитр WCAG AA.

## Плагин

| Поле | Значение |
| --- | --- |
| ID | `bergabruh/chromeos-shell` |
| Компоненты | Виджет бара: `shelf-status`; панели: `quick-settings`, `notifications`, `customizer`; сервис: `notif-watcher` |

## Установка и использование

Подключите Git-источник репозитория и включите плагин в настройках Noctalia или через CLI:

```sh
noctalia msg plugins source add chromeos git https://github.com/BergaBruh/noctalia-chromeos
noctalia msg plugins enable bergabruh/chromeos-shell
```

Добавьте виджет `bergabruh/chromeos-shell:shelf-status` на любую панель (рекомендуется с `capsule = false`; если объединять с другими виджетами в `capsule_group`, выставите `capsule_thickness = 0.79` и `padding = 3.0` у группы, чтобы внешняя капсула была концентрична 32 px пилюлям). Виджет отображает ChromeOS Status Area:

- **Круглый счётчик уведомлений**: открывает центр уведомлений (`notifications`) и показывает число непрочитанных или режим «Не беспокоить».
- **Пилюля даты**: открывает/закрывает панель календаря Noctalia.
- **Пилюля статуса** (часы, Wi-Fi/Ethernet, Bluetooth, батарея): левый клик открывает Quick Settings (`quick-settings`), правый клик — встроенный кастомайзер тем (`customizer`).

Любую панель также можно открывать по IPC или повесить на горячие клавиши композитора:

```sh
noctalia msg panel-toggle bergabruh/chromeos-shell:quick-settings
noctalia msg panel-toggle bergabruh/chromeos-shell:notifications
noctalia msg panel-toggle bergabruh/chromeos-shell:customizer
```

### Quick Settings (`quick-settings`)

- Клик по левой части плитки с иконкой сразу переключает состояние, клик по текстовой части — открывает соответствующую вкладку Control Center (или Packet, если он установлен).
- Объединяет статусы **Wi-Fi и Ethernet (LAN)** с мгновенной синхронизацией на полке.
- Содержит ползунки **громкости** (PipeWire) и **яркости по каждому монитору** (встроенная подсветка + опциональные неблокирующие DDC/CI-ползунки для внешних дисплеев).
- Автоматически показывает плитку **Quick Share (Packet)**, если обнаружен `packet` или Flatpak `io.github.nozwock.Packet`; если Packet не установлен, ряд скрывается, а панель (`height = "content"`) аккуратно сжимается по высоте.

### Кастомайзер тем (`customizer`)

- Позволяет выбрать готовый пресет или переключить **Color Source** между **Seed Hex** и живыми цветами обоев (**Wallpaper**).
- В режиме **Seed Hex** доступны выбор seed-цвета, Material Color Scheme (`tonal_spot`, `vibrant`, `neutral`, `expressive`, `static`), Color Spec (`2021` Jelly, `2025` Expressive, `2026` CMF) и гармонизация статусных цветов.
- В режиме **Wallpaper** настройки seed-цвета автоматически скрываются, а панели плагина берут актуальную палитру обоев напрямую из `noctalia.getColor()`.
- Кнопка **Apply** компилирует `palettes/ChromeOS.json` (Format 2 с ANSI-цветами терминала WCAG AA `>= 4.5:1`), `chromeos-tokens.json` и `chromeos-theme.json`, выставляет `theme.shell_mode = "follow"` и параметры скругления/рамок/прозрачности панелей, снимает закреплённый override темы у закладки активных обоев (сохраняя саму закладку), перезагружает Noctalia, запускает `templates-apply` и обновляет все панели плагина без изменения раскладки вашего бара.
- Если собран или установлен бинарник `noctalia-chromeos-studio`, в шапке кастомайзера автоматически появляется кнопка **Visual Studio**.

## Настройки

| Ключ | Тип | По умолчанию | Описание |
| --- | --- | --- | --- |
| `show_date_pill` | `bool` | `true` | Показывать парную асимметричную пилюлю даты рядом с пилюлей статуса на горизонтальном баре. |
| `show_media_card` | `bool` | `true` | Показывать карточку активного MPRIS-плеера внутри Quick Settings во время воспроизведения. |
| `show_battery_pill` | `bool` | `true` | Показывать гармонизированную пилюлю заряда батареи в подвале Quick Settings (если есть батарея). |
| `highlight_border` | `bool` | `true` | Рисовать двухслойную рамку ChromeOS (1 px внешний контраст + 1 px внутренний блик) вокруг панелей. |

## IPC

События плагина через `noctalia msg plugin`:

```sh
noctalia msg plugin bergabruh/chromeos-shell:shelf-status all refresh
noctalia msg plugin bergabruh/chromeos-shell:shelf-status all toggle-qs
noctalia msg plugin bergabruh/chromeos-shell:shelf-status all toggle-customizer
noctalia msg plugin bergabruh/chromeos-shell:notifications all refresh
noctalia msg plugin bergabruh/chromeos-shell:customizer all reload
noctalia msg plugin bergabruh/chromeos-shell:notif-watcher all sync
```

## Примечания

- **Без обязательных внешних зависимостей**: весь интерфейс и HCT-компиляция (`~1 мс` на warm-started солвере секущих) работают на чистом Luau с фолбэками на `noctalia msg`.
- **Опциональные CLI-интеграции** (определяются автоматически в `PATH`, при отсутствии мягко пропускаются):
  - `wpctl` — быстрая регулировка громкости PipeWire (фолбэк: `noctalia msg volume-set`).
  - `brightnessctl` — яркость встроенного экрана ноутбука (фолбэк: `/sys/class/backlight` и `noctalia msg brightness-set`).
  - `ddcutil` и `python3` — неблокирующее управление яркостью внешних мониторов по DDC/CI.
  - `nmcli` и `bluetoothctl` — отображение SSID, имени Ethernet-соединения и подключённого Bluetooth-устройства.
  - `busctl` (или фолбэк `dbus-monitor`) в `notif-watcher` — зеркалирование `org.freedesktop.Notifications.Notify` в историю центра уведомлений.
  - `gdbus` и `packet` (или Flatpak `io.github.nozwock.Packet`) — автоматическое отображение плитки Quick Share при установленном Packet.
- **Записываемые файлы**:
  - Каталог данных плагина: `chromeos-theme.json` (черновик), `ddc-displays.json` (кэш DDC/CI-мониторов), `live_notifications.json` (история уведомлений), `notification_state.json`.
  - Каталог конфига Noctalia (только при нажатии **Apply** в `customizer`): `palettes/ChromeOS.json`, `chromeos-tokens.json`, `chromeos-theme.json`.
  - Каталог состояния Noctalia (только при нажатии **Apply** в `customizer`, если у активных обоев в `settings.toml` закреплена тема в `[[wallpaper.favorite]]`): снимает ключи переопределения темы у активной закладки, чтобы применилась глобальная тема.
- **Сетевой доступ**: отсутствует.
