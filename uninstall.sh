#!/bin/bash
# Remove the Synaptics 06cb:00da driver installed by install.sh.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run as root: sudo $0" >&2
    exit 1
fi

echo "Stopping services..."
systemctl stop fprintd.service tudor-host-launcher.service 2>/dev/null || true

echo "Removing packages (fprintd, libfprint-tod)..."
if pacman -Q fprintd >/dev/null 2>&1 || pacman -Q libfprint-tod >/dev/null 2>&1; then
    pacman -Rns --noconfirm fprintd libfprint-tod || true
fi

echo "Removing files installed by synaTudor..."
rm -rf /sbin/tudor
rm -f /usr/lib/libfprint-2/tod-1/libtudor_tod.so
rmdir /usr/lib/libfprint-2/tod-1 2>/dev/null || true
rmdir /usr/lib/libfprint-2 2>/dev/null || true
rm -f /usr/lib/systemd/system/tudor-host-launcher.service
rm -f /usr/share/dbus-1/system.d/net.reactivated.TudorHostLauncher.conf
rm -f /usr/share/dbus-1/system-services/net.reactivated.TudorHostLauncher.service
rm -f /usr/lib/udev/rules.d/60-tudor-libfprint-tod.rules
rm -f /usr/lib/udev/60-tudor-libfprint-tod.rules

echo "Reloading systemd/udev..."
systemctl daemon-reload || true
udevadm control --reload-rules || true
udevadm trigger --subsystem-match=usb --action=change || true
udevadm settle || true

echo
echo "Uninstalled. Enrolled prints remain in /var/lib/fprint."
echo "Remove them manually if needed: sudo rm -rf /var/lib/fprint"
echo "To restore stock packages: sudo pacman -S libfprint fprintd"
