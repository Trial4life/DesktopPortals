# Known issues — v1.1.2

These are observations, not confirmed root causes. They do not prevent normal use on the locally tested setup. Report other configurations via GitHub Issues.

## Shortcut launch responsiveness

- Windows may ignore the asynchronous execution request for `.lnk` shortcuts. Slow Shell handlers can still block the UI; application startup time is controlled by Windows and the target application.
- Errors occurring after Windows accepts an asynchronous request may not be reported directly by DesktopPortals.

## Startup preparation

- All portal first-page views are prepared synchronously at startup. Large collections, slow storage or unavailable network targets may increase startup time; there is no fixed time or portal-count limit. Failed preloads can be retried on demand.

## Acrylic backdrop refresh and brightness transitions

- The original portal-switch flicker and material seams were resolved in local beta.3 testing with Gaussian blur and unified geometric antialiasing. Broader compatibility is not yet established.
- Intermittent darkening shortly before auto-hide and delayed backdrop refresh after window minimization were observed during development. Neither was reproduced in the last local test session; root causes are not confirmed.
- Normal changes in sampled background as the desktop stacking order changes are expected. Abrupt stale or incorrect material is worth reporting.
- Record Windows build, GPU, monitor layout, Acrylic settings, reveal mode and exact steps. A restart may help. `--composition-trace` and `--desktop-layer-trace` can aid diagnosis but may affect timing. Redact personal information before sharing logs.

## Top-edge hover after reconnecting a preferred monitor

- Start Windows with the preferred monitor disconnected, so the former secondary display is primary. Launch DesktopPortals, reconnect the preferred monitor and allow the topology to settle. In the reported configuration the toolbar returns to the expected monitor but hovering at its very top edge does not expand the portal until the pointer moves a few pixels down. Restoring the original primary display fixes the observed behavior.
- The monitor identity preference itself is not reported lost. Potential factors include the window hit-test result, DPI/coordinate mapping and Shell window stacking. No cause has been established.
- Workaround: move the pointer slightly inside the toolbar; restore the intended primary display if appropriate. Tray **Refresh** is an additional diagnostic to try, not a verified fix.
- Diagnostics: record which display is primary before/after reconnect, resolution, scaling, relative arrangement, monitor refresh rate, attachment/offset setting, Acrylic state and whether the toolbar is already visible. Use `--monitor-trace` and `--desktop-layer-trace` if needed. Redact device paths and other personal information.

Avoid widening hover hitboxes indiscriminately: covered toolbars must not open over unrelated foreground applications. See [troubleshooting](TROUBLESHOOTING.md).
