#!/bin/bash
# Build Ghostscript as a universal (arm64 + x86_64) static library for EPSViewer.
#
# Output:
#   Vendor/ghostscript/lib/libgs.a       universal static library
#   Vendor/ghostscript/include/*.h       public API headers (iapi.h, ierrors.h, gserrors.h)
#
# Ghostscript's PostScript init files and the URW base-35 fonts are compiled into
# the library (COMPILE_INITS), so no external resource directory is needed — which
# matters for the sandboxed Quick Look extensions.
#
# The x86_64 slice is built natively under Rosetta rather than cross-compiled,
# because Ghostscript builds and runs helper tools during its build.
#
# Ghostscript is licensed under the AGPL-3.0 (https://ghostscript.com/licensing).

set -euo pipefail

GS_VERSION=10.08.1
GS_TAG=gs10081
GS_SHA256=907c16d16b29ffcc4932dc92ce11b4e792e1ff69ae492d7a1b4f86c46f7d6eb7
GS_URL="https://github.com/ArtifexSoftware/ghostpdl-downloads/releases/download/${GS_TAG}/ghostpdl-${GS_VERSION}.tar.xz"
MACOS_MIN=14.0
ARCHS=(arm64 x86_64)

root=$(cd "$(dirname "$0")/.." && pwd)
build="$root/build"
out="$root/Vendor/ghostscript"
tarball="$build/ghostpdl-${GS_VERSION}.tar.xz"
jobs=$(sysctl -n hw.ncpu)

mkdir -p "$build"

if [ ! -f "$tarball" ]; then
    echo "==> Downloading ghostpdl ${GS_VERSION}"
    curl -fsSLo "$tarball" "$GS_URL"
fi
echo "$GS_SHA256  $tarball" | shasum -a 256 -c -

# Keep Homebrew's libraries out of the build: Ghostscript must use its bundled
# copies of freetype, libpng, zlib, jpeg, lcms2, openjpeg, jbig2dec, etc.
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PKG_CONFIG=/usr/bin/false
unset PKG_CONFIG_PATH CPPFLAGS LDFLAGS CFLAGS

for arch in "${ARCHS[@]}"; do
    src="$build/gs-$arch"
    lib="$src/bin/gs.a"
    if [ -f "$lib" ]; then
        echo "==> $arch already built ($lib)"
        continue
    fi
    echo "==> Building $arch"
    rm -rf "$src"
    mkdir -p "$src"
    tar -xf "$tarball" -C "$src" --strip-components 1
    (
        cd "$src"
        export CFLAGS="-arch $arch -mmacosx-version-min=$MACOS_MIN -O2"
        export LDFLAGS="-arch $arch -mmacosx-version-min=$MACOS_MIN"
        export MACOSX_DEPLOYMENT_TARGET=$MACOS_MIN
        arch -"$arch" ./configure \
            --with-drivers=PS,PNG \
            --without-x --disable-cups --disable-dbus --disable-gtk \
            --disable-fontconfig --without-libpaper --without-libidn \
            --without-tesseract --without-ijs --without-urf --without-so \
            --without-pcl --without-xps --without-gpdl \
            > configure.log 2>&1 || { tail -30 configure.log; exit 1; }
        arch -"$arch" make -j"$jobs" libgs > make.log 2>&1 || { tail -40 make.log; exit 1; }
    )
    lipo -info "$lib"
done

echo "==> Creating universal library"
rm -rf "$out"
mkdir -p "$out/lib" "$out/include"
libs=()
for arch in "${ARCHS[@]}"; do libs+=("$build/gs-$arch/bin/gs.a"); done
lipo -create "${libs[@]}" -output "$out/lib/libgs.a"
lipo -info "$out/lib/libgs.a"

first="$build/gs-${ARCHS[0]}"
cp "$first/psi/iapi.h" "$first/psi/ierrors.h" "$first/base/gserrors.h" "$out/include/"
cat > "$out/include/module.modulemap" <<'EOF'
module CGhostscript [system] {
    header "iapi.h"
    header "gserrors.h"
    link "gs"
    link "iconv"
    export *
}
EOF
cp "$first/LICENSE" "$out/LICENSE"
echo "$GS_VERSION" > "$out/VERSION"

echo "==> Done: $out"
