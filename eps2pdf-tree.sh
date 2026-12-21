#!/bin/bash
# eps2pdf-tree.sh — convert every PostScript/EPS file in a folder tree to PDF.
#
# Usage: eps2pdf-tree.sh SOURCE_DIR [DEST_DIR]
#   DEST_DIR defaults to "SOURCE_DIR (PDF)" next to the source.
#
# - Detects PostScript by content (%! header or DOS-EPS binary header), so
#   extensionless classic-Mac files ("moraf EPS", "temp") are found too.
# - EPS files are cropped to their bounding box; full .ps documents keep pages.
# - Output mirrors the source tree; each PDF is named "<original name>.pdf"
#   (so "likelihood", "likelihood.eps" and "likelihood.eps-mt" never collide).
# - The PDF gets the original file's modification date.
# - Already-converted files (source not newer than PDF) are skipped.
# - The source tree is never modified.
#
# Requires Ghostscript: brew install ghostscript

set -u

src=${1:?usage: $0 SOURCE_DIR [DEST_DIR]}
src=${src%/}
dest=${2:-"$src (PDF)"}
dest=${dest%/}

command -v gs >/dev/null || { echo "Ghostscript not found: brew install ghostscript" >&2; exit 1; }
[ -d "$src" ] || { echo "Not a directory: $src" >&2; exit 1; }

converted=0 skipped=0 failed=0

while IFS= read -r -d '' f; do
    # Read the first 4 bytes to identify PostScript.
    magic=$(head -c 4 "$f" | xxd -p)
    case "$magic" in
        2521*)    ;;          # "%!"  plain PostScript / EPS
        c5d0d3c6) ;;          # DOS EPS binary header (embedded TIFF/WMF preview)
        *) continue ;;
    esac

    rel=${f#"$src"/}
    out="$dest/$rel.pdf"

    # The PDF carries the source's mtime, so "source not newer" means up to date.
    if [ -e "$out" ] && ! [ "$f" -nt "$out" ]; then
        skipped=$((skipped + 1))
        continue
    fi
    mkdir -p "$(dirname "$out")"

    # EPS gets cropped to its bounding box; multi-page documents do not.
    crop=""
    if [ "$magic" = c5d0d3c6 ] || head -c 200 "$f" | LC_ALL=C grep -aq 'EPSF'; then
        crop="-dEPSCrop"
    fi

    if log=$(gs -q -dSAFER -dBATCH -dNOPAUSE $crop -sDEVICE=pdfwrite -o "$out" "$f" 2>&1); then
        touch -r "$f" "$out"
        converted=$((converted + 1))
        echo "ok    $rel"
    else
        rm -f "$out"
        failed=$((failed + 1))
        echo "FAIL  $rel"
        echo "$log" | sed 's/^/      /' | head -5
    fi
done < <(find "$src" -type f ! -name '.*' -print0)

echo
echo "converted=$converted skipped=$skipped failed=$failed -> $dest"
[ "$failed" -eq 0 ]
