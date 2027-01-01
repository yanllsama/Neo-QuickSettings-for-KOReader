<div align="center">
  <img src="assets/neo-quicksettings-logo.svg" width="76" height="76" alt="Neo Quick Settings Logo">
  <h1>Neo Quick Settings</h1>
  <p><em>Fast, customizable Control Center for KOReader — shortcuts, smooth sliders, widgets, live 2D editor, icon packs &amp; Iconify search.</em></p>
  <p>
    <a href="https://github.com/yanllsama/Neo-QuickSettings-for-KOReader/releases/latest">
      <img src="https://img.shields.io/github/v/release/yanllsama/Neo-QuickSettings-for-KOReader?style=flat&label=Release&color=0EA5E9&labelColor=18191B&logo=github&logoColor=white" alt="Release">
    </a>
    <a href="https://github.com/yanllsama/Neo-QuickSettings-for-KOReader/releases">
      <img src="https://img.shields.io/github/downloads/yanllsama/Neo-QuickSettings-for-KOReader/total?style=flat&label=Downloads&color=0EA5E9&labelColor=18191B" alt="Downloads">
    </a>
    <a href="https://github.com/yanllsama/Neo-QuickSettings-for-KOReader/commits/main">
      <img src="https://img.shields.io/github/last-commit/yanllsama/Neo-QuickSettings-for-KOReader?style=flat&label=Updated&color=0EA5E9&labelColor=18191B" alt="Updated">
    </a>
    <a href="LICENSE">
      <img src="https://img.shields.io/github/license/yanllsama/Neo-QuickSettings-for-KOReader?style=flat&label=License&color=0EA5E9&labelColor=18191B" alt="AGPLv3 License">
    </a>
  </p>
  <p>
    <a href="https://github.com/yanllsama/Neo-QuickSettings-for-KOReader/releases/latest"><strong>Download Latest</strong></a>
    &nbsp;&middot;&nbsp;
    <a href="#install">Install</a>
    &nbsp;&middot;&nbsp;
    <a href="#start--usage">Usage</a>
    &nbsp;&middot;&nbsp;
    <a href="#screenshots">Screenshots</a>
    &nbsp;&middot;&nbsp;
    <a href="#features">Features</a>
    &nbsp;&middot;&nbsp;
    <a href="#work-in-progress--troubleshooting">Bug Reports</a>
  </p>
</div>

<p align="center">
  <img src="screenshots/01_hero_overview.png" width="100%" alt="Neo Quick Settings — Modern Control Center built for KOReader">
</p>

