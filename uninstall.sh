#!/bin/bash
# Remove the files installed by install.sh. Packages, enrolled fingerprints,
# sensor pairing data and PAM files are left alone.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "Run as root: sudo $0" >&2
    exit 1
fi

TOD_DIR="$(pkg-config --variable=tod_driversdir libfprint-2-tod-1 2>/dev/null || true)"

systemctl stop fprintd.service tudor-host-launcher.service 2>/dev/null || true
systemctl disable tudor-host-launcher.service 2>/dev/null || true
rm -f /sbin/tudor/{tudor_cli,tudor_host,tudor_host_launcher,libtudor.so}
rmdir /sbin/tudor 2>/dev/null || true
rm -f "${TOD_DIR:-/usr/lib/libfprint-2/tod-1}/libtudor_tod.so"
rm -f /usr/lib/systemd/system/tudor-host-launcher.service
rm -f /usr/share/dbus-1/system.d/net.reactivated.TudorHostLauncher.conf
rm -f /usr/share/dbus-1/system-services/net.reactivated.TudorHostLauncher.service
rm -f /usr/lib/udev/rules.d/60-tudor-libfprint-tod.rules /usr/lib/udev/60-tudor-libfprint-tod.rules
systemctl daemon-reload
udevadm control --reload-rules

echo "Removed. Kept: /var/lib/fprint (fingerprints) and /var/lib/tudor (sensor pairing)."
echo "If you added pam_fprintd.so to files in /etc/pam.d, you can remove those lines now."
