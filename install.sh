#!/bin/bash
# Install synaTudor with 06cb:00da support, libfprint-TOD and fprintd on Arch Linux.
# Must be run as root (e.g. sudo ./install.sh).
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run as root: sudo $0" >&2
    exit 1
fi
if [ "$(uname -m)" != "x86_64" ]; then
    echo "ERROR: this port needs x86_64 (the Windows driver DLLs are PE32+)" >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_ROOT="${SYNA_BUILD_ROOT:-/tmp/syna-00da-build}"
TUDOR_COMMIT="31dfdb0"
TUDOR_SRC="$BUILD_ROOT/synaTudor"
TOD_PKG="$BUILD_ROOT/libfprint-tod-1.95.1+tod1-1-x86_64.pkg.tar.zst"
EXPECTED_INSTALLER_SHA256="77a2ae51978038462b6891551d45bd237e27aeb8b56b656a9a17f7b92399c653"

log() { printf '\n=== %s ===\n' "$*"; }

log "Checking build dependencies"
missing=0
for cmd in gcc meson ninja pkg-config python3 git innoextract pacman \
           systemctl udevadm bsdtar glib-mkenums glib-genmarshal gdbus-codegen; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "  missing command: $cmd"
        missing=1
    fi
done
for pc in libusb-1.0 openssl glib-2.0 gio-unix-2.0 gusb json-glib-1.0 libcap libseccomp dbus-1 gudev-1.0 pixman-1 udev; do
    if ! pkg-config --exists "$pc"; then
        echo "  missing pkg-config package: $pc"
        missing=1
    fi
done
if [ "$missing" -ne 0 ]; then
    echo "Install the missing build dependencies (Arch: base-devel meson ninja pkgconf python git innoextract glib2 glib2-devel libusb openssl libgusb json-glib libcap libseccomp dbus libgudev pixman systemd-libs libarchive) and retry." >&2
    exit 1
fi

if pacman -Q libfprint 2>/dev/null | grep -q '^libfprint '; then
    echo "ERROR: the official 'libfprint' package is installed; it conflicts with libfprint-TOD." >&2
    echo "Remove it first (and fprintd if it pulled it in), then rerun." >&2
    exit 1
fi

INSTALLER="${SYNA_INSTALLER:-$SCRIPT_DIR/r16sf12w.exe}"
if [ ! -f "$INSTALLER" ]; then
    echo "ERROR: Lenovo Synaptics installer not found: $INSTALLER" >&2
    echo "Download r16sf12w.exe from Lenovo, place it in $SCRIPT_DIR, or run:" >&2
    echo "  sudo SYNA_INSTALLER=/path/to/r16sf12w.exe ./install.sh" >&2
    exit 1
fi
ACTUAL_SHA256="$(sha256sum "$INSTALLER" | cut -d' ' -f1)"
if [ "$ACTUAL_SHA256" != "$EXPECTED_INSTALLER_SHA256" ]; then
    echo "ERROR: unexpected SHA-256 for $INSTALLER" >&2
    echo "  expected: $EXPECTED_INSTALLER_SHA256" >&2
    echo "  actual:   $ACTUAL_SHA256" >&2
    exit 1
fi
export SYNA_INSTALLER="$(readlink -f "$INSTALLER")"
export SYNA_WINDRV="${SYNA_WINDRV:-$SCRIPT_DIR/windrv}"

log "Extracting Synaptics Windows DLLs from r16sf12w.exe"
bash "$SCRIPT_DIR/scripts/extract_windrv.sh"

log "Building/installing libfprint-TOD"
SYNA_BUILD_ROOT="$BUILD_ROOT" bash "$SCRIPT_DIR/scripts/build_libfprint_tod.sh"
pacman -U --noconfirm "$TOD_PKG"

log "Preparing synaTudor source (commit $TUDOR_COMMIT)"
mkdir -p "$BUILD_ROOT"
if [ ! -d "$TUDOR_SRC/.git" ]; then
    git clone https://github.com/Popax21/synaTudor.git "$TUDOR_SRC"
fi
git -C "$TUDOR_SRC" reset --hard "$TUDOR_COMMIT"
git -C "$TUDOR_SRC" clean -fdx

log "Applying 06cb:00da patches"
git -C "$TUDOR_SRC" apply --check "$SCRIPT_DIR/patches/00da-support.patch"
git -C "$TUDOR_SRC" apply "$SCRIPT_DIR/patches/00da-support.patch"
cp "$SCRIPT_DIR/patches/user32.c" "$TUDOR_SRC/libtudor/src/winapi/user32.c"
git -C "$TUDOR_SRC" apply --check "$SCRIPT_DIR/patches/00da-runtime-fixes.patch"
git -C "$TUDOR_SRC" apply "$SCRIPT_DIR/patches/00da-runtime-fixes.patch"

log "Building and installing synaTudor"
unset PKG_CONFIG_PATH PKG_CONFIG_LIBDIR
SYNA_BUILD="$BUILD_ROOT/syna-build"
rm -rf "$SYNA_BUILD"
meson setup "$SYNA_BUILD" "$TUDOR_SRC" --prefix=/usr --libdir=lib
ninja -C "$SYNA_BUILD"
ninja -C "$SYNA_BUILD" install

log "Installing fprintd"
pacman -S --noconfirm --needed fprintd

log "Reloading udev and starting services"
systemctl daemon-reload
udevadm control --reload-rules
udevadm trigger --subsystem-match=usb --action=change
udevadm settle
rm -f /usr/lib/udev/60-tudor-libfprint-tod.rules
chmod 644 /usr/lib/udev/rules.d/60-tudor-libfprint-tod.rules \
    /usr/lib/systemd/system/tudor-host-launcher.service \
    /usr/share/dbus-1/system.d/net.reactivated.TudorHostLauncher.conf
systemctl restart tudor-host-launcher.service
systemctl restart --no-block fprintd.service
for i in $(seq 1 30); do
    if systemctl is-active --quiet fprintd.service; then break; fi
    sleep 0.5
done
if ! systemctl is-active --quiet fprintd.service; then
    echo "WARNING: fprintd.service is not active yet:"
    systemctl status fprintd.service --no-pager || true
fi

log "Smoke test: open the sensor with tudor_cli"
if [ -n "${SUDO_UID:-}" ] && [ -n "${SUDO_GID:-}" ]; then
    SMOKE_DB="$(mktemp /tmp/tudor-smoke-XXXXXX.db)"
    chown "$SUDO_UID:$SUDO_GID" "$SMOKE_DB"
    chmod 600 "$SMOKE_DB"
    set +e
    printf 'y\ns\n' | timeout 30 /sbin/tudor/tudor_cli "$SMOKE_DB" -P0x00da -v
    smoke_rc=$?
    set -e
    rm -f "$SMOKE_DB"
    if [ "$smoke_rc" -eq 0 ]; then
        echo "Smoke test: OK"
    else
        echo "Smoke test: FAILED (exit $smoke_rc)"
    fi
else
    echo "Skipping smoke test (SUDO_UID not set; run via sudo)."
fi

echo
echo "Installed."
echo "Enroll with fprintd:  fprintd-enroll"
echo "Optional PAM configs are in $SCRIPT_DIR/pam/ (sudo, sddm)."
echo "Uninstall with:       sudo $SCRIPT_DIR/uninstall.sh"
