# Third-party notices

DesktopPortals code: GPL-3.0-only (see LICENSE).

## AutoHotkey runtime (standalone EXE only)

The provided Windows x64 executable contains AutoHotkey v2.0.31. The AutoHotkey runtime is copyright Chris Mallett, Steve Gray (Lexikos) and other contributors as identified in the upstream source. Upstream source headers permit GPL version 2 or later; retain all original notices and license terms. The upstream license file also contains the PCRE license and copyright notices. The standalone distribution must include that unmodified license file as `licenses/AutoHotkey-license.txt` and any other notices applicable to the exact runtime build.

- Official release: https://github.com/AutoHotkey/AutoHotkey/releases/tag/v2.0.31
- Tagged source: https://github.com/AutoHotkey/AutoHotkey/tree/v2.0.31
- Upstream license: https://raw.githubusercontent.com/AutoHotkey/AutoHotkey/v2.0.31/license.txt
- Compiler: https://github.com/AutoHotkey/Ahk2Exe

The corresponding DesktopPortals source is the `v0.3.0-beta.2` tag of this repository. For the standalone binary, the same GitHub release must make the corresponding AutoHotkey runtime source available without charge (including any modifications and required build files/dependencies), in addition to the application source. The upstream source link identifies the expected unmodified base; it does not establish that the submitted runtime has no modifications. See `docs/BUILD.md` in the source repository and the release notes.

The separate AHK package does not distribute the runtime. Users obtain AutoHotkey independently from its official project.

## Assets and screenshots

The repository contains Settings navigation artwork and a maintainer-supplied tray icon. See their asset README files. The maintainer must have the rights necessary to redistribute these assets. Third-party marks, wallpaper and application icons visible in demonstration captures remain the property of their respective owners; no endorsement is implied. Their inclusion in screenshots does not relicense those works.
