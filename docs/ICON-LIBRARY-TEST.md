# Icon library import — acceptance tests

Run these checks against the source revision intended for release. Close the running launcher, extract the build into a separate writable folder, and run DesktopPortals.ahk with AutoHotkey v2 x64. If using a copy of existing data, keep the original folder untouched; copy only `Portals/` and `config/settings.ini`. Do not enable startup registration from the disposable test folder unless explicitly testing it.

## User workflow

Right-click a portal item → Change icon… . The native Windows icon picker opens immediately with `%SystemRoot%\System32\shell32.dll`. Select an icon and confirm, or use Browse to choose an ICO, DLL or EXE. Compatible ICL/MUN resources are still supported by the importer; if the native Browse filter does not list them, enter their full path in the icon source field. ICOs are copied byte for byte, and a selected resource group is extracted without resampling. Cancel in the picker leaves the existing icon unchanged. Reset custom icon is unchanged.

The library is opened as data/image resources, not executed. The selected RT_GROUP_ICON is reconstructed as an ICO from all its RT_ICON frames, including PNG and DIB, without rendering a replacement bitmap. Width/height byte zero denotes 256px. No missing resolutions are synthesized. Existing 16 MiB icon limit remains in place. Old 16-bit ICL/NE libraries are not supported. An unsupported/malformed group is rejected instead of flattening to a low-resolution icon. The selected library is not copied into Portals. The imported asset is stored as `.icons/<item name including extension>.ico` exactly like existing custom icons.

## Manual checks

1. Open Change icon… . Verify that the native grid appears immediately with shell32.dll (no preliminary file browser), choose a non-first icon, then reopen and verify that the default source is shell32.dll again. Use Browse to import an ordinary ICO; compare its bytes or SHA-256 with the stored sidecar. Cancel and reset.
2. Select `%SystemRoot%\System32\shell32.dll` and choose several non-first icons. Check the actual chosen icon matches the preview. Repeat for `%SystemRoot%\System32\imageres.dll`. If a system module has no accessible group, try `%SystemRoot%\SystemResources\shell32.dll.mun` or `imageres.dll.mun` directly (if present).
3. Choose an EXE with known icon groups, including the first and later groups when available. Choose an existing PE-based ICL if available. Confirm that the source application is not launched.
4. Check List and Grid layouts, small and large icon sizes, including 100% and elevated DPI if available. Use a library whose original icon contains 256px PNG data and verify the imported file retains that image. Do not assume every system icon contains every size.
5. Choose a file without icons or an invalid/missing source; cancel the picker. Confirm the previous icon, item and shortcut target remain unchanged. The native picker may show its own warning or offer a different source; if so, cancel rather than accept a different icon inadvertently.
6. Import from a disposable copy of a library. Delete the copy, restart, and confirm the icon remains. Rename/move the item between portals, export/import into a separate test folder, and verify the same ICO bytes. Reset should restore the original Shell icon.
7. Check that the modal picker remains visible and the launcher resumes hover/drag behavior after cancel/OK, both with Acrylic off and on, including overlay mode and a secondary monitor if available.

## Automated checks (Windows)

- `tests/suites/IconLibraryTests.ahk`: constructs disposable PE resource fixtures with two groups, the eight original tray ICO frames, and an additional 256px PNG with alpha. It compares all 12-byte directory entry fields and image payload bytes; verifies index/resource ID selection, multiple file extensions, LoadImage at all fixture sizes, failure preservation, and portable rename/transfer/export/import. It modifies only a temporary copy of the interpreter and never executes the fixture.
- `tests/suites/CustomIconTests.ahk`: existing ICO workflow, original shortcut preservation, portability, archive and reset.
- `tests/suites/InteractionTests.ahk`, `tests/suites/ItemDragTests.ahk`, `tests/suites/PortalTransferTests.ahk`: unchanged test assertions, updated include lists.

The positive index mapping follows the Windows resource enumeration order with a Shell count check when available. System-library redirection and unusual resource ordering are Windows compatibility cases that require visual picker validation. If the expected group cannot be resolved, report the exact source path, icon position and error. Do not replace an unsupported group by a rasterized icon just to make the test pass.

## Inspect the saved ICO independently

In PowerShell, replace the path with the actual `.icons` sidecar and run this read-only snippet. Each row represents an original embedded image (0 width or height is 256px). `Bits` is the ICO directory metadata, not necessarily the actual PNG pixel format. Some entries may have the same size with different color depths.

```powershell
$b = [IO.File]::ReadAllBytes('C:\path\to\Portals\Tools\.icons\Example.lnk.ico')
$n = [BitConverter]::ToUInt16($b, 4)
for ($i = 0; $i -lt $n; $i++) {
    $p = 6 + 16 * $i
    $w = if ($b[$p] -eq 0) { 256 } else { $b[$p] }
    $h = if ($b[$p+1] -eq 0) { 256 } else { $b[$p+1] }
    $o = [BitConverter]::ToUInt32($b, $p+12)
    [pscustomobject]@{
        Width = $w; Height = $h
        Bits = [BitConverter]::ToUInt16($b, $p+6)
        Bytes = [BitConverter]::ToUInt32($b, $p+8)
        Format = if ($b[$o] -eq 137 -and $b[$o+1] -eq 80) { 'PNG' } else { 'DIB' }
    }
}
```

The implementation has been reviewed statically. The maintainer reports that the native picker works in local testing; record individual automated test results separately. Native dialogs, resource APIs, Windows decoder behavior and UI regression tests have not been executed by the authoring environment.
