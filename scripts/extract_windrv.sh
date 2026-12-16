#!/bin/bash
# Extract the Synaptics Windows driver DLLs needed by synaTudor from the
# Lenovo "Synaptics FingerPrint FM-3551 Driver" installer (r16sf12w.exe).
# The installer is proprietary and must be downloaded by the user; it is not
# included in this repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

EXPECTED_SHA256="77a2ae51978038462b6891551d45bd237e27aeb8b56b656a9a17f7b92399c653"
INSTALLER="${SYNA_INSTALLER:-$REPO_ROOT/r16sf12w.exe}"
OUT_DIR="${SYNA_WINDRV:-$REPO_ROOT/windrv}"
INNOEXTRACT="${INNOEXTRACT:-$(command -v innoextract || true)}"

if [ -z "$INNOEXTRACT" ] || [ ! -x "$INNOEXTRACT" ]; then
    echo "ERROR: innoextract not found; install it (Arch: sudo pacman -S innoextract)" >&2
    exit 1
fi
if [ ! -f "$INSTALLER" ]; then
    echo "ERROR: Lenovo Synaptics installer not found: $INSTALLER" >&2
    echo "Download r16sf12w.exe, place it in the repository root, or set SYNA_INSTALLER=/path/to/r16sf12w.exe" >&2
    exit 1
fi
ACTUAL_SHA256="$(sha256sum "$INSTALLER" | cut -d' ' -f1)"
if [ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]; then
    echo "ERROR: unexpected SHA-256 for $INSTALLER" >&2
    echo "  expected: $EXPECTED_SHA256" >&2
    echo "  actual:   $ACTUAL_SHA256" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Extracting $INSTALLER (SHA-256 verified) ..."
"$INNOEXTRACT" -m -d "$TMP_DIR" "$INSTALLER" >/dev/null

mkdir -p "$OUT_DIR"
for dll in synaFpAdapter108.dll synaWudfBioUsb108.dll; do
    src="$(find "$TMP_DIR" -name "$dll" -print -quit)"
    if [ -z "$src" ]; then
        echo "ERROR: $dll not found in $INSTALLER" >&2
        exit 1
    fi
    cp "$src" "$OUT_DIR/$dll"
    echo "  -> $OUT_DIR/$dll"
done
