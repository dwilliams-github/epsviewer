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
   files. Repair changes only the type code (never the name, contents or dates),
   and only after showing its plan and getting a confirmation. Viewer controls
   (such as rotation) change only the presentation, never the file.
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
- Export as PDF (File menu and toolbar, ⌘E), turned as shown. It replaces the
  File menu's Save, Duplicate and Revert: a viewer has nothing to save, and those
  commands would suggest the rotation is kept in the file. Rename and Move To stay
  in the window's title menu (plain file management).
- Copy (⌘C) puts the figure, turned as shown, on the clipboard as PDF, plus a
  300 dpi PNG of the first page for apps that only take images. With text
  selected on the page, Copy copies the text. Cut stays disabled: nothing can be
  removed.
- Damaged files: what was drawn before the damage is shown. A file that seems to
  stop part way gets a warning (a triangle on the Info button, a note in Info and
  in Convert's results). PostScript has no end marker (`%%EOF` is optional and
  often missing), so the test is whether the file, run to its end, leaves
  operands on the stack or dictionaries open; complete files clean up after
  themselves. Ghostscript's EPS handling tidies up after a figure, so the check
  is a second, drawing-free pass with it switched off. On the 53 sample files it
  flags only `dspec.ps`, which is indeed cut off mid-line.
- Menu command: Make Default Viewer for EPS & PostScript.
- Rotate Left / Right (⌘L / ⌘R) and Reverse Page Order, see below.
- Help > EPS Viewer Help (⌘?) shows the user guide, docs/USER.md, bundled with
  the app and rendered in a window, so GitHub and the app share one text. (An
  Apple Help Book was rejected: poorly documented, needs an indexing step, and
  Help Viewer caches stale pages.) Tooltips are just the button names; details
  belong in the guide.
- Every toolbar button has a menu item. The View menu holds Rotate Left / Right,
  Reverse Page Order (checked while on) and Show Info (⌘I); the File menu holds
  Export as PDF. Keyboard shortcuts belong to the menu items.

### Rotation and page order
Plotting packages of the time often drew landscape figures sideways on a portrait
page and left the reader to turn the paper. Rotation is chosen by the user, never
guessed (Ghostscript's text-direction heuristic finds nothing in such files).

- Rotate Left / Right turn the page on screen, for that window only, and refit the
  window. The file is not changed and the turn is not remembered: a view control
  is not expected to change the file.
- Export as PDF keeps the turn, built into the page (a landscape page, no
  `/Rotate` entry), because programs that place a PDF as a figure do not all
  honour `/Rotate`.
- Reverse Page Order (a toolbar toggle, for documents of two or more pages) shows
  the pages back to front, for documents printed that way by old LaserWriter
  drivers. Like rotation it is for that window only, kept by Copy and Export, and
  never changes the file.
- Quick Look, thumbnails and Convert to PDF show the file as stored.
- Rejected: saving the angle as an extended attribute for Quick Look and Convert
  to follow. A view button that silently changes the file is surprising, and
  Finder thumbnails would lag anyway (Quick Look caches them by size and date).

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
Sets the classic Mac type code `EPSF` on EPS files that macOS does not recognise as
EPS (e.g. classic files saved with type `TEXT`). Names are never changed, so
references to the files (e.g. FrameMaker documents importing figures by path) keep working.

- `EPSF` is the only type code macOS maps to EPS (`com.adobe.encapsulated-postscript`);
  setting it is enough for Finder, Quick Look, Spotlight and Open With.
- Files already recognised (by extension or type code) are left alone.
- PostScript *documents* without a `.ps` extension cannot be repaired this way:
  macOS maps no type code to PostScript. They are listed as skipped, with the reason.
  (They still open in EPS Viewer, which identifies files by content.)
- The type code is kept by Finder copies, `cp`, `ditto` and Finder's Compress; it is
  lost by plain `zip`, git and non-Mac systems. The PDFs from Convert are the portable copies.

### Batch window (shared by both actions)
**Plan → confirm → run → results.**
1. Plan: one row per file, showing what will happen (or why it is skipped).
2. If needed, ask for access to the folders involved (one Open dialog per folder,
   already pointing at it, remembered afterwards).
3. Run with progress and Cancel.
4. Results: counts, failures with Ghostscript's message. Repair records each
   file's previous type code, for undo.

## Later
- Fallback to macOS fonts for EPS that uses fonts Ghostscript lacks.
- Show the PICT previews stored in classic Mac resource forks (needs no interpreter).
- Homebrew cask (a tap pointing at the GitHub Release), once releases exist.
- FrameMaker documents: out of scope here (emulator + print to PostScript).

## Licence and distribution
AGPL-3.0, because Ghostscript is AGPL. The App Store's terms conflict with the
AGPL, so the app is distributed outside it, signed and notarized with a Developer ID.