| Version | Author | Compatibility | Languages | License |
| :---: | :---: | :---: | :---: | :---: |
| **`v2.00`** | [`yanllsama`](https://github.com/yanllsama) | KOReader (Kobo, Kindle, PocketBook, Android &amp; more) | 13 (`en` `tr` `de` `fr` `es` `it` `pt_BR` `ru` `ar` `ja` `ko` `hi` `zh_CN`) | AGPLv3 |

> [!WARNING]
> **Work in Progress / Active Development:** Neo Quick Settings is still actively being developed and expanded. Because KOReader runs across many different e-reader models, resolutions, and setups, you may occasionally encounter bugs or layout quirks. **Please do not hesitate to report any bugs, crashes, or unexpected behavior** on [GitHub Issues](https://github.com/yanllsama/Neo-QuickSettings-for-KOReader/issues) — every report helps make the plugin better for everyone!

**Neo Quick Settings** (`neo_quicksetting.koplugin`) is a highly customizable, visually rich Control Center plugin for **KOReader**. It puts your favorite shortcuts, ultra-smooth frontlight &amp; warmth sliders, interactive reading widgets, custom menu-captured buttons, live 2D layout editing, and hundreds of icons just a tap away.

* **Live 2D Layout Editor &amp; 8 Interactive Widgets:** Drag, resize (`1x`–`10x` wide, `1x`–`4x` tall), group buttons and widgets on a free 2D grid, undo up to 15 steps, and save into 5–10 named Custom Layout slots.
* **Color Icon Manager, 8 Icon Packs &amp; Iconify Online Search:** Switch between 8 bundled monochrome &amp; color packs (`packs.zip`), search thousands of icons online via Iconify with color/contrast tones, and bulk-delete unwanted icons.
* **Smooth Frontlight, Warmth &amp; Light Presets:** 7 horizontal slider styles, 4 vertical in-grid styles, Single/Dual Light-Warmth switch mode, 8 built-in + 6 custom Light Presets, and automatic Day/Night schedule.
* **Custom Buttons, Favorite Groups &amp; Context Profiles:** Capture any KOReader menu action as a custom button, organize actions into 3 Favorite Group drawer styles, maintain separate layouts for Main Menu vs. Reader, and enjoy live auto-synced translations across 13 languages.

## Install

> **[Download the latest release from GitHub Releases ›](https://github.com/yanllsama/Neo-QuickSettings-for-KOReader/releases/latest)**

1. Unzip **`neo_quicksetting.koplugin.zip`** and copy the **`neo_quicksetting.koplugin`** folder into KOReader's `plugins` directory:
   - **Kindle:** `/mnt/us/koreader/plugins/`
   - **Kobo:** `/mnt/onboard/.adds/koreader/plugins/`
   - **PocketBook:** `/applications/koreader/plugins/`
   - **Android:** `koreader/plugins/` in app storage
2. Restart KOReader. *(Plugin icons are now registered automatically from `neo_quicksetting.koplugin/icons/` — no manual file copying needed.)*

> **Upgrading from an older version:** Replace the `neo_quicksetting.koplugin` folder with the new release (or use **Updates &amp; About → Check for Updates** inside KOReader). All your saved layouts, custom buttons, favorite groups, and settings remain safe in KOReader's `settings/` folder.

> [!TIP]
> **Highly Configurable by Design:** Neo Quick Settings is built to be deeply customizable. Default settings are only a clean starting point — every e-reader has a different screen size, DPI, and workflow, so be sure to explore the settings menu and Live 2D Edit Mode to tailor the buttons, icon pack, sliders, widgets, and layout to your own device!

## Start & Usage

1. Tap the top of the screen to open KOReader's top menu and select the **Neo** tab (or enable **Advanced Settings → Show as default tab when menu opens**).
2. **Footer Shortcut Button:** Enable **Advanced Settings → Show shortcut button** to place a compact settings icon next to the clock. **Tap** it to open Neo Quick Settings options, or **long-press** it to enter **Live 2D Edit Mode**.
3. **Live 2D Edit Mode:** Select any button or widget to move it, resize width/height, group items, `+ Add` hidden items, `- Delete`, `↶ Undo`, and save into named Custom Layout slots.
4. **Custom Buttons (Menu Capture):** Go to **Custom Buttons → Add Custom Button** to capture any KOReader menu or plugin action directly and assign a custom icon and label.
5. **Favorite Groups &amp; Icon Manager:** Group frequently used shortcuts under **Favorite Groups**, and use the visual **Icon Manager** to browse bundled ZIP icon packs or search **Iconify** online.

## Screenshots

<table>
  <tr>
    <td width="50%" valign="top"><a href="screenshots/02_icon_packs.png"><img src="screenshots/02_icon_packs.png" alt="8 Built-in Icon Packs"></a><br><sub><strong>8 Built-in Icon Packs:</strong> Monochrome &amp; color packs bundled in a single <code>packs.zip</code> archive with auto-cleaning cache.</sub></td>
    <td width="50%" valign="top"><a href="screenshots/03_slider_styles.png"><img src="screenshots/03_slider_styles.png" alt="Slider Styles and Vertical Grid Mode"></a><br><sub><strong>Slider Styles:</strong> 7 fluent horizontal slider designs + Vertical in Grid (iOS Capsule) mode.</sub></td>
  </tr>
  <tr>
    <td width="50%" valign="top"><a href="screenshots/04_widgets_and_edit_mode.png"><img src="screenshots/04_widgets_and_edit_mode.png" alt="Interactive Widgets and Live 2D Edit Mode"></a><br><sub><strong>Widgets &amp; Live 2D Editor:</strong> Swipeable Currently Reading, 7-Day Weekly Chart, Book-Only Timer, Last Highlight &amp; 2D Layout Editor.</sub></td>
    <td width="50%" valign="top"><a href="screenshots/05_favorite_group_styles.png"><img src="screenshots/05_favorite_group_styles.png" alt="Favorite Group Drawer Styles"></a><br><sub><strong>Favorite Groups:</strong> 3 overflow-free drawer styles (Expandable Dock, Folder Popover, Tabbed Pill Drawer).</sub></td>
  </tr>
  <tr>
    <td colspan="2" valign="top"><a href="screenshots/06_icon_manager_and_presets.png"><img src="screenshots/06_icon_manager_and_presets.png" alt="Color Icon Manager and Quick Light Presets"></a><br><sub><strong>Color Icon Manager &amp; Quick Light Presets:</strong> Browse ZIP archives &amp; Iconify online, multi-select bulk delete, and 8 built-in + 6 custom light presets.</sub></td>
  </tr>
</table>

## Features

### Quick Actions, Custom Buttons &amp; Profiles
* **25+ Built-in Quick Actions:** Wi-Fi (with live SSID name), Night Mode, Screen Rotation, Sleep, Restart, Exit, Screenshot, SSH Server, LocalSend, FileBrowser+, Search, KOSync, Bluetooth, Reading Streak, OPDS Catalog, Reading Progress, Reading Calendar, Battery Stats, BookFusion, **Focus Mode** (distraction-free reading), **Incognito Mode** (read without logging stats/history), and Settings.
* **Custom Screen Rotation Filter:** Choose which orientations the Rotate button cycles through (*Up, Down, Right, Left* — minimum 2 required) under **Advanced Settings → Screen Orientation**.
* **Custom Buttons &amp; Live Menu Capture:** Create unlimited custom buttons mapped to any KOReader menu item or plugin action, with a safe Draft/Discard editor, custom labels, and custom icons.
* **Dual Context Profiles (*In Main Menu* vs. *In Book*):** Separate button visibility, ordering, and panel layouts for the File Manager and Reader views.
* **Slide-to-Confirm Safety:** Optional slide-to-confirm guard (`SlideConfirmBox`) for Restart and Exit actions.
* **Favorite Groups (3 Drawer Styles):** Organize shortcuts into collapsible folders with *Expandable Dock*, *Folder Popover*, or *Tabbed Pill Drawer* views.
* **SimpleUI Integration &amp; Gesture Manager Actions:** Send favorite shortcuts to SimpleUI and trigger *Open Light Presets* or *Open Edit Mode* from KOReader's Gesture Manager.
* **Rich Button Customization:** Multiple button styles (Borderless, Rounded Card, Outlined, Circle, etc.), icons per row, icon scale levels, label sizes, show/hide labels, and drag/reorder controls.

### Sliders, Light Presets &amp; Auto Schedule
* **Ultra-Smooth Frontlight &amp; Warmth Sliders:** E-ink tuned dragging engine with 7 horizontal styles (*Neo, Progress Bar, Fluid Pill, Outline, Fader, Stepped Bars, Notched Bar*), 3 spacing layouts (*Compact, Normal, Spacious*), and optional Min/Max buttons.
* **Vertical in Grid Sliders (4 Styles):** Place vertical Brightness &amp; Warmth sliders right inside the button grid (*iOS Capsule, Minimal Bar, Segmented Vertical, Classic Vertical Knob*).
* **Single vs. Dual Light-Warmth Mode:** Switch between separate Brightness/Warmth sliders or a compact **Single (Switch &amp; Light Presets)** toggle bar. Warmth controls are automatically hidden on devices without warm light.
* **Quick Light Presets:** 8 curated built-in presets (*Off, Pitch Dark, Night Reading, Cozy Evening, Sunset, Indoor, Daylight, Bright Sun*) + up to **6 custom user presets** (`+ Save Current`, long-press to delete) with live `%` preview.
* **Auto Day/Night Light Schedule:** Automatic time-based frontlight &amp; warmth switching with customizable Day and Night hours.

### Interactive Widgets &amp; Live 2D Edit Mode
* **8 E-Reader Widgets:**
  * **Currently Reading:** Book cover, progress bar, page count, swipe up/down to browse up to 10 recent books, book-open confirmation, and automatic **Physical Page Sync Pro** locked physical page support.
  * **7-Day Weekly Reading Chart:** Visual bar chart of your daily reading minutes over the past 7 days.
  * **Book-Only Reading Timer:** Active only while reading a book, with an on-widget **iOS toggle switch**, Countdown (custom minutes), and Count Up (15 / 30 / 60 min or custom intervals).
  * **Last Highlight:** Displays your latest highlight and jumps straight to KOReader's Bookmarks view when tapped inside a book.
  * **Recent Books, Daily Reading Stats &amp; Streak, Clock &amp; Battery,** and **Quick Light Presets**.
* **Live 2D Panel Edit Mode:** Free 2D grid with directional move, `1x`–`10x` width resize, `1x`–`4x` height resize, multi-item grouping, `+ Add`, `- Delete`, 15-step `↶ Undo`, **5–10 auto-expanding named Custom Layout slots**, long-press to delete any non-Classic style, and **Restore Hidden Styles**.

### Icon Packs, Color Icon Manager &amp; Iconify
* **8 Bundled Icon Packs (`icons/packs.zip`):** *Lucide Clean, Tabler Line, Phosphor Fill, Material Rounded, One UI Line, Solar Color, Color Badges,* and *Fluent Color* packed into a single archive with an auto-cleaning temporary cache.
* **Modern Color Icon Manager:** Adaptive colored interface on color e-ink screens (`Device:hasColorScreen()`) and high-contrast layout on B&amp;W screens, supporting ZIP icon archives (`packs.zip`, `KOReader_Icons.zip`, `Dark_icons.zip`, `E-Reader.zip`).
* **Iconify Online Search:** Search and download thousands of SVG icons directly from [Iconify](https://iconify.design/) with color/contrast tone selection (saved in `icons/iconify/`).
* **Multi-Select Bulk Delete &amp; Restore:** Select and delete multiple icons across folders and archives (or long-press individual icons), with one-tap **Restore Deleted Icons** in settings.

### Backup, Updates &amp; Localization
* **Single-File Backup &amp; Transfer:** Export all layouts, custom buttons, favorite groups, and settings to `settings/neo_quicksetting_backups/` and import on another device (Kobo ↔ Kindle).
* **Built-in GitHub Updater &amp; About:** Check for updates, toggle automatic update checks, update directly from KOReader's menu, and view version/author details.
* **13 Languages (`l10n/*.po`):** English (`en`), Turkish (`tr`), German (`de`), French (`fr`), Spanish (`es`), Italian (`it`), Brazilian Portuguese (`pt_BR`), Russian (`ru`), Arabic (`ar`), Japanese (`ja`), Korean (`ko`), Hindi (`hi`), and Simplified Chinese (`zh_CN`) — automatically follows KOReader's active language in real time.

## Work in Progress & Troubleshooting

> [!NOTE]
> **This plugin is under active development and may contain bugs.** If something crashes, looks misaligned on your screen, or behaves unexpectedly, **please don't hesitate to open an issue** — your feedback is the fastest way to get it fixed!

When opening a [GitHub Issue](https://github.com/yanllsama/Neo-QuickSettings-for-KOReader/issues), please include:
1. Your **device model** (e.g., Kobo Libra Colour, Kindle Paperwhite 12, PocketBook) and **KOReader version**.
2. Your **Neo Quick Settings version** (from *Updates &amp; About → About*).
3. **Steps to reproduce** what happened.
4. A **screenshot** (for visual or layout issues).
5. The relevant traceback/error lines from **`koreader/crash.log`** (if KOReader crashed).

## Notes

* **Tailor It to Your Device:** Because Neo Quick Settings is highly configurable and screen dimensions vary widely across Kobo, Kindle, PocketBook, and Android devices, everyone should adjust columns per row, icon scale, slider style, and panel layout to match their own screen and habits.
* **KOStyle Compatibility:** Automatically syncs theme colors, typography, footer shortcut geometry, and icon styling when `kostyle.koplugin` is active.
* **Physical Page Sync Pro Compatibility:** Automatically reads locked physical page counts (`yanllsama_physical_pages`) in book widgets when available.
* **Devices Without Warm Light:** Warmth slider, warmth indicators, and Single/Dual Light-Warmth switch mode are automatically hidden on devices without warm frontlight.

## Acknowledgements

This project is open-source and built upon the work of the KOReader developer community. Special thanks to:

- **[renandeivison](https://github.com/renandeivison/quicksettings)** — For the UI layout, creative icons, and structural codebase.
- **AnthonyGress** — Original developer of Zenui, which inspired the core menu mechanics.
- **qewer33** — For creating the original quicksettings patch that started it all.
- **[Iconify](https://iconify.design/)** — For the open-source icon sets powering the bundled icon packs and online icon search.

## Contributing

Bug reports, icon packs, translations (`.po` files under `l10n/`), feature suggestions, and pull requests are always welcome via [GitHub Issues](https://github.com/yanllsama/Neo-QuickSettings-for-KOReader/issues) and Pull Requests.

## License

GNU AGPLv3 (see [`LICENSE`](LICENSE)) — the same license as KOReader. Developed by [`yanllsama`](https://github.com/yanllsama).
