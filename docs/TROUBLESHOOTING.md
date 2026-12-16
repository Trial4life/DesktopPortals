# Troubleshooting

Exit the running instance using the tray before starting with a recovery argument. These arguments follow the script path, for example:

```powershell
& "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" .\DesktopPortals.ahk --no-acrylic
```

Adjust the interpreter path to your actual installation.

| Argument | Purpose |
| --- | --- |
| `--no-acrylic` | Disable both backdrop backends |
| `--acrylic-dwm` | Use previous DWM material (native shadow/geometry limitations) |
| `--legacy-text` | Bypass DirectWrite and use GDI+ text |
| `--composition-tint-073` | Restore 50% Dark / 46% Light base tint |
| `--composition-tint-072` | Restore 65% Dark / 58% Light base tint |
| `--composition-host-backdrop` | Use the previous HostBackdrop material instead of Gaussian blur |
| `--composition-trace` | Local Composition diagnostics |
| `--no-composition-aa` | Use the original pixel-centre Composition region and border rendering without geometric clipping |
| `--monitor-trace` | Local monitor identity/topology diagnostics |
| `--desktop-layer-trace` | Local desktop z-order diagnostics |

Trace files are written locally under `%TEMP%` and may have historical version numbers in their filenames. With default Acrylic antialiasing and `--composition-trace`, inspect `DesktopPortals-composition-aa.log` for AA activation or fallback; `--no-composition-aa` uses the original Composition log. Do not benchmark with tracing enabled. Redact device paths, personal file paths, names and identifiers before sharing logs. If a global hotkey cannot be registered, use the tray to open Settings and choose another key. If the preferred display is unavailable, the app uses a fallback; select a new display and Save only if you intend to change the preference.

If startup fails, check that the runtime is AutoHotkey v2 x64 and the source tree and assets were fully extracted. Keep a backup of local settings and portals before attempting a clean-profile test.

For the compiled edition, use the same arguments after its executable path:

```powershell
.\DesktopPortals.exe --composition-trace --monitor-trace --desktop-layer-trace
```

See [known issues](KNOWN-ISSUES.md) for intermittent Acrylic brightness changes and monitor reconnect edge-hover behavior.
