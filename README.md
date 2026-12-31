# Synaptics 06cb:00da Fingerprint Reader on Linux

<p align="center">
  <a href="https://paypal.me/fraxdea0102">
    <img src="https://img.shields.io/badge/Donate-PayPal-00457C?style=for-the-badge&logo=paypal&logoColor=white" alt="Donate with PayPal"/>
  </a>
</p>

> If this project saved you hours of frustration, consider buying me a coffee ☕

Linux support for the **Synaptics 06cb:00da** fingerprint reader (ThinkPad E15 Gen 2 and similar), based on [synaTudor](https://github.com/Popax21/synaTudor) with additional patches to support this specific device.

## Tested hardware

For **Ubuntu 26.04 on ThinkPad E14 Gen 2**, see the separate [Ubuntu build, test results and removal instructions](ubuntu/README.md).

| Field | Value |
|-------|-------|
| USB ID | `06cb:00da` |
| Family | VSI 55D |
| Firmware | ROM 10.1 (Jan 17 2020) |
| Tested on | ThinkPad E15 Gen 2 — CachyOS (Arch-based) |

## What these patches add

synaTudor upstream supports `06cb:00be`. The numbered files in [`patches/`](patches) add `06cb:00da` and fix bugs that show up with it. They are applied in order on a pinned synaTudor commit; each file names its author and source.

| Patch | What it does |
|-------|--------------|
| `0001` | `06cb:00da` device IDs and the Win32/WDF functions its driver needs |
| `0002` | Power management stubs, use-after-free fixes at shutdown, udev rule in the right directory |
| `0003` | Correct timeouts, clocks and string conversion; duplicate enrollment no longer kills the host |
| `0004`, `0007` | Really cancel pending USB transfers |
| `0005` | Reopen the sensor after suspend |
| `0006` | Recover from an aborted capture (`0x800703e3`); allow `restart_syscall`, which killed the host on resume |
| `0008` | Clean end of the driver's message loop |
| `0009` | Use Lenovo's `r16sf12w.exe` (driver v108, the one that lists `00DA`) and check its SHA-256 |

## Requirements

An x86_64 distro with systemd, `fprintd` and a **TOD** build of libfprint (`libfprint-2-tod-1.pc`).

**Arch / CachyOS**: libfprint-tod is in the AUR and replaces the stock `libfprint`.

```bash
sudo pacman -S --needed base-devel git meson innoextract wget libusb openssl libgusb json-glib libcap libseccomp fprintd
# then install libfprint-tod from the AUR, e.g.
paru -S libfprint-tod
```

**Ubuntu 26.04**: see [`ubuntu/`](ubuntu) to build a local `.deb`.

**Debian 13**: there is no TOD package, so libfprint has to be built first. See these community guides: [damspada](https://github.com/damspada/synaptics-06cb-00da-debian), [JonatasSC](https://github.com/JonatasSC/validity-00da/blob/main/INSTALL-DEBIAN.md).

## Installation

```bash
git clone https://github.com/francescomcrtl/synaptics-00da-linux.git
cd synaptics-00da-linux
./install.sh
```

Run it as your normal user, **not** with `sudo`: it builds in `./build` and asks for sudo only to install. Use `./install.sh --build-only` to check that it compiles without installing.

If Lenovo refuses the download, get [`r16sf12w.exe`](https://download.lenovo.com/pccbbs/mobiles/r16sf12w.exe) with a browser and run:

```bash
SYNA_INSTALLER=/path/to/r16sf12w.exe ./install.sh
```

**Updating from an older version**: `git pull` and run `./install.sh` again. `/opt/synaTudor` is no longer used and can be deleted.

To remove everything: `sudo ./uninstall.sh`

## Enroll your fingerprint

```bash
fprintd-enroll
fprintd-verify
```

## PAM configuration

> **The files in `pam/` are for Arch-based distros only.** On Debian/Ubuntu they would break `sudo`: use `sudo pam-auth-update --enable fprintd` instead.
>
> Keep a root shell open while you change PAM files, and back up the originals.

### sudo — fingerprint first, password as fallback

```bash
sudo cp pam/sudo /etc/pam.d/sudo
```

### SDDM login screen

```bash
sudo cp pam/sddm /etc/pam.d/sddm
```

> **Note on SDDM:** Press Enter on the login screen with an empty password field to activate the fingerprint prompt. This is a known SDDM limitation — SDDM only starts the PAM conversation when the form is submitted. It is not a bug in this driver.

### Plasma Login Manager

```bash
sudo cp pam/plasmalogin /etc/pam.d/plasmalogin
```

Password first; press Enter with an empty field to use the fingerprint.

## Troubleshooting

```bash
journalctl -b -u tudor-host-launcher -u fprintd
```

Please attach that output when opening an issue, with your distro and laptop model.

To test the sensor without fprintd (use a scratch data file, and stop fprintd first):

```bash
sudo systemctl stop fprintd tudor-host-launcher
sudo /sbin/tudor/tudor_cli /tmp/tudor-test.db -P0x00da
```

## Credits

- [synaTudor](https://github.com/Popax21/synaTudor) by **Popax21** — the reverse-engineered Linux driver for Synaptics Tudor fingerprint readers. This project would not exist without it.
- Patches, reverse engineering work, and `06cb:00da` support by **[francescomcrtl](https://github.com/francescomcrtl)**
- Fixes by **[xxmarkxx8](https://github.com/xxmarkxx8)**, **[AlexCoder23](https://github.com/AlexCoder23)**, **[digitalesIch](https://github.com/digitalesIch)**, **[Mandi-steph](https://github.com/Mandi-steph)**, and the authors of synaTudor PRs [67](https://github.com/Popax21/synaTudor/pull/67) (Luc Fauvel), [75](https://github.com/Popax21/synaTudor/pull/75), [76](https://github.com/Popax21/synaTudor/pull/76) (jayfiro) and [80](https://github.com/Popax21/synaTudor/pull/80) (murdokoja-max)
- Patch development assisted by **[Claude](https://claude.ai)** (Anthropic) — the Windows API stubs, WDF fixes, and debugging were largely worked out with Claude's help

## License

LGPL-2.1, same as synaTudor. See [LICENSE](LICENSE). The Lenovo/Synaptics driver is proprietary and is not included here.
