# DesktopPortals

**Your desktop, organized.**

A lightweight, filesystem-driven desktop launcher for Windows, written in AutoHotkey v2. Organize shortcuts into expandable portals, accessible from a customizable desktop toolbar.

> **Public beta:** v0.3.0-beta.1 is the first public release. The application has been developed and tested locally; broader Windows, GPU and display-configuration testing is still needed. Back up your data and report reproducible issues.

![DesktopPortals — Acrylic list portal](docs/screenshots/acrylic-list.png)

[**Download the public beta**](../../releases) · [Watch the animated demo](docs/screenshots/drag-and-drop.webp)

<details>
<summary>Grid view, settings and animated demo</summary>

![Grid portal](docs/screenshots/acrylic-grid.png)

<img src="docs/screenshots/settings.png" alt="Appearance settings" width="500">

![Opening, switching and drag and drop](docs/screenshots/drag-and-drop.webp)

</details>

## Features

- Desktop toolbar with expandable categories, grid and list layouts, pagination and configurable dimensions.
- Native Shell icons, custom ICO overrides, DirectWrite text and animated panels.
- Optional experimental Acrylic using a continuous, shadow-free Windows Composition backdrop; adjustable colors, opacity, base tint and corner radius.
- Drag and drop from Explorer, category/item ordering, cross-portal moves, and context menus.
- Desktop-edge reveal, auto-hide, temporary foreground overlay, pinning and configurable global shortcuts.
- Persistent monitor preference, automatic fallback and reconnect detection, descriptive display names.
- Local settings, portable portal folders, configuration export/import and shortcut backup/restore.

## Requirements

- Windows 11 x64 is the primary target. Other Windows versions and mixed-DPI configurations are not release-qualified.
- [AutoHotkey v2 x64](https://www.autohotkey.com/) for the source distribution. Local development used v2.0.31; the minimum supported minor version has not been established by a compatibility matrix.
- A writable local folder. Administrator privileges, Explorer injection and external libraries are not required for normal operation.

## Quick start

Choose a package from [Releases](../../releases) (select the current beta):

| Package | Requirements | Entry point |
| --- | --- | --- |
| `DesktopPortals-v0.3.0-beta.1-ahk.zip` | AutoHotkey v2 x64 installed separately | `DesktopPortals.ahk` |
| `DesktopPortals-v0.3.0-beta.1-win-x64.zip` (if listed) | Windows x64; no separate AutoHotkey installation | `DesktopPortals.exe` |
| Source code (zip) | AutoHotkey v2 x64 | `DesktopPortals.ahk` |

1. Extract the entire archive to a writable folder. Keep `assets/` alongside the entry point; do not run the program inside the ZIP.
2. For the AHK package, install AutoHotkey v2 x64 from its official project. Start the selected entry point. Do not run both editions simultaneously.
3. Click **+ Create your first portal** to create a category. Drag trusted files, folders or shortcuts from Explorer onto the toolbar or an open portal.
4. Hover a category to expand it; click an item to launch it. Right-click for context actions. Open Settings from the tray or context menu.

DesktopPortals starts with an empty `Portals/` directory; it does not ship a developer's personal shortcuts. If Explorer covers the target, begin the drag and invoke the overlay shortcut.

The AHK distribution is provided for users who prefer readable scripts and the official interpreter. The standalone EXE is unsigned and may trigger Windows reputation or antivirus checks. Verify the release checksums and do not disable system protections. See [distribution notes](docs/DISTRIBUTION.md) and [build instructions](docs/BUILD.md).

## Default shortcuts

| Shortcut | Action |
| --- | --- |
| Ctrl+Alt+Space | Toggle foreground overlay |
| Ctrl+Alt+Shift+P | Open Settings |
| Ctrl+Alt+Shift+Space | Show/hide toolbar |

All three global shortcuts can be changed or disabled. Win combinations and the Win tap (`#`) can override Windows shortcuts when assigned. Protected shortcuts and other hooks may prevent interception. Use `LWin` or `RWin` for a passive Hold-to-reveal key; it does not consume the key. The tray menu remains a recovery path.

## Appearance and display

In **Settings → Appearance**, enable **Desktop Acrylic (experimental)** to try the shadow-free Composition material. Acrylic is off by default. Panel opacity and Base tint control the appearance; Reset restores the theme-dependent base (38% Dark, 36% Light). At zero base tint text may be hard to read; at 100% the tint hides the blur. Apply changes with Save. Acrylic depends on Windows transparency support, and normal translucency is available if Composition fails.

In **Settings → Layout**, select the intended monitor and Save. The application remembers the Windows device interface when available, uses the primary display temporarily if it is absent, and attempts to return automatically when it reconnects. Changing the cable port, graphics driver or dock may change the identity. Settings itself opens on the primary display.

## Data, backup and updates

- `Portals/` holds categories, shortcuts, order metadata and managed custom icons. `config/settings.ini` holds preferences. Both are local and excluded from Git.
- To update, exit DesktopPortals from its tray, back up the entire old folder, extract the new release separately, then copy `Portals/` and `config/settings.ini` if present. Do not copy old `src/` files over new ones. If upgrading an old index-only monitor preference, select the intended connected display and Save once.
- Export settings and Export Portals are separate operations. Portal exports are shortcut-oriented, not general file backups. They include order metadata and supported hidden image assets but omit ordinary non-shortcut files. Imported shortcuts may refer to paths or apps unavailable on another computer.
- Deletion of a portal or a real file inside it is a filesystem operation. Confirmed deletion can be permanent when recycling is unavailable. Cancel in Settings does not undo immediate filesystem operations. Keep separate backups of irreplaceable files.
- To uninstall, disable **Start with Windows** in Settings if enabled, exit from the tray, and delete the application folder only after backing up any data you want to keep. Moving the folder may require refreshing the startup shortcut.

## Known limitations and feedback

- Experimental Acrylic is not a pixel-identical implementation of Windows native Acrylic. No shadows are drawn by the Composition backend.
- The desktop layer, focus, hotkeys, mixed DPI, virtual desktops and unusual Shell drag sources need wider validation. An intermittent Acrylic brightness flicker during portal switching has been observed; restarting DesktopPortals has cleared it in local testing. Full animations are retained.
- After starting with the preferred monitor disconnected, reconnecting it while the fallback display remains primary can occasionally make the topmost pixels fail to open a portal on hover. Moving the pointer slightly down into the toolbar or restoring the original primary display has worked locally. See [known issues](docs/KNOWN-ISSUES.md).
- Browser URL text drops and cross-elevation drag/drop are unsupported. Some virtual Shell items may not be accepted.
- No telemetry is implemented. Windows may access local or network shortcut targets; use trusted files. Do not post personal INI files, shortcuts or unredacted diagnostic logs in issues.

Report bugs via [Issues](../../issues) with the version, Windows build, DPI/display configuration, Acrylic state, reproduction steps and expected/actual behavior. See [troubleshooting](docs/TROUBLESHOOTING.md), [architecture](docs/ARCHITECTURE.md) and [test plan](docs/TEST-PLAN.md).

## License

DesktopPortals source code is licensed under the GNU General Public License, version 3 (GPL-3.0-only). See [LICENSE](LICENSE). AutoHotkey is not included in the AHK distribution. The standalone package embeds AutoHotkey and its dependencies; see [third-party notices](THIRD-PARTY-NOTICES.md). Third-party assets retain their own applicable rights and notices.
