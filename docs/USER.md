# Using EPS Viewer: setup and troubleshooting

Notes collected while testing on real files. They are the raw material for a
user guide, so each entry states the symptom first, then the fix.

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

If you click Cancel, the batch window shows "No Access" and nothing is changed.

## Previews in Finder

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

**Symptom:** a file such as "moraf EPS" contains EPS (it starts with
`%!PS-Adobe… EPSF`) but Finder lists it as a plain text document, with no
preview, and it opens in a text editor or Word.

**Cause:** classic Mac OS identified files by a hidden four-letter type code,
not by an extension. Files saved through some apps (Word, for example) got the
type `TEXT` instead of `EPSF`, so macOS treats them as text.

**Fix:** select the files in Finder and run Quick Actions > Repair. It sets
the type code to `EPSF` and does not rename anything. Undo in the batch window
puts the old code back. Alternatively, add `.eps` to the name in Finder.

PostScript documents (as opposed to EPS figures) have no type code that macOS
recognises; for those, Repair says so, and adding `.ps` to the name is the fix.

**Keeping the repair:** the type code survives copying in Finder, `cp`,
`ditto` and Finder's Compress. It is lost by command-line `zip`, by git, and
by copying through Windows or Linux systems. Adding an extension survives
everything.

## Rotating figures

**Symptom:** a landscape figure appears sideways (old plotting software often drew
landscape plots on a portrait page and expected you to turn the paper).

**Fix:** open it in EPS Viewer and use Rotate Left or Rotate Right (⌘L / ⌘R).
The rotation is saved with the file as hidden metadata. The file's contents and
date are not changed. Quick Look, Export as PDF and Convert to PDF use it.
Exported PDFs are properly landscape, so they import the right way up anywhere.

**Finder icon still sideways after rotating:** Finder keeps its old thumbnail,
because the file's date hasn't changed (deliberately). It catches up eventually.
To refresh all thumbnails now, run `qlmanage -r cache` in Terminal and relaunch
Finder.

**Rotation lost:** like the type code, the rotation travels with Finder copies
and Finder's Compress, but is lost by command-line `zip`, git, and copying
through Windows or Linux. Rotate it again.

**"Rotation Not Saved":** EPS Viewer could not write to the file (a locked file,
a read-only disk). The rotation applies until you close the window.
