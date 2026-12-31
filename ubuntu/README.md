# Ubuntu 26.04 LTS: ThinkPad E14 Gen 2 (Intel, 20TA)

Tested with USB `06cb:00da`, Ubuntu libfprint `1:1.95.1+tod1-0ubuntu2`,
fprintd `1.94.5-4` and GDM `50.1-0ubuntu0.1`. This is an experimental
system-wide TOD plugin for this USB ID only.

| Hardware test | Observed result |
| --- | --- |
| Enroll, then verify via fprintd | Registered finger accepted; another finger rejected |
| Verify after suspend/resume | Passed; automatic screen locking on suspend was not confirmed |
| Manually lock GNOME and unlock | Finger accepted |
| GDM after cold boot | Fingerprint opened the user session on both attempts. GNOME Shell aborted in the first session and returned to the greeter; the second login persisted. Cause of the crash not established. |

GDM used Ubuntu's existing `gdm-fingerprint` stack. No changes to PAM were
needed. A password-protected GNOME login keyring can still prompt for its
password. Keep password login after boot to unlock it automatically; unlocking
the screen later by fingerprint does not relock the keyring.

On 2026-11-24, polkit fingerprint and password-fallback authentication passed
in the same boot using `/etc/pam.d/polkit-1` containing
`auth sufficient pam_fprintd.so max-tries=1 timeout=10` before
`@include common-auth`. This local override does not affect `sudo`; direct
`fprintd` verification also passed. An earlier attempt failed with a USB
transfer timeout and a Tudor host abort. Retrying recovered without changes,
so it is unclear whether the transient fault was polkit-specific.

## Optional: polkit-only fingerprint authentication

Keep Ubuntu's default PAM profile if you want `sudo` to continue requiring a
password. If `/etc/pam.d/polkit-1` already exists, preserve it and review
its rules separately. Otherwise copy `/usr/lib/pam.d/polkit-1` to
`/etc/pam.d/polkit-1` and insert the `auth sufficient` line above immediately
before `@include common-auth`. Do not replace the remaining polkit rules.
Check the distro's current default file first; service names and control flags
can differ between releases.

This configuration tries the fingerprint once for up to 10 seconds. A failed
or timed-out attempt falls through to `common-auth`; password and fingerprint
are serial in a PAM stack, not simultaneous. Test both with a harmless
authorization (for example `pkexec --disable-internal-agent /usr/bin/true` in
a desktop session). Do not use that example as a test of which authentication
method was used: success alone does not distinguish them.

To revert, remove `/etc/pam.d/polkit-1` only if created above and otherwise
unmodified. The distribution default in `/usr/lib/pam.d/polkit-1`
takes effect again. Removing this file does not remove fingerprints or undo
sensor pairing. No service restart is normally needed for a new PAM request.

## Experimental recovery build (0.2~local1)

The table above describes 0.1~local1. The new build includes the USB
cancellation change from [jayfiro's PR 75](https://github.com/Popax21/synaTudor/pull/75)
and [resume fixes from PR 76](https://github.com/Popax21/synaTudor/pull/76),
plus the verify retry from [murdokoja-max's PR 80](https://github.com/Popax21/synaTudor/pull/80).
`recovery.patch` cancels pending libusb transfers under the pipe lock instead
of saving request pointers across callbacks, and limits recovery to one
extra attempt per verification. The sandbox additionally allows `restart_syscall` (also from PR 80; added after
the hardware tests below). The initialization delay is unchanged.

On the E14 Gen 2, the first run rejected both the unregistered and enrolled
finger. On a repeat run the unregistered finger was rejected and the enrolled
finger matched on the first attempt both before and after `VerifyStop`.
The same host survived the cancellation (`0x800703e3`) without a USB timeout.
This tests one cancellation cycle, not long-term reliability.

On Ubuntu 26.04 with GDM `50.3-0ubuntu0.2`, `systemctl suspend` initially
left the session unlocked after a 30 s GNOME Shell inhibitor timeout.
Ubuntu's separate `org.gnome.desktop.screensaver ubuntu-lock-on-suspend`
setting was false despite `lock-enabled` being true. After enabling it
manually, suspend began in 1.75 s and the screen locked. On that run the
sensor was ready 3.72 s after kernel resume (3.48 s of driver initialization)
and the first match was logged at 4.36 s. This includes user response time;
it does not establish a driver speedup. The package does not set GNOME preferences.

Keep the previous local `.deb` for rollback. For an upgrade, stop `fprintd`
and `tudor-host-launcher` before installing, with no pending authentication.
Repeat the verification tests below, then cancel a pending verification and
immediately try again with the enrolled finger. Repeat after suspend. Compare
the launcher journal for USB timeouts and host exits, not just match results.
To revert, stop both services again and use `sudo apt install --no-remove
--allow-downgrades /absolute/path/to/previous.deb`, then repeat the reload
and trigger commands below.

## Build and inspect

Install `build-essential binutils git meson ninja-build pkg-config innoextract wget
libusb-1.0-0-dev libssl-dev libfprint-2-tod-dev libgusb-dev libjson-glib-dev
libcap-dev libseccomp-dev libglib2.0-dev libdbus-1-dev libudev-dev systemd-dev`.
Then run `bash ubuntu/build.sh` **as your normal user**. It prints the path to a
local `.deb`; it does not install anything. To use a previously downloaded
Lenovo installer, set `LENOVO_INSTALLER` to its absolute path.

The build uses the [Ubuntu combined patch](https://github.com/Mandi-steph/synaptics-06cb-00da-ubuntu),
including francescomcrtl's patches and xxmarkxx8's [v108 and shutdown fixes](https://github.com/francescomcrtl/synaptics-00da-linux/issues/4),
and [synaTudor PR 67](https://github.com/Popax21/synaTudor/pull/67).
The final patch follows the [E14 Gen 2 report](https://github.com/Popax21/synaTudor/issues/57#issuecomment-6549698449):
handle WM_QUIT and notification cleanup, install the udev rules in `rules.d`,
and match only the device supported by the embedded v108 driver.
The download hash is from [Lenovo's manifest](https://download.lenovo.com/pccbbs/mobiles/r16sf12w_2004_2_.xml).
Do not upload the generated package: it contains Lenovo DLLs.

## Install and test

Verify your password login first. Opening the device may change its pairing;
removing the package does not undo pairing. Inspect the package with
`dpkg-deb -c /absolute/path/to/package.deb` and check for pre-existing Tudor
files before installing. Do not overlay a previous manual installation.

```sh
sudo apt install --no-remove /absolute/path/to/package.deb
sudo systemctl daemon-reload
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=usb --attr-match=idVendor=06cb --attr-match=idProduct=00da
fprintd-list "$USER"
fprintd-enroll -f right-index-finger
fprintd-verify -f right-index-finger
```

Verify both a non-matching and a matching finger. The launcher is D-Bus
activated; it does not need `systemctl enable`. Test manual screen unlock
and a fresh GDM login separately. Do not copy the Arch PAM examples.

To uninstall, run `sudo bash ubuntu/uninstall.sh`. It removes the local
package via apt, preserving pairing data, fingerprints and PAM settings.
