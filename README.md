# DesktopPortals

DesktopPortals is a desktop launcher for Windows, written in AutoHotkey v2. It groups shortcuts into expandable categories (portals) on a configurable toolbar. Categories and their contents are stored in regular folders on disk.

DesktopPortals v1.1.2 targets Windows 11 x64 and requests asynchronous Windows shortcut execution to reduce UI blocking during launch. Portal views are preloaded at startup to reduce first-open latency. It retains the multi-monitor improvements from v1.1.0 and the shortcut launching compatibility fix from v1.0.1. It has been tested locally; compatibility with other Windows builds, GPUs and display configurations has not been comprehensively established.

## Download

| Package | Requirements | Start with |
| --- | --- | --- |
| [Portable EXE (x64)](https://github.com/Trial4life/DesktopPortals/releases/download/v1.1.2/DesktopPortals-v1.1.2-win-x64.zip) | Windows x64; no separate AutoHotkey installation | `DesktopPortals.exe` |
| [Portable AHK (v2)](https://github.com/Trial4life/DesktopPortals/releases/download/v1.1.2/DesktopPortals-v1.1.2-ahk.zip) | [AutoHotkey v2 x64](https://www.autohotkey.com/) | `DesktopPortals.ahk` |

[Release notes and all downloads](https://github.com/Trial4life/DesktopPortals/releases/tag/v1.1.2) · [SHA-256 checksums](https://github.com/Trial4life/DesktopPortals/releases/download/v1.1.2/SHA256SUMS.txt) · [Other releases](https://github.com/Trial4life/DesktopPortals/releases)

The EXE and native helper DLLs are unsigned and may trigger Windows SmartScreen or antivirus warnings. The AHK package contains readable scripts and uses the separately installed AutoHotkey interpreter. Verify the downloads if needed; do not disable system protections.

![DesktopPortals demo: opening and switching portals, drag and drop](docs/screenshots/drag-and-drop.webp)

<details>
<summary>Additional screenshots: list view, grid view and settings</summary>

![DesktopPortals with Acrylic enabled, list view](docs/screenshots/acrylic-list.png)

![Grid view](docs/screenshots/acrylic-grid.png)

<img src="docs/screenshots/settings.png" alt="Appearance settings" width="500">

</details>

## Features

- Expandable categories with grid and list views, pagination and configurable dimensions.
- Native Windows Shell icons, custom ICO files, and icon import from DLL, EXE and compatible resource libraries via the Windows icon picker. DirectWrite text rendering and panel animations.
- Optional experimental Acrylic backdrop with no shadows or overlapping material surfaces, configurable colors, opacity, base tint, Gaussian blur strength and corner radius.
- Drag and drop from Explorer, reordering and moving items between portals, and context menus.
- Reveal from the screen edge, auto-hide, temporary foreground overlay, portal pinning and configurable global shortcuts.
- Multi-monitor support with physical or numeric monitor matching, automatic fallback and reconnection detection.
- Local configuration, portable shortcut folders, settings import/export and shortcut backup/restore.

## Requirements

- Windows 11 x64 is the primary target. Other Windows versions and mixed-DPI setups have not been comprehensively tested.
- A writable local folder. Normal operation does not require administrator privileges or injection into Explorer. The bundled x64 native helpers must remain in `assets/native/`; no additional runtime installation is needed for them.
- For the AHK edition or running from the repository, install AutoHotkey v2 x64. Development and testing used version 2.0.31; the minimum compatible v2 release has not been established.

## Getting started

1. Extract the entire portable ZIP into a writable folder. Keep `assets/` next to the executable or script. Do not launch it from inside the ZIP.
2. Start `DesktopPortals.exe`, or install AutoHotkey v2 x64 and start `DesktopPortals.ahk`. Run only one edition at a time.
3. Click **+ Create your first portal**. Drag files, folders or shortcuts you trust from Explorer onto the toolbar or an open portal.
4. Hover over a category to open it and click an item to launch it. Right-click for additional actions. Settings is available from the context menu and tray icon.

The `Portals/` directory starts empty. If Explorer covers the toolbar while dragging an item, use the overlay shortcut to bring the launcher to the foreground.

See the [distribution notes](docs/DISTRIBUTION.md) and [build instructions](docs/BUILD.md) for details about the packages.

## Default shortcuts

| Shortcut | Action |
| --- | --- |
| Ctrl+Alt+Space | Toggle foreground overlay |
| Ctrl+Alt+Shift+P | Open Settings |
| Ctrl+Alt+Shift+Space | Show/hide toolbar |

All three global shortcuts can be reassigned or disabled. Assigning Win combinations or the Win key alone (`#`) may override Windows shortcuts. Some protected shortcuts or shortcuts intercepted by other hooks cannot be overridden. Use `LWin` or `RWin` for Hold-to-reveal; this option does not consume the key. Settings can also be opened from the tray if a shortcut is unavailable.

## Appearance and display

In **Settings → Appearance**, enable **Desktop Acrylic (experimental)** to use native Windows Composition rendering with adjustable Gaussian backdrop blur and antialiased rounded corners. Acrylic is off by default. Blur strength controls Gaussian standard deviation (0–50 physical pixels, default 20); zero uses an unblurred backdrop. Panel opacity and Base tint control the appearance; Reset restores the default base tint of 38% in Dark mode and 36% in Light mode. At zero base tint, text can be difficult to read on some backgrounds. At 100% base tint, the blur is no longer visible. Click Save to apply changes. If Composition is unavailable, the launcher can use ordinary translucency instead.

In **Settings → Layout**, select a monitor and click Save. DesktopPortals remembers the monitor's Windows device interface when available. If that monitor is disconnected, the launcher uses the primary display and attempts to return to the selected monitor when it reconnects. A different video port, graphics driver or dock may change the device identifier. Under **Match by**, choose **Monitor number** (instead of the default **Physical monitor**) to follow the selected DesktopPortals monitor number instead, regardless of which physical display occupies it. If that number is unavailable, the primary display is used temporarily; the preferred number is retained. Numbers are enumeration positions and may differ from Windows Settings display identifiers. Settings opens on the toolbar monitor, or on the notification-area monitor when opened from the tray menu.

## Data, backup and updates

- `Portals/` contains categories, shortcuts, ordering metadata and managed custom icons. `config/settings.ini` contains your settings. Both are stored locally and excluded from Git.
- To update, exit DesktopPortals from the tray and back up the old folder. Extract the new release separately, then copy `Portals/` and `config/settings.ini` into it, if present. Do not overwrite the new executable, `src/` or `assets/` directories with old files. When upgrading an older configuration that stores only a monitor index, select the intended monitor and save once while it is connected.
- Export settings and Export Portals are separate operations. Portal exports are intended for shortcuts; they include ordering metadata and supported hidden image assets, but omit ordinary non-shortcut files. Imported shortcuts may point to locations or applications that do not exist on another computer.
- Deleting a portal or a file inside it affects the filesystem. A confirmed deletion may be permanent if the Recycle Bin cannot be used. Cancel in Settings does not undo filesystem operations that have already occurred. Keep separate backups of important files.
- To uninstall, disable **Start with Windows** if enabled, exit from the tray, back up any data you want to retain and delete the application folder. If you move the folder, the startup shortcut may need to be updated.

## Known limitations and feedback

- The experimental Acrylic backdrop differs from native Windows Acrylic and does not draw shadows. The Gaussian renderer introduced in beta.3 resolved the previously observed portal-switch flicker and seams in local testing. Intermittent brightness changes during auto-hide and delayed backdrop refresh after window transitions were observed during development but are not currently reproducible. Wider compatibility testing is needed.
- If the preferred monitor is reconnected after startup while another display remains primary, hovering at the very top of the toolbar may occasionally fail to open a portal. Moving the pointer slightly down into the toolbar or restoring the original primary display has resolved this in local testing.
- Desktop-layer behavior, focus, global shortcuts, mixed DPI, virtual desktops and unusual Shell drag sources need wider testing. Browser URL text drops and drag and drop between processes with different privilege levels are unsupported. Some virtual Shell items may not be accepted.
- The application does not implement telemetry. Windows may access local or network shortcut targets. Do not share personal configuration files, shortcuts or unredacted diagnostic logs when reporting a bug.

See [known issues](docs/KNOWN-ISSUES.md) and [troubleshooting](docs/TROUBLESHOOTING.md). Bug reports are welcome through [GitHub Issues](https://github.com/Trial4life/DesktopPortals/issues). Include the application version, Windows build, monitor and DPI configuration, whether Acrylic is enabled, steps to reproduce the issue, and the expected and actual behavior.

Technical documentation: [Architecture](docs/ARCHITECTURE.md) · [Test plan](docs/TEST-PLAN.md) · [Contributing](CONTRIBUTING.md).

## Development

This is a personal project developed with extensive AI assistance. Virtually all of the code was generated by AI under my direction. My role has been to define the requirements, make design and UI/UX decisions, guide development, and test the application on Windows. The code and the application would benefit from feedback and review by other users and developers.

## License

DesktopPortals source code is licensed under the GNU General Public License, version 3 (GPL-3.0-only). See [LICENSE](LICENSE).

The AHK distribution does not include AutoHotkey. The standalone EXE embeds AutoHotkey and its dependencies. The corresponding runtime source is available in the release assets. See [third-party notices](THIRD-PARTY-NOTICES.md) for applicable rights and license information.
