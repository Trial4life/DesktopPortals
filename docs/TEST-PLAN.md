# Release acceptance plan

This is a test procedure, not a statement that all tests have passed. The baseline was accepted by its maintainer on a local Windows configuration (AHK 2.0.31 x64, Windows build 26300 in lab logs). The authoring environment cannot execute Windows/AHK GUI tests. Record results with the exact source tag/commit, Windows build, runtime, monitors, scaling, and GPU. Use a disposable working directory and trusted test shortcuts; never point tests at a real portal archive. Exit the normal launcher first to avoid hotkey and window conflicts.

## Automated and interactive scripts

Double-click `tests/Run-Tests.cmd` to run the following suites sequentially in isolated processes, or use `tests/Run-Tests.ps1` for unattended execution (see [building](BUILD.md)). Individual AHK scripts can still be run separately. Tests use native GUI/COM objects and need an interactive Windows session; an automated pass is not a substitute for manual visual validation.

- `tests/suites/AcrylicTests.ahk`
- `tests/suites/CompositionTests.ahk`
- `tests/suites/CompositionAATests.ahk`
- `tests/suites/ConfigurationTests.ahk`
- `tests/suites/CustomIconTests.ahk`
- `tests/suites/IconLibraryTests.ahk` (beta.2)
- `tests/suites/DirectWriteTests.ahk`
- `tests/suites/HotkeyTests.ahk`
- `tests/suites/InteractionTests.ahk`
- `tests/suites/ItemDragTests.ahk`
- `tests/suites/MonitorIdentityTests.ahk`
- `tests/suites/PortalArchiveTests.ahk`
- `tests/suites/PortalOrderTests.ahk`
- `tests/suites/PortalTransferTests.ahk`
- `tests/suites/RendererTests.ahk`
- `tests/suites/RepositoryTests.ahk`
- `tests/suites/RevealTests.ahk`
- `tests/suites/SettingsLayoutTests.ahk`
- `tests/suites/ShellDropTests.ahk`
- `tests/suites/StartupShortcutTests.ahk`
- `tests/suites/StartupTests.ahk`

## Manual acceptance gates

| Area | Check |
| --- | --- |
| Clean launch | Empty writable folder, first portal creation, tray icon; no parse/runtime dialog. Verify assets and restart. |
| Desktop state | Normal windows occlude the bar, explicit overlay raises it; Esc/outside click/launch demotes overlay. With a normal app still open and desktop exposed at the reveal point, mouse-reveal a hidden toolbar; bar, panel and Acrylic must stay above ordinary windows without changing keyboard focus. Also open a portal from an already visible desktop toolbar; verify it is raised. Switch portals, move away, click outside, Alt+Tab, launch an item, hide/reveal again and verify normal desktop Z-order returns. Repeat with hover/click, auto-hide, pin, animations on/off, both material modes, Win+D/taskbar Show Desktop and Win+M. Verify pre-existing topmost apps remain above passive reveal in the ordinary desktop arrangement. After taskbar Show Desktop and Win+D, test a hidden toolbar and a logically visible but occluded toolbar. For failures launch with `--desktop-layer-trace` and capture `%TEMP%\DesktopPortals-desktop-reveal-r2.log`. |
| Visibility | Attached/floating, hover/click/hotkey-only reveal, idle/after-launch hide, pin, hold-to-reveal, reverse/repeated transitions. |
| Portal switches | Small→large, large→small, equal height, cold and cached openings; animation must run fully. Watch for intermittent Acrylic brightness flicker, do not disable animation to hide it. |
| Parallel portal switch | Switch between adjacent List/Grid tabs with non-overlapping panel bounds. The outgoing panel retracts as the new one opens; neither waits for the other. Rapidly return to the outgoing tab and switch across three tabs. Verify no stranded panel, no extra tint or seam, correct border across skipped tabs, and no interaction with the departing panel. Repeat with Acrylic on/off, border, zero duration, pin, drag, refresh and auto-hide. Overlapping bounds, opposite edges and legacy material retain immediate replacement. |
| Panel-only close | Leave an unpinned panel and toolbar; after Close delay the panel retracts toward its joined edge, while the bar stays visible. Repeat above/below, attached/floating, Grid/List, Acrylic on/off (including border), zero/normal/long animation durations. Re-enter the closing panel or its tab, switch to another tab mid-close, pin, refresh, trigger auto-hide and check that native hit regions and the temporary desktop Z-order recover correctly. |
| Closing animation preference | In Behavior, verify Animate portal closing defaults to on (also for older INIs). Disable it: after Close delay a single panel closes immediately; switching closes the outgoing panel immediately while the incoming panel still slides open. Whole-toolbar hide/reveal animations and configured delays remain unchanged. Save, restart, export/import, reset and enable the checkbox again. Check both material modes and zero/normal duration. |
| Acrylic | OFF/ON, theme/custom colors, panel opacity and base tint 0/38/50/100, reset, no shadow/seam, anchored top corners, floating corners. Verify actual blur over text/photo and contrast. Check AA at radii 0/7/8/15/20, border terminal pixels, settings refresh, cross-process click-through and animated portal switches. Compare with `--no-composition-aa`; test fallback and Legacy separately. |
| Click-through | In a separate process click/select text/scroll in empty areas and closed-panel area. Verify foreground click, hover, and OLE still work; no full-monitor invisible blocker. |
| Layout | Grid/List, vertical/horizontal, incomplete rows, pagination, radius extremes, larger panels and screen bounds. |
| Settings | Primary display, 1366x768 and 1080p at 100%, 125/150% when available, 4K content cap. Vertical-only resize, six pages, native scrollbar only when needed, smooth repaint, labels/controls alignment. Repeat open/close; Save/Cancel and failed init cleanup. |
| Displays | Two displays, preferred unplug/replug at runtime and across restart, numbering changes, unrelated Save while offline, friendly labels, fallback; monitor change during drag deferred. |
| Input | Default and custom hotkeys, duplicate/invalid rollback, Win chords and Win tap, Start masking/recovery, LWin/RWin hold, other AHK scripts. |
| Files | Create/rename/delete test portals with confirmation, Explorer/OLE drop, reordering and cross-portal move, icon override, broken links, duplicate names, no source modification on external drop. |
| Persistence | Save/cancel, restart, schema migration, settings export/import, portal backup/merge and no overwrite; invalid/unsafe archives fail safely. |
| Startup | Enable/disable Startup link, reboot/login, exit, clean uninstall. Test compiled build independently if distributed. |
| Compatibility | Different Windows 11 builds/GPU/drivers, mixed DPI, scaling, virtual desktops, Explorer restart, high-refresh and 4K. Record untested combinations. |
| Resource use | Repeated open/close, portal switches, rebuilds and display changes; monitor handles, memory, CPU and animation quality over time. |

