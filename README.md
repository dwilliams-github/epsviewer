# EPS Viewer

A free macOS viewer for PostScript and Encapsulated PostScript (EPS), which macOS
stopped supporting in Sonoma. It includes:

- **EPS Viewer.app**: opens `.eps` and `.ps` files, shows their header information
  (title, creator, date, bounding box), and exports them to PDF.
- **Quick Look preview and thumbnail extensions**: space-bar previews and Finder icons
  for EPS and PostScript.

Rendering is done by [Ghostscript](https://ghostscript.com), built into the app, so
nothing else needs installing.

### Classic Mac files

Files are recognised by their contents, not just their names. File > Open accepts
classic Mac files that have no extension ("moraf EPS", "temp"), and Quick Look
previews any file whose old Mac type code is `EPSF`.

## Building

Requirements: Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`), and Rosetta (for the Intel half of the Ghostscript build).

```sh
make                 # build Ghostscript once (~2 min), generate the project, build Debug
make SIGN=adhoc      # same, without a developer certificate (this Mac only)
make register        # register the Quick Look extensions from the build folder
```

`scripts/build-ghostscript.sh` downloads Ghostscript, checks its SHA-256, and builds a
universal (arm64 + x86_64) static library into `Vendor/ghostscript/`. Ghostscript's
PostScript resources and the standard 35 fonts (URW clones) are compiled into it.

`project.yml` is the source of truth for the Xcode project; regenerate with
`xcodegen generate` after changing it.

### Layout

| Path | What it is |
|---|---|
| `Sources/GSKit` | Framework: Swift wrapper for Ghostscript, DSC header parser, PS→PDF conversion |
| `Sources/EPSViewer` | The SwiftUI viewer app |
| `Sources/EPSPreview` | Quick Look preview extension |
| `Sources/EPSThumbnail` | Quick Look thumbnail extension |
| `scripts/build-ghostscript.sh` | Builds the Ghostscript static library |
| `eps2pdf-tree.sh` | Stand-alone script: convert a folder tree of PS/EPS to PDF (uses Homebrew `gs`) |

## Licence

EPS Viewer is free software under the GNU Affero General Public License v3 (see
`LICENSE`), because it includes Ghostscript, which is licensed under the AGPL by
Artifex Software. For that reason it is distributed outside the Mac App Store.
