#!/bin/bash
# Build libfprint-TOD (the libfprint fork needed by synaTudor) from the
# vendored source and wrap it into a local pacman package.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_ROOT="${SYNA_BUILD_ROOT:-/tmp/syna-00da-build}"
SRC_DIR="$BUILD_ROOT/libfprint-tod"
TARBALL="$PROJECT_DIR/third_party/libfprint-tod-17b3bfd.tar.gz"
PKG_NAME="libfprint-tod-1.95.1+tod1-1-x86_64.pkg.tar.zst"

for cmd in meson ninja pkg-config tar glib-mkenums glib-genmarshal gdbus-codegen; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: missing command: $cmd (Arch: sudo pacman -S glib2-devel)" >&2
        exit 1
    fi
done

mkdir -p "$BUILD_ROOT"
if [ ! -f "$SRC_DIR/meson.build" ]; then
    echo "[libfprint-tod] extracting source..."
    rm -rf "$SRC_DIR"
    tar -xzf "$TARBALL" -C "$BUILD_ROOT"
fi

echo "[libfprint-tod] configuring..."
meson setup "$SRC_DIR/build" "$SRC_DIR" --wipe \
    --prefix=/usr --libdir=lib \
    -Dtod=true -Ddoc=false -Dinstalled-tests=false -Dintrospection=false \
    -Dudev_rules=disabled -Dudev_hwdb=disabled >/dev/null

echo "[libfprint-tod] building..."
ninja -C "$SRC_DIR/build" >/dev/null

STAGE="$SRC_DIR/pkgroot"
rm -rf "$STAGE"
mkdir -p "$STAGE"
DESTDIR="$STAGE" meson install -C "$SRC_DIR/build" >/dev/null

cat > "$STAGE/.PKGINFO" <<EOF
pkgname = libfprint-tod
pkgbase = libfprint-tod
pkgver = 1.95.1+tod1-1
pkgdesc = libfprint TOD fork for Synaptics Tudor relinked driver
url = https://gitlab.freedesktop.org/3v1n0/libfprint/tree/tod
builddate = $(date +%s)
packager = syna-00da local build
size = $(du -sb "$STAGE/usr" | cut -f1)
arch = x86_64
license = LGPL-2.1-or-later
depend = glib2
depend = libgudev
depend = libgusb
depend = openssl
depend = pixman
provides = libfprint=1.95.1
provides = libfprint-2.so=2-64
conflict = libfprint
EOF

rm -f "$BUILD_ROOT/$PKG_NAME"
if command -v bsdtar >/dev/null 2>&1; then
    bsdtar --zstd --uid 0 --gid 0 --uname root --gname root -cf "$BUILD_ROOT/$PKG_NAME" -C "$STAGE" .PKGINFO usr
else
    tar --zstd --owner=root --group=root --numeric-owner -cf "$BUILD_ROOT/$PKG_NAME" -C "$STAGE" .PKGINFO usr
fi

echo "[libfprint-tod] package: $BUILD_ROOT/$PKG_NAME"
