# Release distribution

The public beta offers a curated AHK portable package and an optional standalone Windows x64 package. Both are based on the same release tag. GitHub also generates full source ZIP and tarball snapshots. The curated AHK ZIP excludes developer tests and media to keep the runtime download small; full source is in the tagged repository. The AHK package requires an independently installed AutoHotkey v2 x64 runtime. The EXE package does not.

Do not commit binaries, ZIP release assets or personal configuration to the repository. Upload the portable archives and SHA-256 manifest to the GitHub release instead. The EXE requires its accompanying `assets/` folder. Both editions create `Portals/` and `config/settings.ini` in a writable program directory as needed. Do not run both editions at once.

Before uploading an EXE, verify the exact runtime base and licenses, include the original upstream AutoHotkey license and other required notices, and provide corresponding application and runtime source in the same release. See [build instructions](BUILD.md) and [third-party notices](../THIRD-PARTY-NOTICES.md). Test the final extracted package on Windows x64, ideally without an independently installed AutoHotkey; also verify startup registration. An unsigned executable may trigger reputation/antivirus checks. Never advise users to disable their protections.

The maintainer must confirm redistribution rights for the tray ICO, other assets, and demonstration captures. Review all media and Git history for private information before making the repository public.
