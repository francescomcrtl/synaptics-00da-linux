# Synaptics 06cb:00da Fingerprint Reader on Linux

<p align="center">
  <a href="https://paypal.me/fraxdea0102">
    <img src="https://img.shields.io/badge/Donate-PayPal-00457C?style=for-the-badge&logo=paypal&logoColor=white" alt="Donate with PayPal"/>
  </a>
</p>

> If this project saved you hours of frustration, consider buying me a coffee ☕

Linux support for the **Synaptics 06cb:00da** fingerprint reader (ThinkPad E14/E15 Gen 2 and similar), based on [synaTudor](https://github.com/Popax21/synaTudor) with additional patches to support this specific device.

> **Proprietary files are not included in this repository.** The Lenovo
> `r16sf12w.exe` installer and the Synaptics DLLs extracted from it belong to
> Lenovo/Synaptics. Download the installer yourself and place it in the
> repository root (or pass `SYNA_INSTALLER`); `install.sh` extracts the DLLs
> locally into `windrv/`, which is git-ignored. Do not commit them.
>
> synaTudor is licensed under LGPL-2.1 (see `LICENSE`); libfprint-tod is
> licensed under LGPL (see `third_party/libfprint-tod-COPYING`).

## Tested hardware

| Field | Value |
|-------|-------|
| USB ID | `06cb:00da` |
| Family | VSI 55D |
| Firmware | ROM 10.1 (Jan 17 2020) |
| Tested on | ThinkPad E15 Gen 2 — CachyOS (Arch-based) |
| Also tested on | ThinkPad E14/E15 Gen 2 — Arch Linux, KDE Wayland (`fprintd-enroll` → `enroll-completed`, `fprintd-verify` → `verify-match`) |

## What these patches and scripts add

synaTudor upstream supports `06cb:00be`. These patches extend it to `06cb:00da`:

- **udev rules** — added `06cb:00da` device entry; removed the Arch-absent
  `plugdev` group from the `00da` rule.
- **libfprint-tod** — added `06cb:00da` to the driver device table and fixed
  the udev rule install path (`.../udev/rules.d/`) and file modes (`0644`).
- **`user32.c`** (new file) — Win32 stubs required by the `00da` firmware:
  - `RegisterPowerSettingNotification` → no-op
  - `WTSRegisterSessionNotification` → returns TRUE
- **`reg.c`** — `RegQueryInfoKeyW` stub (firmware queries it at init).
- **`module.c`** — `GetModuleHandleA/W` NULL self-handle and
  `GetModuleHandleExW` `FROM_ADDRESS` lookup; `FreeLibrary` and
  `FreeLibraryAndExitThread` no longer free the shared handle of built-in
  modules during shutdown.
- **`api.h` / `driver.c`** — added `base_addr`/`image_size` fields to
  `winmodule` (required for the address lookup above).
- **`wdf.c` / `wdf/device.c`** — `wdf_func_stub` calling-convention fix
  (`__winfnc`), WDF loader pad stubs and additional WDF device stubs required
  by this firmware.
- **`wdf/object.c`** — `wdf_destroy_obj_list` detaches the list head before
  destroying it, fixing a double-destroy/use-after-free when a WDF object with
  children is destroyed at shutdown.
- **`powrprof.c`** (new file) — `CallNtPowerInformation` and
  `PowerReadACValueIndex`/`PowerReadDCValueIndex` stubs; the v108 driver queries
  `SystemPowerCapabilities` during initialization.
- **`sync.c`** — fixed the `WaitForSingleObject` timeout (`CLOCK_REALTIME` with
  normalized nanoseconds) and closing an event while another thread is still
  waiting on it (no more `pthread_mutex_destroy` abort with `EBUSY`).
- **Local installer handling** — `r16sf12w.exe` (driver v108, includes
  `USB\VID_06CB&PID_00DA`) is downloaded manually, verified by SHA-256 and
  extracted with `innoextract`; the build maps the v108 DLL names to the v104
  names expected by synaTudor. The broken scripted download of `r19fp02w.exe`
  is no longer used.
- **Arch install flow** — builds `libfprint-tod` from the vendored source,
  installs it as a local pacman package, builds and installs patched
  synaTudor, installs `fprintd`, reloads udev, restarts services and runs a
  sensor smoke test.

## Requirements

- Arch Linux x86_64 (with `pacman` and `systemd`); other Arch-based distros or
  systemd distributions may need equivalent package names.
- Device `06cb:00da`: check with `lsusb | grep -i 06cb:00da`.
- **The official `libfprint` package must not be installed** — `libfprint-tod`
  replaces it (`Provides: libfprint=1.95.1`, `libfprint-2.so=2-64`,
  `Conflicts: libfprint`). If `fprintd` is already installed with the stock
  `libfprint`, remove them first:
  ```sh
  sudo pacman -Rns fprintd libfprint
  ```
  If only `libfprint` is installed: `sudo pacman -Rns libfprint`.
- Internet access for `pacman -S fprintd` (the installer installs `fprintd`
  from the repositories) and for cloning synaTudor.
- Build dependencies and tools:
  ```sh
  sudo pacman -S --needed base-devel git meson ninja pkgconf python \
      innoextract glib2 glib2-devel libusb openssl libgusb json-glib \
      libcap libseccomp dbus libgudev pixman systemd-libs libarchive
  ```
  `glib2-devel` provides `glib-mkenums`, `glib-genmarshal` and
  `gdbus-codegen`; `innoextract` extracts the Lenovo installer.

## Preparing the Lenovo installer

Download the original Lenovo `r16sf12w.exe` installer for your model
(Synaptics FingerPrint FM-3551 Driver 1.5.11.3) from Lenovo support. Lenovo
blocks scripted downloads, so this step must be done in a browser. Place it in
the repository root next to `install.sh` and verify it:

```sh
sha256sum r16sf12w.exe
# expected:
# 77a2ae51978038462b6891551d45bd237e27aeb8b56b656a9a17f7b92399c653
```

Or pass its path explicitly:

```sh
sudo SYNA_INSTALLER=/path/to/r16sf12w.exe ./install.sh
```

## Installation

```sh
git clone https://github.com/francescomcrtl/synaptics-00da-linux.git
cd synaptics-00da-linux
# download r16sf12w.exe here (or export SYNA_INSTALLER)
sudo ./install.sh
```

The script will:

1. Check build dependencies and package conflicts.
2. Verify `r16sf12w.exe` by SHA-256 and extract the v108 DLLs locally into
   `windrv/` (git-ignored).
3. Build `libfprint-tod` from `third_party/libfprint-tod-17b3bfd.tar.gz` and
   install it through a local pacman package.
4. Clone synaTudor at pinned commit `31dfdb0`, apply
   `patches/00da-support.patch` and `patches/00da-runtime-fixes.patch`, and
   copy `patches/user32.c`.
5. Build and install synaTudor into `/usr` (`/sbin/tudor/*`,
   `/usr/lib/libfprint-2/tod-1/libtudor_tod.so`, udev/systemd/D-Bus files).
6. Install `fprintd`, reload udev rules, restart `tudor-host-launcher.service`
   and `fprintd.service`.
7. Run a smoke test opening and closing the sensor with
   `/sbin/tudor/tudor_cli` (expect `Smoke test: OK`).

## Enroll and verify a fingerprint

```sh
fprintd-list "$USER"
fprintd-enroll "$USER"
# press the finger 5-8 times until "Enroll result: enroll-completed"
fprintd-verify "$USER"
# expect "Verify result: verify-match (done)"
```

`enroll-retry-scan` between scans is normal. By default
`right-index-finger` is enrolled; use
`fprintd-enroll -f right-middle-finger "$USER"` to choose another finger.

Alternative manual CLI test (writes a temporary database; the invoking user
needs write access):

```sh
sudo tudor_cli /tmp/tudor-test.db -P0x00da -vv
```

CLI commands: `e` — enroll, `v` — verify, `i` — identify, `q` — list,
`w` — delete, `s` — shut down the driver. File `/tmp/tudor-test.db` should be
writable by the user (create it beforehand or run `sudo -E` with
`SUDO_UID`/`SUDO_GID`).

## PAM configuration

The files in `pam/` are **not installed automatically**. Keep a root shell open
before changing PAM; back up the existing files first.

### sudo — fingerprint first, password as fallback

```sh
sudo cp -a /etc/pam.d/sudo /etc/pam.d/sudo.bak
sudo cp pam/sudo /etc/pam.d/sudo
```

### SDDM login screen

```sh
sudo cp -a /etc/pam.d/sddm /etc/pam.d/sddm.bak
sudo cp pam/sddm /etc/pam.d/sddm
```

> **Note on SDDM:** Press Enter on the login screen with an empty password
> field to activate the fingerprint prompt. This is a known SDDM limitation —
> SDDM only starts the PAM conversation when the form is submitted. It is not a
> bug in this driver.

The included PAM files use Arch-style includes (`system-auth`, `pam_faillock`).
On Debian/Ubuntu, prefer `pam-auth-update --enable fprintd` instead.

## Uninstall

```sh
sudo ./uninstall.sh
```

This stops the services, removes `fprintd` and `libfprint-tod`, and removes the
files installed by `ninja install` (not tracked by pacman). Enrolled prints in
`/var/lib/fprint` are preserved; delete them manually if not needed:

```sh
sudo rm -rf /var/lib/fprint
```

To restore stock packages: `sudo pacman -S libfprint fprintd`.

## Troubleshooting

- **`ERROR: Lenovo Synaptics installer not found`**
  Put `r16sf12w.exe` in the repository root or run
  `sudo SYNA_INSTALLER=/path/to/r16sf12w.exe ./install.sh`.
- **`ERROR: unexpected SHA-256`**
  The downloaded installer is not the expected v108 package (`r16sf12w.exe`);
  download it again from Lenovo.
- **`ERROR: innoextract not found` / missing `glib-mkenums`**
  Install `innoextract` and `glib2-devel`.
- **`ERROR: the official 'libfprint' package is installed`**
  Remove stock `fprintd`/`libfprint` (`sudo pacman -Rns fprintd libfprint`) and
  rerun the installer.
- **`fprintd-list` does not show the device**
  ```sh
  lsusb | grep -i 06cb:00da
  systemctl status fprintd.service tudor-host-launcher.service --no-pager
  journalctl -u fprintd.service -u tudor-host-launcher.service -n 100 --no-pager
  ```
  The logs should contain `Initialized tudor driver`, `Opened USB device`,
  `Opened tudor device`, `Sent ready message`. After rebuilding, reload udev:
  `sudo udevadm control --reload-rules && sudo udevadm trigger --subsystem-match=usb --action=change`.
  `fprintd.service` is D-Bus activated and may be `inactive` after ~30 seconds
  of idle time; `fprintd-list` starts it again.
- **`Error opening sensor USB device: -3 [LIBUSB_ERROR_ACCESS]`**
  Run the CLI test as root. For `fprintd`, the device is opened by
  `tudor_host` via `tudor-host-launcher.service`; check that
  `60-tudor-libfprint-tod.rules` is in `/usr/lib/udev/rules.d/` and reload udev.
- **`Tudor host process died! Exit Code 134` / `Unresolved import called!`**
  A Windows API function is unimplemented for your driver version. Build with
  `-DDBGIMPORT=true` to see its name:
  ```sh
  meson setup /tmp/syna-dbg /path/to/synaTudor -DDBGIMPORT=true
  ninja -C /tmp/syna-dbg cli/tudor_cli
  sudo /tmp/syna-dbg/cli/tudor_cli /tmp/dbg.db -P0x00da -vv
  ```
- **`Configuration file ... is marked executable`**
  The installer sets `0644` on installed service/D-Bus/udev files; if copied
  manually:
  ```sh
  sudo chmod 644 /usr/lib/systemd/system/tudor-host-launcher.service \
      /usr/share/dbus-1/system.d/net.reactivated.TudorHostLauncher.conf \
      /usr/lib/udev/rules.d/60-tudor-libfprint-tod.rules
  sudo systemctl daemon-reload
  ```
- **Files on NTFS/FAT are `777`**
  Make scripts executable before installing:
  `chmod +x install.sh uninstall.sh scripts/*.sh`; files installed into `/usr`
  are normalized to `0644`.

## Verified versions / checksums

- Windows driver: `r16sf12w.exe` (Synaptics FingerPrint FM-3551 Driver 1.5.11.3,
  DLL v108, `DriverVer 6.0.32.1108`), device `USB\VID_06CB&PID_00DA`.
  Not included in the repository; hash for verifying your own copy.
- synaTudor: commit `31dfdb0` + francescomcrtl `00da-support.patch` + patches
  in this repository.
- libfprint-tod: `3v1n0/libfprint` branch `tod`, commit `17b3bfd`
  (version `1.95.1+tod1`), vendored in `third_party/`.
- SHA-256 (included repository files are also listed in `SHA256SUMS`):
  - `r16sf12w.exe` (not in repository): `77a2ae51978038462b6891551d45bd237e27aeb8b56b656a9a17f7b92399c653`
  - `synaFpAdapter108.dll` (extracted locally): `fcf12da46b323e02bc5242c568b87f2c77a357e0508781ae34ee373e04e4a4ff`
  - `synaWudfBioUsb108.dll` (extracted locally): `0067b8e879bb489441b97fe5d024f8af7367ce1a07ea432461edc57e45d87344`
  - `libfprint-tod-17b3bfd.tar.gz`: `a02524fa9a9749f2063ce86ec1a1e692115986dba622276d1e70fbec6c14be37`

## Credits

- [synaTudor](https://github.com/Popax21/synaTudor) by **Popax21** — the reverse-engineered Linux driver for Synaptics Tudor fingerprint readers. This project would not exist without it.
- Initial `06cb:00da` patches, reverse engineering work and support by **[francescomcrtl](https://github.com/francescomcrtl)**.
- Runtime/shutdown fixes verified and reported in [issue #4](https://github.com/francescomcrtl/synaptics-00da-linux/issues/4) and [synaTudor issue #65](https://github.com/Popax21/synaTudor/issues/65) by **xxmarkxx8** and other testers.
- Patch development assisted by **[Claude](https://claude.ai)** (Anthropic) — the Windows API stubs, WDF fixes, and debugging were largely worked out with Claude's help.

## License

synaTudor and the patches in this repository are distributed under the GNU
Lesser General Public License v2.1 — see `LICENSE` (the upstream synaTudor
`LICENSE`). `libfprint-tod` is distributed under the GNU LGPL — see
`third_party/libfprint-tod-COPYING` and
`third_party/libfprint-tod-17b3bfd.tar.gz`.
