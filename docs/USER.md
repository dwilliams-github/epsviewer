# EPS Viewer Help

EPS Viewer shows PostScript and Encapsulated PostScript (EPS) files, which macOS
no longer opens itself, and turns them into PDF. It never changes the files you
open.

## Using the viewer

### Opening files

Double-click an `.eps` or `.ps` file, or choose File > Open.

Double-clicking works for files macOS recognises as EPS or PostScript, by their
extension or their old Mac type code. An old file that macOS takes for text
opens in a text editor instead. Use File > Open for those: it accepts any file,
and EPS Viewer checks whether the contents are PostScript. To make such files
open with a double-click, use Repair (see "Working with many files in Finder").

The window sizes itself to the figure: at actual size if it fits on the screen,
scaled down if not.

### Pages

A PostScript document can have many pages. They are shown one below the other:
scroll down to see them. The window is sized to the first page, so it is easy to
miss that there are more.

### Rotate and page order

Old plotting software often drew landscape figures sideways on a portrait page,
and old printer drivers often printed documents back to front, last page first.
To fix how they look:

- **Rotate Left** (⌘L) and **Rotate Right** (⌘R) turn the pages.
- **Reverse Page Order** shows the pages back to front. It is checked in the View
  menu while it is on.

These change only what you see in that window, and what you copy or export from
it. The file itself is never changed, and the next time you open it, it looks as
it did before. Quick Look and Finder always show the file as it is stored.

### Copy

Edit > Copy (⌘C) puts the figure on the clipboard as you see it, turned and
reordered. Paste it into Keynote, Pages, Word and most other apps; it stays
sharp at any size. In Preview, choose File > New from Clipboard to open it.

If you have selected text on the page, Copy copies just that text.

### Export as PDF

File > Export as PDF… (⌘E) saves a PDF as you see it, turned and reordered.
Turned pages are saved as proper landscape pages, so the PDF comes in the right
way up wherever you place it, including LaTeX.

There is no Save command: EPS Viewer is a viewer, and your original file stays
as it is. To rename or move the file, click its name in the window's title bar.

### Info

View > Show Info (⌘I) shows what the file says about itself (title, creator,
creation date, bounding box) and any messages from Ghostscript, the program
that draws PostScript.

## Working with many files in Finder

Select files in Finder, right-click, and choose Quick Actions. EPS Viewer opens a
window listing what it will do; nothing happens until you confirm.

- **Convert to PDF** makes a PDF next to each original: `plot.eps` becomes
  `plot.pdf`, and a file named just `plot` becomes `plot.pdf` too. The PDF gets the
  original's date. Existing files are never overwritten: if a PDF of that name is
  already there, the file is skipped.
- **Repair** fixes old Mac files that macOS mistakes for plain text (see "Old
  files with no extension show as text" below). It changes only a hidden type
  code, never the name or contents. Undo in the window puts it back.

Quick Actions work on the files you select. To include files from subfolders,
select them in Finder first, for example with a search or by expanding folders
in list view.

## First-time setup

### Make EPS Viewer the default app for EPS files

**Symptom:** double-clicking an `.eps` file opens another app (GIMP, Preview,
Illustrator) or asks which app to use.

**Fix:** in EPS Viewer, choose EPS Viewer > Make Default Viewer for EPS &
PostScript. Or, in Finder, choose File > Get Info on any `.eps` file, pick
EPS Viewer under "Open with" and click Change All….

### Turn on the Quick Actions

**Symptom:** right-click > Quick Actions has no Convert to PDF or Repair item.

**Fix:** macOS ships new Finder actions switched off. Turn them on once, in
either place:

- right-click any file > Quick Actions > Customize…, or
- System Settings > General > Login Items & Extensions > Finder.

Tick both EPS Viewer actions. There is no way for the app to do this itself.

### Allow access to a folder

The first time a Quick Action is used on files in a folder, EPS Viewer shows an
Open dialog already pointing at that folder. Click Allow Access. The app
remembers the permission, so it asks only once per folder. Choosing a parent
folder (for example your Documents folder) covers everything inside it.

If you click Cancel, the window shows "No Access" and nothing is changed.

## Troubleshooting

### No preview in column view

**Symptom:** column view shows no large preview for any file (PDFs and images
included), while gallery view and the space bar work.

**Fix:** the preview column is switched off for that window. Choose
View > Show Preview (⇧⌘P), or check "Show preview column" in
View > Show View Options (⌘J).

### Preview missing for some files but not others

**Symptom:** a file previews with the space bar, or in gallery view, but still
shows a plain icon elsewhere.

**Fix:** Finder is showing an old cached result from before EPS Viewer was
installed. Relaunch Finder: Option-right-click its Dock icon and choose
Relaunch.

### Old files with no extension show as text

**Symptom:** an old file with no extension contains EPS (it starts with
`%!PS-Adobe… EPSF`) but Finder lists it as a plain text document, with no
preview, and it opens in a text editor or Word.

**Cause:** classic Mac OS identified files by a hidden four-letter type code,
not by an extension. Files saved through some apps (Word, for example) got the
type `TEXT` instead of `EPSF`, so macOS treats them as text.

**Fix:** select the files in Finder and run Quick Actions > Repair. It sets
the type code to `EPSF` and does not rename anything. Undo in the window puts
the old code back. Alternatively, add `.eps` to the name in Finder.

PostScript documents (as opposed to EPS figures) have no type code that macOS
recognises; for those, Repair says so, and adding `.ps` to the name is the fix.

**Keeping the repair:** the type code survives copying in Finder, `cp`,
`ditto` and Finder's Compress. It is lost by command-line `zip`, by git, and
by copying through Windows or Linux systems. Adding an extension survives
everything.

### "The file might be truncated"

**Symptom:** the Info button shows a warning triangle, and Info says the file
might be truncated. Convert to PDF notes "the original may be truncated".

**Cause:** the file stops part way through a drawing, usually because it was
damaged or only partly copied, long ago or during recovery. EPS Viewer shows
everything drawn up to that point. If an older copy of the file exists
somewhere, it may be complete.

### Fonts look wrong

EPS Viewer includes the 35 standard PostScript fonts (Times, Helvetica, Courier,
Symbol and the rest). A file that used other fonts without including them is
drawn with a substitute, so its text may look different from the original.
