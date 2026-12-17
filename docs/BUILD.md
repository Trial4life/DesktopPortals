# Building DesktopPortals

Build each release from its exact source revision. Do not reuse an executable from an earlier release; compile and test a new executable with the recipe below. Record the runtime/base, compiler and output checksum for each build.

## Source and build recipe

Use the exact committed release source (or its release tag once published). The original source entry point is `DesktopPortals.ahk`; all its Include directives are resolved from the checked-in source tree. No generated sources are required for DesktopPortals itself.

Use the official [Ahk2Exe](https://github.com/AutoHotkey/Ahk2Exe) tool and the official AutoHotkey v2.0.31 x64 base from [the release](https://github.com/AutoHotkey/AutoHotkey/releases/tag/v2.0.31). In the GUI select the entry point, output `DesktopPortals.exe`, and select the x64 v2.0.31 base. If setting the icon, select `assets/tray/desktopportals-tray.ico`. Use no executable packer for new builds. Keep the application `assets/` directory beside the binary. The entry point uses `A_IsCompiled` for startup shortcut creation.

## Native helpers

Both portable editions require `assets/native/GaussianEffect.dll` and `assets/native/UnionGeometry.dll`. These are project-built x64 DLLs with GPL-3.0-only source. Keep them alongside the application; do not assume Ahk2Exe embeds them. The checked-in DLLs are the locally tested helper binaries. To rebuild with Clang and LLD installed and on PATH, run from the repository root:

```powershell
.\src\Native\GaussianEffect\build-helper.cmd
.\src\Native\UnionGeometry\build-union.cmd
```

Record the exact compiler/linker versions and hashes. Rebuilding can change binary bytes (including timestamps); test rebuilt DLLs on Windows before publishing. The native C mock tests verify ABI contracts, not actual Windows Composition rendering. The complete corresponding helper source and build scripts must be available in the release tag. See [distribution](DISTRIBUTION.md).

## Automated regression tests (Windows)

Close DesktopPortals and competing hotkey applications. Use a normal interactive Windows desktop session with AutoHotkey v2 x64 installed. The tests may briefly create native windows or register temporary hotkeys; avoid interacting with the test windows while the runner is active.

Double-click `tests/Run-Tests.cmd` to run all suites. The launcher keeps the console open at the end so you can read the summary, and uses a process-only PowerShell execution policy override. It does not change the machine or user policy. Use only a trusted checkout; organization-enforced Group Policy still takes precedence.

For unattended use, from the repository root:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\tests\Run-Tests.ps1"
```

Use `-AhkPath` for a non-default interpreter location, `-Suite RendererTests` to run a single suite, or `-TimeoutSeconds 300` on a slow machine. The runner discovers all `*Tests.ahk` files in `tests/suites/`, runs them sequentially in isolated processes, captures warnings and error output, and writes per-suite logs and `summary.csv` under the ignored `logs/` directory. It does not dismiss dialogs or simulate input. Timeout or missing/invalid result records count as failures. Exit codes: `0` all suites passed; `1` at least one failure; `2` no failures, but at least one partial/skipped suite. Investigate skipped coverage before release. Individual scripts in `tests/suites/` still show their normal final result dialog; load-time warnings are routed to stdout, so use the runner to capture them reliably.

The runner covers the AHK regression suites, not native C mock compilation or interactive visual QA. Continue to verify acrylic rendering, flicker, corner quality, animation, focus, physical keyboard behavior, monitor reconnect and packaged AHK/EXE startup manually. Do not equate passing automated tests with a complete visual or compatibility certification.

## Historical build verification (beta.1 only)

- Runtime version observed in the executable: AutoHotkey 2.0.31, x64.
- Embedded compiler marker: `v1.1.37.02a2` (this is the marker, not a separately authenticated compiler installation).
- SHA-256 of the maintainer-supplied EXE: `5621da89f59a79e2cac5dace6e4e9916c7b0a7bdd64c11913ce2bf91c103cdf5`.
- The embedded script was extracted statically from the PE RCDATA resource. Its 6,624 non-empty executable/directive lines match the staging source after expanding includes and removing comments/indentation. The EXE was not rebuilt or executed in the packaging environment. The maintainer reports a successful Windows test.
- Confirm the exact original Ahk2Exe installation, unmodified runtime base, icon settings and compression option used before release. This is a reconstruction recipe, not a claim of bit-for-bit reproducible binaries.

## Corresponding source and notices

The standalone package is distributed under GPLv3 for DesktopPortals and applicable terms of its bundled components. For the unmodified official runtime, download `Source code (zip)` from the exact AutoHotkey v2.0.31 release linked above. Preserve that archive and upload it alongside the EXE as `AutoHotkey-v2.0.31-corresponding-source.zip`, with any additional required build files/dependencies or modifications if the base differs from official upstream. Include the upstream unmodified `license.txt` inside the executable ZIP as `licenses/AutoHotkey-license.txt`. Preserve any additional notices required by the actual base and its dependencies. The source archive must be available as long as the corresponding binary is offered. See [third-party notices](../THIRD-PARTY-NOTICES.md).

If the official unmodified runtime and its version are unchanged, the corresponding source archive and original runtime notices from the previous release can be reused. Generate fresh checksums for every new release; do not publish an incomplete binary distribution. See [distribution](DISTRIBUTION.md).