## Asynchronous shortcut launch (v1.1.2)

- After restarting DesktopPortals, and after a cold Windows boot, launch a shortcut with Hide after launch on and off. Verify prompt portal closure, smooth animation and correct target activation; repeat with pinned portals and Acrylic on/off.
- Verify shortcut arguments and working directories, immediate launch error handling, and no duplicate launches. Repeat the StartAllBack compatibility checks below and verify non-shortcut launches remain unchanged.
- Run all 21 suites and smoke-test both extracted portable editions.

## Startup portal preload (v1.1.1)

- Start with an empty collection and with multiple populated portals, including a large collection. Verify the toolbar starts normally and no portal opens or highlights itself during preparation.
- Compare startup and first-open responsiveness with v1.1.0, preferably after a cold Windows boot on slower storage. Repeat with Acrylic on and off, Grid/List layouts and paginated portals.
- Refresh, edit portal contents, change settings and monitor topology; verify subsequent openings show current contents and correct geometry.
- Monitor memory and GDI/USER handles across repeated refreshes and rebuilds. Run all 21 suites, including InteractionTests, and smoke-test both extracted portable editions.

## Monitor matching and Settings placement (v1.1.0)

- Verify physical matching remains the default for existing configurations.
- Select Monitor number, save and restart; change the connected monitors and verify the selected ordinal is followed.
- Disconnect the preferred monitor or make the ordinal unavailable; verify primary fallback without overwriting the preference, then reconnect.
- Verify monitor labels refresh in Settings and test different DPI and work areas.
- Open Settings from the toolbar, global shortcut and tray on different monitors; verify the destination follows the invoking UI and that an already open window retains its position.

## Shortcut launch compatibility (v1.0.1)

- On a system with StartAllBack, launch a pinned application through a portal `.lnk` and verify that the application opens and remains pinned. Repeat with a manually created shortcut and another application.
- Repeat on a system without the observed incompatibility. Verify `.url`, documents, folders and direct EXE launches remain unchanged.
- Run all 21 regression suites and smoke-test both extracted portable editions.

## Release record

Keep an actual record of pass/fail/not tested. For a stable release, known non-blocking issues may be documented; startup crashes, data loss, mouse blocking, broken persistence or repeatable significant regressions should block publication. Run source and any compiled distribution from a clean extracted package. Publish only tested artifacts from the same commit as the release tag.

## Historical targeted regression checks before beta.1 publication

The initial staging package was tested by the maintainer: 15 of 19 scripts passed; four reported failures or warnings. The revised tests below still require Windows execution. The application source is unchanged.

| Test | Revised coverage |
| --- | --- |
| InteractionTests | Overlay stays topmost during launch-hide reverse slide; panel then toolbar hide, with pin recovery. |
| AcrylicTests | Legacy rounded-region crop matches the native full silhouette, while square crop retains exact half-open pixel boundaries. Composition geometry remains separately covered by CompositionTests. |
| RendererTests | Explicit ContrastPolicy include; original rendering and geometry assertions unchanged. |
| ShellDropTests | Resolve a real virtual item with the Known Folder API, then the shell alias if needed. If AppsFolder is unavailable, use ComputerFolder and explicitly report the AppsFolder case as SKIP; do not skip link creation or import assertions. |

Run the four revised scripts with no recovery flags and the normal launcher exited. Record PASS/FAIL/SKIP, including the complete ShellDropTests message and HRESULT if applicable. A conditional SKIP is not evidence that the skipped namespace works. Repeat all 19 scripts against the final release candidate if practical, and perform an interactive Shell drop from the Start menu/Explorer where supported.

## Historical beta.2 icon-library checks

Run `IconLibraryTests.ahk` and `CustomIconTests.ahk` before publishing beta.2. The maintainer reports successful manual use of the native picker; automated results are recorded separately. See [the targeted test guide](ICON-LIBRARY-TEST.md) for native picker, multiresolution, cancellation, system MUN, and portability checks. The new suite was prepared but has not been executed on Windows in the authoring environment.
