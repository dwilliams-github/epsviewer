# EPS Viewer — Design

## Purpose

macOS dropped PostScript and EPS support in Sonoma. EPS Viewer brings it back for
people with old files, especially recovered classic Mac archives, where files
often have no extension and are identified only by their old type code (or not at all).

## Principles

1. **The app is a viewer.** It opens one file per window, shows it, and exports it.
   It is not a file browser.
2. **Finder does the selecting.** Batch work is offered as Finder Quick Actions on
   whatever the user selects: files picked by hand, search results, an expanded list
   view. The app never builds its own file browser.
3. **Originals are never changed without being asked.** Convert only creates new
   files. Repair changes names and type codes, but only after showing its plan
   and getting a confirmation.
4. **Untrusted PostScript runs with no privileges.** PostScript is a programming
   language, and Ghostscript has had escapes from its `-dSAFER` mode. It runs in a
   process that cannot touch files or the network.

## Components

| Component | Sandbox | Responsibility |
|---|---|---|
| **EPS Viewer.app** | App sandbox; folders the user grants (remembered with security-scoped bookmarks) | Viewer windows, Export as PDF, batch window, file operations |
| **GhostscriptService.xpc** | Own sandbox, no file or network access | Takes PostScript data, returns PDF data. The app kills it on timeout. |
| **EPSPreview.appex** | Sandboxed (required) | Quick Look preview (space bar, Finder preview pane) |
| **EPSThumbnail.appex** | Sandboxed (required) | Finder thumbnails and icons |
| **ConvertAction.appex** | Sandboxed (required) | Quick Action "Convert to PDF": passes the selection to the app |
| **RepairAction.appex** | Sandboxed (required) | Quick Action "Repair EPS Files": passes the selection to the app |
| **GSKit.framework** | — | Shared code: Ghostscript wrapper, file identification, header (DSC) parsing |

The Quick Look extensions run Ghostscript inside their own process. They are already
sandboxed with read-only access to one file, and the system kills them if they hang.

### Quick Action → app hand-off

The action extensions do no work. Each one writes a `BatchRequest` (the action plus
the selected paths) into the shared app-group container, then opens
`epsviewer://batch/<id>`. The app reads the request, deletes it, and opens a batch window.

## Features

### Viewer
- Opens EPS and PostScript by content, so extensionless and wrongly typed classic
  Mac files open through File > Open.
- Shows all pages. Info popover: kind, header line, title, creator, date,
  bounding box, Ghostscript's messages.
- Export as PDF (⌘E).
- Menu command: Make Default Viewer for EPS & PostScript.

### Convert to PDF (Quick Action)
- Input: the selected files. Folders are not expanded; recursive selection is
  done in Finder (search, or an expanded list view).
- Output: a new PDF next to each original, never overwriting it.
  - `figure.eps` → `figure.pdf`; `moraf EPS` → `moraf EPS.pdf`
  - If two inputs would produce the same name (`likelihood`, `likelihood.eps`),
    both keep their full name: `likelihood.eps.pdf`.
  - EPS is cropped to its bounding box; documents keep their pages.
  - The PDF gets the original's modification date.
- Non-PostScript files are listed as skipped.

### Repair EPS Files (Quick Action)
For PostScript files that macOS does not recognise, or that have no proper extension:
- **Type code**: set `EPSF` on EPS files (keeps the name; only macOS reads it).
- **Extension**: add `.eps` / `.ps`. A trailing " EPS" becomes the extension:
  `moraf EPS` → `moraf.eps`.

### Batch window (shared by both actions)
**Plan → confirm → run → results.**
1. Plan: one row per file, showing what will happen (or why it is skipped).
2. If needed, ask for access to the folders involved (one Open dialog per folder,
   already pointing at it, remembered afterwards).
3. Run with progress and Cancel.
4. Results: counts, failures with Ghostscript's message. Repair keeps a record
   of what it changed, for undo.

## Open questions
- Repair: should renaming be optional (on by default or not)? Renaming breaks
  references to the files, e.g. FrameMaker documents that import the figures by path.
- Repair: leave files that already work alone? (`.eps-mt` files are recognised
  through their `EPSF` type code.)
- Viewer: "reverse page order" for documents printed back to front by old
  LaserWriter drivers.

## Later
- Fallback to macOS fonts for EPS that uses fonts Ghostscript lacks.
- Show the PICT previews stored in classic Mac resource forks (needs no interpreter).
- Developer ID signing, notarization, GitHub releases, Homebrew cask.
- FrameMaker documents: out of scope here (emulator + print to PostScript).

## Licence and distribution
AGPL-3.0, because Ghostscript is AGPL. The App Store's terms conflict with the
AGPL, so the app is distributed outside it, signed and notarized with a Developer ID.
