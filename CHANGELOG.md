# Changelog

All notable changes to public DesktopPortals releases are documented here. Private alpha development predates this changelog.

## [1.1.2]

### Fixed
- Request asynchronous execution of Windows `.lnk` shortcuts to reduce UI blocking and delayed portal closure, especially on the first launch. Preserve the default Shell verb for StartAllBack compatibility. Other file types retain their existing launch behavior.

## [1.1.1]

### Changed
- Preload the first-page views of all portals at startup using the existing in-memory cache, reducing first-open latency, especially on slower storage.
- Preserve on-demand loading for failed preloads and invalidated views. Startup may take longer with large portal collections or slow Shell icon resolution.
- Extend interaction regression coverage for hidden preloaded views, cache reuse and refresh invalidation.

## [1.1.0]

### Added
- Monitor matching by physical monitor (default) or monitor number in Settings → Layout. Number matching follows the selected enumeration position across changing monitor configurations.
- Preserve the preferred monitor or number during temporary disconnection, with automatic primary-monitor fallback and recovery.

### Changed
- Open Settings on the effective toolbar monitor when invoked from the toolbar or global shortcut, and on the notification-area monitor when invoked from the tray.
- Refresh monitor labels and availability dynamically in Settings.
- Extend regression coverage for monitor selection and Settings placement.

Desktop Acrylic remains optional and experimental. Includes the shortcut compatibility fix from v1.0.1.

## [1.0.1]

### Fixed
- Launch Windows `.lnk` shortcuts using the default Shell verb instead of explicitly requesting `open`, preventing unintended removal of pinned Start menu items on the tested StartAllBack configuration. Other file types retain their existing launch behavior.
- Add an automated shortcut-launch regression test.

## [1.0.0] — First stable release

- Promote the beta.3 feature set to the first stable release following local regression testing and everyday use.
- Update release documentation and version metadata. No functional changes to the launcher or native rendering helpers.
- Desktop Acrylic remains optional and experimental; documented compatibility limitations remain applicable.

## [0.3.0-beta.3]

### Added
- Configurable Gaussian blur strength (0–50 physical pixels, default 20) for Composition Acrylic. Zero uses the unblurred backdrop.
- Optional Animate portal closing checkbox in Behavior (enabled by default). Turning it off keeps opening animations and toolbar visibility motion unchanged, but closes individual portals immediately, including when switching tabs.

### Changed
- Use a single shared Gaussian backdrop and tint with a unified antialiased geometric clip. Keep HostBackdrop as an explicit recovery mode and initialization fallback.
- Antialiased Acrylic corners using Composition geometric clips and conservative window regions. Preserve the shared material, with pixel-centre region fallback if geometric clipping is unavailable or foreground bounds overlap. Non-Acrylic rendering is unchanged.
- Restored the default corner radius to 7 logical pixels. Reduced the selectable range to 0–20 logical pixels; previously saved values above 20 are clamped on load. List panels also cap their effective radius according to the row height, without changing the saved preference.

### Fixed
- Resolve portal-switch brightness flicker and material seams in local visual testing with the new Gaussian renderer. Intermittent backdrop refresh and auto-hide brightness changes remain under observation.
- Prevent the monitor-sized Composition backdrop from being classified as a fullscreen window by the Windows Shell, avoiding unintended activation of Do not disturb during reveal.
- Animate outgoing and incoming portals concurrently on compatible non-overlapping panel switches, with no delay before the new panel opens. Keep immediate replacement for overlapping bounds, opposite edges and legacy Acrylic helpers to preserve material and input behavior.
- Animate the panel-only collapse after the configured hover close delay, keeping the toolbar visible. Returning to the closing panel or its tab reverses the slide; zero-duration animations remain immediate.
- Temporarily raise the toolbar and opened portals during intentional desktop mouse interaction without activating the launcher. Recover a toolbar obscured by Show Desktop on desktop hover and restore normal desktop Z-order when interaction ends. Explicit overlay hotkeys keep their existing behavior.
- Keep List item highlights symmetric and safely inside the panel silhouette. Preserve the original 5-logical-pixel highlight radius at the 7-pixel default, adapt highlights at larger radii, and keep the effective panel radius consistent across different item counts.
- Corrected border strokes at Acrylic panel seams to avoid a one-pixel discontinuity.
- Prevent accidental hold-to-reveal activation while typing with the pointer parked in the reveal zone. Require at least 3 DPI-scaled logical pixels of mouse movement while the reveal key is held. Stationary key presses no longer keep the toolbar awake.

## [0.3.0-beta.2]

### Added
- Native Windows icon picker opens directly with the system shell32.dll icon grid. Browse to choose a custom ICO or compatible icon library (DLL, EXE, PE-based ICL and MUN).
- Lossless import of the selected icon group as a portable ICO, retaining all original image sizes, color depths and PNG/DIB payloads. Existing ICO files are still copied unchanged.
- Icon library regression test and manual acceptance guide.

### Changed
- Default corner radius increased from 7 to 8 logical pixels for a more rounded appearance at 100% scaling. Explicitly saved values and the rendering geometry are unchanged.
- Acrylic backend, animations, monitor handling and configuration format are unchanged.

## [0.3.0-beta.1] — First public beta

### Features
- Filesystem-driven categories, animated desktop toolbar and expandable grid/list portals.
- DirectWrite text, Shell icons and portable custom icon overrides.
- Optional continuous shadow-free Composition Acrylic with configurable base tint and panel opacity.
- Drag and drop, item/category ordering, context menus and portal pinning.
- Customizable hotkeys, overlay, desktop-edge reveal, auto-hide and startup registration.
- Monitor identity persistence, friendly display names and dynamic reconnect fallback.
- Six-page settings dialog, local configuration and shortcut archive import/export.

### Release notes
- First public source snapshot; no functional changes from the locally accepted alpha baseline.
- Acrylic is experimental and disabled by default; broad compatibility and regression testing remain beta goals.
- See README and the test plan for limitations and reporting instructions.

- Pre-publication test maintenance: corrected the launch-hide expectation, native rounded-region crop test, renderer dependency and virtual Shell fixture. No launcher behavior changes.

- Public screenshots, animated demo, portable packaging and build documentation.
- Known intermittent Acrylic flicker and reconnect edge-hover behavior documented; no functional code changes.
