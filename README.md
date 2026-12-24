# EPS Viewer

A free macOS viewer for PostScript and Encapsulated PostScript (EPS), which macOS
stopped supporting in Sonoma. It includes:

- **EPS Viewer.app**: opens `.eps` and `.ps` files, shows their header information
  (title, creator, date, bounding box), and exports them to PDF.
- **Quick Look preview and thumbnail extensions**: space-bar previews and Finder icons
  for EPS and PostScript.
- **Finder Quick Actions**: *Convert to PDF* (writes a PDF next to each original) and
  *Repair* (sets the classic Mac `EPSF` type code on old files that macOS reads as text).

The user guide, including setup and troubleshooting, is
[docs/USER.md](docs/USER.md). The app shows the same file under Help > EPS Viewer Help.

Rendering is done by [Ghostscript](https://ghostscript.com), built into the app, so
nothing else needs installing.

### Classic Mac files

File > Open checks a file's contents, not just its name, so it accepts classic Mac
files that have no extension. Double-clicking and Quick Look go by what macOS knows
about a file: its extension, or its old Mac type code (`EPSF`). The Repair Quick
Action sets that type code on old EPS files that macOS takes for text.

## Why

I have kept various files for decades as I upgrade my computers. Recently, I noticed that
I couldn't read some of them anymore, which was a little sad. This project is one of
several I had Claude write for me to fix this.

## Installing

1. Download **EPS-Viewer-<version>.zip** from the
   [latest release](https://github.com/dwilliams-github/epsviewer/releases/latest)
   (under Assets). Safari unzips it; otherwise double-click it in Downloads.
2. Drag **EPS Viewer** into your **Applications** folder.
3. Open it. The first time, macOS asks whether to open an app downloaded from the
   internet: click Open. (The app is signed and notarized by Apple.)

Requires macOS 14 or later, on Apple silicon or Intel. Then, once:

- To open EPS and PostScript files with a double-click, choose
  EPS Viewer > Make Default Viewer for EPS & PostScript.
- To convert or repair files from Finder, turn on the Quick Actions: right-click any
  file, choose Quick Actions > Customize…, and tick Convert to PDF and Repair.

The [user guide](docs/USER.md), also under Help > EPS Viewer Help, covers the rest.

## Building

Requirements: Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`), and Rosetta (for the Intel half of the Ghostscript build).

```sh
make                 # build Ghostscript once (~2 min), generate the project, build Debug
make SIGN=adhoc      # same, without a developer certificate (this Mac only)
make register        # register the Quick Look extensions and Quick Actions from the build folder
```

### Releasing

```sh
make package         # universal Release build, signed with Developer ID, notarized, zipped
make publish         # GitHub Release v<version> with that zip (public)
```

`make package` writes `build/release/EPS-Viewer-<version>.zip`; the version is
`MARKETING_VERSION` in `project.yml`. It needs, once per Mac:

1. A **Developer ID Application** certificate (Account Holder only). Xcode can
   create it under Settings > Accounts > Manage Certificates; if Xcode refuses,
   make a certificate signing request in Keychain Access and upload it at
   developer.apple.com > Certificates, IDs & Profiles.
2. Notarization credentials in the keychain:
   `xcrun notarytool store-credentials epsviewer-notary --apple-id YOUR_APPLE_ID --team-id U62T444BU5`,
   with an app-specific password from account.apple.com.

The first signing asks for keychain access to the key; "Always Allow" stops the
prompts. The script unregisters its release copies afterwards, so Finder keeps
using the development build's Quick Actions.

### Testing

```sh
make test            # unit tests (Swift Testing), about a second:
                     #   GSKitTests: header parsing, conversion, damaged files, truncation,
                     #     PDF naming, repair rules, rotation and page order
                     #   EPSViewerTests (run inside the app): batch planning, repair and
                     #     undo, convert, the Quick Action hand-off, folder access, export
                     #     name, window size, Copy, the help reader, the XPC service
make check           # inspects the built app: components, Info.plist keys, entitlements,
                     # sandboxing, linking, signatures
```

The tests use small handwritten PostScript files in `Tests/GSKitTests/Fixtures`
(including a garbage and a truncated EPS); odd cases (classic Mac line endings, Mac
Roman text, DOS binary headers) are built in the tests themselves. The batch tests
replace the folder-access dialog and the XPC service with stand-ins; the Quick Actions
in Finder, the dialog and the menus are checked by hand.

`scripts/build-ghostscript.sh` downloads Ghostscript, checks its SHA-256, and builds a
universal (arm64 + x86_64) static library into `Vendor/ghostscript/`. Ghostscript's
PostScript resources and the standard 35 fonts (URW clones) are compiled into it.

`project.yml` is the source of truth for the Xcode project; regenerate with
`xcodegen generate` after changing it.

### Layout

| Path | What it is |
|---|---|
| `Sources/GSKit` | Framework: Ghostscript wrapper, DSC header parser, PS→PDF conversion, batch rules |
| `Sources/GhostscriptService` | Sandboxed XPC service that runs Ghostscript for the app |
| `Sources/BatchAction` | Finder Quick Actions (Convert to PDF, Repair EPS Files) |
| `Sources/Shared` | Code compiled into several targets (XPC protocol, batch request hand-off) |
| `Tests/GSKitTests` | Unit tests of GSKit, and the fixtures |
| `Tests/EPSViewerTests` | Unit tests of the app's own code (hosted in the app) |
| `Sources/EPSViewer` | The SwiftUI viewer app |
| `Sources/EPSPreview` | Quick Look preview extension |
| `Sources/EPSThumbnail` | Quick Look thumbnail extension |
| `scripts/build-ghostscript.sh` | Builds the Ghostscript static library |
| `scripts/check-bundle.sh` | Checks a built app (`make check`) |
| `scripts/make-icon.swift` | Draws the app icon into `Sources/EPSViewer/Assets.xcassets` |
| `scripts/eps2pdf-tree.sh` | Stand-alone script, no app needed: convert a folder tree of PS/EPS to PDF (uses Homebrew `gs`) |

## Credits

Designed by David Williams and written with [Claude Code](https://claude.com/claude-code),
using Anthropic's Claude Opus 5.5: the code, tests, build scripts, icon and
documentation were developed in conversation, with the design decisions in
[docs/DESIGN.md](docs/DESIGN.md) made along the way. Commits carry a
`Co-Authored-By: Claude` line.

PostScript rendering is by [Ghostscript](https://ghostscript.com) (Artifex Software).

## Licence

EPS Viewer is free software under the GNU Affero General Public License v3 (see
`LICENSE`), because it includes Ghostscript, which is licensed under the AGPL by
Artifex Software. For that reason it is distributed outside the Mac App Store.
