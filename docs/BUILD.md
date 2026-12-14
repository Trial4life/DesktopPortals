# Building DesktopPortals

Build each release from its exact source revision. Do not reuse the beta.1 executable for beta.2; compile and test a new executable with the recipe below. Record the runtime/base, compiler and output checksum for each build.

## Source and build recipe

Use the source at the release tag. The original source entry point is `DesktopPortals.ahk`; all its Include directives are resolved from the checked-in source tree. No generated sources are required for DesktopPortals itself.

Use the official [Ahk2Exe](https://github.com/AutoHotkey/Ahk2Exe) tool and the official AutoHotkey v2.0.31 x64 base from [the release](https://github.com/AutoHotkey/AutoHotkey/releases/tag/v2.0.31). In the GUI select the entry point, output `DesktopPortals.exe`, and select the x64 v2.0.31 base. If setting the icon, select `assets/tray/desktopportals-tray.ico`. Use no executable packer for new builds. Keep the application `assets/` directory beside the binary. The entry point uses `A_IsCompiled` for startup shortcut creation.

## Historical build verification (beta.1 only)

- Runtime version observed in the executable: AutoHotkey 2.0.31, x64.
- Embedded compiler marker: `v1.1.37.02a2` (this is the marker, not a separately authenticated compiler installation).
- SHA-256 of the maintainer-supplied EXE: `5621da89f59a79e2cac5dace6e4e9916c7b0a7bdd64c11913ce2bf91c103cdf5`.
- The embedded script was extracted statically from the PE RCDATA resource. Its 6,624 non-empty executable/directive lines match the staging source after expanding includes and removing comments/indentation. The EXE was not rebuilt or executed in the packaging environment. The maintainer reports a successful Windows test.
- Confirm the exact original Ahk2Exe installation, unmodified runtime base, icon settings and compression option used before release. This is a reconstruction recipe, not a claim of bit-for-bit reproducible binaries.

## Corresponding source and notices

The standalone package is distributed under GPLv3 for DesktopPortals and applicable terms of its bundled components. For the unmodified official runtime, download `Source code (zip)` from the exact AutoHotkey v2.0.31 release linked above. Preserve that archive and upload it alongside the EXE as `AutoHotkey-v2.0.31-corresponding-source.zip`, with any additional required build files/dependencies or modifications if the base differs from official upstream. Include the upstream unmodified `license.txt` inside the executable ZIP as `licenses/AutoHotkey-license.txt`. Preserve any additional notices required by the actual base and its dependencies. The source archive must be available as long as the corresponding binary is offered. See [third-party notices](../THIRD-PARTY-NOTICES.md).

If the official unmodified runtime and its version are unchanged, the corresponding source archive and original runtime notices from the previous release can be reused. Generate fresh checksums for every new release; do not publish an incomplete binary distribution. See [distribution](DISTRIBUTION.md).
