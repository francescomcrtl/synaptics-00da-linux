#!/bin/bash
# Build and install synaTudor with 06cb:00da support.
# Run as your normal user: only the final install step uses sudo.
#   ./install.sh               build + install
#   ./install.sh --build-only  build only, nothing is installed
# Lenovo's driver package is downloaded automatically. If that fails, download
# r16sf12w.exe with a browser and run: SYNA_INSTALLER=/path/to/r16sf12w.exe ./install.sh
set -euo pipefail

BUILD_ONLY=0
case "${1:-}" in
    --build-only) BUILD_ONLY=1 ;;
    "") ;;
    *) echo "Usage: $0 [--build-only]" >&2; exit 2 ;;
esac

if [ "$(id -u)" -eq 0 ]; then
    echo "Run this as your normal user, not with sudo. It asks for sudo when needed." >&2
    exit 1
fi
if [ "$(uname -m)" != "x86_64" ]; then
    echo "Only x86_64 is supported (the Lenovo driver is x86_64 code)." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$SCRIPT_DIR/build"
SRC="$WORK/synaTudor"
OUT="$WORK/out"
TUDOR_COMMIT="31dfdb06107fd1c35c9f9ceae72617e98eccc43a"

echo "[1/4] Checking dependencies..."
MISSING=()
for cmd in git gcc ld meson ninja pkg-config innoextract wget sha256sum; do
    command -v "$cmd" >/dev/null 2>&1 || MISSING+=("$cmd")
done
if command -v pkg-config >/dev/null 2>&1; then
    for pc in libfprint-2-tod-1 libusb-1.0 libcrypto gusb json-glib-1.0 gio-unix-2.0 libcap libseccomp dbus-1 udev; do
        pkg-config --exists "$pc" || MISSING+=("$pc.pc")
    done
fi
if [ ${#MISSING[@]} -gt 0 ]; then
    echo "Missing: ${MISSING[*]}" >&2
    echo "See the Requirements section of README.md." >&2
    exit 1
fi
if [ -n "${SYNA_INSTALLER:-}" ]; then
    SYNA_INSTALLER="$(readlink -f "$SYNA_INSTALLER")"
    export SYNA_INSTALLER
fi

echo "[2/4] Preparing synaTudor source..."
mkdir -p "$WORK"
[ -d "$SRC/.git" ] || git clone https://github.com/Popax21/synaTudor.git "$SRC"
git -C "$SRC" reset -q --hard "$TUDOR_COMMIT"
git -C "$SRC" clean -fdxq
for patch in "$SCRIPT_DIR"/patches/*.patch; do
    echo "  -> $(basename "$patch")"
    git -C "$SRC" apply "$patch"
done

echo "[3/4] Building..."
rm -rf "$OUT"
meson setup "$OUT" "$SRC" --prefix=/usr
ninja -C "$OUT"

if [ "$BUILD_ONLY" -eq 1 ]; then
    echo "Built in $OUT. Nothing was installed."
    exit 0
fi

echo "[4/4] Installing (sudo)..."
sudo systemctl stop fprintd.service tudor-host-launcher.service 2>/dev/null || true
sudo meson install -C "$OUT" --no-rebuild
# Versions of this installer before 2026-12-31 put the rule where udev never reads it
sudo rm -f /usr/lib/udev/60-tudor-libfprint-tod.rules
sudo systemctl daemon-reload
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=usb --attr-match=idVendor=06cb --attr-match=idProduct=00da
sudo systemctl start tudor-host-launcher.service

echo
echo "Done. Enroll with: fprintd-enroll"
echo "Then test with:    fprintd-verify"
echo "For sudo and login see 'PAM configuration' in README.md."
