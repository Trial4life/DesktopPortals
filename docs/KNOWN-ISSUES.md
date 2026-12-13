# Known issues — first public beta

These are observations, not confirmed root causes. They do not prevent normal use on the locally tested setup. Report other configurations via GitHub Issues.

## Intermittent Acrylic brightness flicker when switching portals

- Observed with experimental Composition Acrylic enabled. The toolbar can briefly brighten during a portal switch; restarting DesktopPortals has cleared the symptom. No stable reproduction sequence is known.
- Full portal animations are intentionally retained. The material region and compositor state are plausible factors, not a confirmed root cause.
- Workaround: exit via the tray and restart; ordinary transparency remains available if needed.
- Diagnostics: record Acrylic state, tint, opacity, Windows build, GPU, refresh rate, monitor layout and whether a fresh process reproduces the problem. An optional `--composition-trace` log can help, though tracing may alter timing.

## Top-edge hover after reconnecting a preferred monitor

- Start Windows with the preferred monitor disconnected, so the former secondary display is primary. Launch DesktopPortals, reconnect the preferred monitor and allow the topology to settle. In the reported configuration the toolbar returns to the expected monitor but hovering at its very top edge does not expand the portal until the pointer moves a few pixels down. Restoring the original primary display fixes the observed behavior.
- The monitor identity preference itself is not reported lost. Potential factors include the window hit-test result, DPI/coordinate mapping and Shell window stacking. No cause has been established.
- Workaround: move the pointer slightly inside the toolbar; restore the intended primary display if appropriate. Tray **Refresh** is an additional diagnostic to try, not a verified fix.
- Diagnostics: record which display is primary before/after reconnect, resolution, scaling, relative arrangement, monitor refresh rate, attachment/offset setting, Acrylic state and whether the toolbar is already visible. Use `--monitor-trace` and `--desktop-layer-trace` if needed. Redact device paths and other personal information.

Avoid widening hover hitboxes indiscriminately: covered toolbars must not open over unrelated foreground applications. See [troubleshooting](TROUBLESHOOTING.md).
