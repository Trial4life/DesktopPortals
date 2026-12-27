# Architecture

DesktopPortals is a local, AutoHotkey v2 x64 application. The Windows Shell resolves and launches items; the app does not replace or inject into Explorer. Keep native integration separate from filesystem, rendering, configuration and UI responsibilities. On x64, shortcut launches request asynchronous dispatch through `ShellExecuteExW` with `SEE_MASK_ASYNCOK` and a NULL verb. Windows may still execute synchronously; other items retain the existing `ShellExecuteW` path. The original shortcut is passed to the Shell without resolving its target manually.

| Module | Responsibility |
| --- | --- |
| `DesktopPortals.ahk`, `src/Core/AppInfo.ahk` | Entry point, includes, x64 guard, application version |
| `src/Core/Application.ahk` | Lifecycle, state, portal cache, timers, transitions, input and rebuild |
| `src/Services/PortalRepository.ahk`, `PortalArchive.ahk` | Portal folders, shortcut editing/order, safe archive import/export |
| `src/Services/SettingsStore.ahk`, `ContrastPolicy.ahk` | INI schema 20, defaults/migration, palette and contrast |
| `src/Services/MonitorIdentity.ahk` | Preferred device interface, resolution, topology and display descriptions |
| `src/Services/HotkeyManager.ahk`, `StartupShortcut.ahk`, `IconProvider.ahk` | Global key registration, per-user Startup link, Shell icons |
| `src/Services/IconLibrary.ahk` | On-demand native icon selection and lossless resource-group-to-ICO import; no renderer or schema changes |
| `src/Platform/DesktopLayer.ahk`, `RevealGesture.ahk` | Desktop/overlay z-order, reveal state |
| `src/Platform/ShellDropData.ahk`, `ShellDropTarget.ahk` | Native OLE data and drop target |
| `src/Platform/LayeredCanvas.ahk`, `DirectWriteText.ahk` | Layered foregrounds and text |
| `src/Platform/CompositionBackdrop.ahk`, `AcrylicBackdrop.ahk` | Shared material and explicit Legacy recovery |
| `src/UI/ToolbarView.ahk`, `PortalView.ahk`, `PortalLayout.ahk`, `ItemDragPreview.ahk` | Geometry, rendering, animation and drag preview |
| `src/UI/SettingsView.ahk`, `src/UI/Settings/` | Draft state, six pages, navigation, layout, scrolling and lifecycle |

## Material and input

Acrylic is opt-in. Composition uses a persistent monitor-sized HWND clipped to the union of visible geometry with SetWindowRgn. The default material uses a BackdropBrush and Gaussian effect (or raw BackdropBrush at blur strength zero), one material sprite and one shared tint sprite. A Direct2D union of the cropped rounded shapes forms one root geometric clip, with a conservative scanline region for hit testing. Separate layered foreground HWNDs retain text, icons, hover, OLE and input. The original HostBackdrop path remains a recovery mode and initialization fallback with paired geometric clips. Pixel-center scanlines remain the fallback when geometric clipping fails or foreground bounds overlap, and can be requested with `--no-composition-aa`. The native helpers in `assets/native/` have corresponding source under `src/Native/`. Do not remove the region: visually transparent areas otherwise risk intercepting cross-process mouse input. No custom shadow renderer is included. Composition failure falls back to ordinary translucency; Legacy is explicit. Tint and panel opacity are distinct: `T = b + (100-b)*(p/100)^2`, with base defaults 38 Dark / 36 Light; -1 is the automatic setting. DirectWrite and icon opacity remain independent of tint.

## Lifecycle and displays

Desktop, overlay and hidden/idle states coordinate the toolbar and visible panel. Retain the full portal-opening animation on switches; do not inherit panel height to skip transitions. The two-second watcher resolves monitor topology and waits for two stable snapshots; rebuild defers during sensitive interactions. `Layout.MonitorDeviceId` is the preferred Windows interface, not a serial number. `MonitorIndex` is a compatibility fallback, not the physical identity. With optional `Layout.FollowMonitorNumber=1`, resolution and Settings drafts use the ordinal instead of the device interface. The Settings watcher refreshes number-mode labels without changing the draft ordinal. Missing preferred monitors must not overwrite the saved preference.

## Startup portal cache

After the initial toolbar build, `Application.PreloadStartup()` prepares hidden first-page portal views through `EnsurePanel()` before interaction timers start. All portals are attempted without a fixed count or time limit. Views and repository signatures use the existing in-memory cache; failures are isolated per portal and on-demand opening remains available. Refresh and rebuild invalidate cached views through the existing lifecycle. Startup preparation does not count as user idle time. No persistent icon cache or new settings are introduced.

## Settings and persistence

Settings uses a fixed logical width and vertical resizing, capped to the destination monitor work area (toolbar monitor, or notification-area monitor for tray invocation), 880/1080 of screen height and content height. Native controls and hidden-page presentation prevent repaint artifacts. The scrollbar is shown only when required. Settings draft changes are transactional except explicit filesystem actions. Keep schema 20 and optional `Appearance.AcrylicTint`, `Appearance.AcrylicBlur` and `Layout.MonitorDeviceId` backward-compatible. Orders are stored in `.desktopportals-order.txt` at portal root/category level. Preserve dot-prefixed resource folders and actual shortcut targets on archive operations.

## Custom icon libraries

`IconLibrary` opens the native Windows picker with shell32.dll as its initial source and reads the selected RT_GROUP_ICON and RT_ICON resources from a data/image mapping. The complete group is repackaged as a standard ICO, with the original payloads copied without re-encoding. Existing ICO files retain the direct-copy workflow. The existing repository validates and atomically installs the ICO sidecar in `.icons/`; the input library is not needed at runtime. Temporary files and resource handles are released. On modern Windows, a matching SystemResources MUN file can be used when the system DLL cannot resolve the group. The positive-index mapping and system resource fallback require real Windows validation.

## Development guidelines

Keep fixes small and scoped. Preserve user data; verify ownership/lifecycle of HWNDs, timers, COM/GDI handles and callbacks, including failure paths. Run targeted tests plus the acceptance matrix on real Windows before claiming visual/input fixes. Do not treat successful HRESULTs or static geometry checks as evidence of actual rendering. Avoid introducing global hooks or new dependencies without a concrete need.
