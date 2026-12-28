# ThinkPad X1 Carbon 6th Gen — Synaptics `06cb:009a` fingerprint reader on Linux

![Status: working](https://img.shields.io/badge/status-working-brightgreen)
![Fingerprint: Synaptics 06cb:009a](https://img.shields.io/badge/fingerprint-Synaptics%2006cb%3A009a-blue)
![Platform: Arch / EndeavourOS](https://img.shields.io/badge/platform-Arch%20%2F%20EndeavourOS-1793d1)
[![AUR: libfprint-2-tod1-synaptics009a](https://img.shields.io/badge/AUR-libfprint--2--tod1--synaptics009a-1793d1)](https://aur.archlinux.org/packages/libfprint-2-tod1-synaptics009a)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

Getting the fingerprint reader working on a **Lenovo ThinkPad X1 Carbon 6th Gen** running **EndeavourOS / Arch Linux**, using the community native `libfprint-2-tod1` driver.

**Status: working — enrollment + `verify-match` confirmed.** Includes the extra one-time steps needed for a sensor whose flash was still blank/unpaired (which the AUR driver's own setup script does not handle).

---

## Hardware / OS tested

| Item | Value |
|---|---|
| Laptop | Lenovo ThinkPad X1 Carbon 6th Gen (`product_version`: `ThinkPad X1 Carbon 6th`) |
| Machine type | `20KGS40214` |
| BIOS | `N23ET65W (1.40)`, 2019-07-02 |
| CPU | Intel Core i5-8350U (4 cores / 8 threads) |
| Fingerprint reader | Synaptics `06cb:009a` — "Metallica MIS Touch Fingerprint Reader" |
| Sensor family | Synaptics/Validity "Prometheus" / VCSFW, match-on-chip, TLS 1.2 encrypted link |
| Sensor flash | Winbond `W25Q80B` (1 MiB) |
| OS | EndeavourOS (Arch-based), kernel `7.3.6-arch1-1` |
| Desktop | KDE Plasma on Wayland (PAM via `system-auth` / `sudo`) |
| Driver stack | `fprintd 1.94.5-2`, `libfprint-tod-git 1.95.1+tod1-1`, `libfprint-2-tod1-synaptics009a 0.1.0-6` |
| Tested | 2026-12-28 |

> **Hardware scope:** These notes target the Synaptics `06cb:009a` reader on Arch-based systems. The same sensor is used in ThinkPad T480/T480s/X280/P52s and X1 Carbon 6th Gen, so the approach should apply to those too — but only the X1C6 `20KGS40214` above was tested. Steps 2 (flash pairing) and 5 (DB2 storage init) are only needed on a blank/unpaired sensor; the pairing helper refuses to reformat an already-partitioned flash, so existing Windows fingerprints are not wiped by re-running it.

---

## Why it doesn't work out of the box

1. **Upstream `libfprint` does not support `06cb:009a`.** Its hwdb lists the ID under known-unsupported devices; `fprintd-enroll` just says `No devices available`.
2. The working path is a community AUR package, [`libfprint-2-tod1-synaptics009a`](https://aur.archlinux.org/packages/libfprint-2-tod1-synaptics009a), loaded by the TOD-enabled `libfprint-tod-git` fork.
3. **That driver assumes the sensor was already initialized** (normally by Lenovo's Windows driver or by `python-validity`):
   - Flash partition 1 must contain host-sensor TLS pairing credentials.
   - Flash partition 2 must contain the QMatcher firmware extension (`6_07f_lenovo_mis_qm.xpfwext`).
   - The DB2 fingerprint database must contain the `StgWindsor` storage container.

Our unit had **completely blank flash (0 partitions)**, so the packaged `sudo synaptics009a-setup` failed immediately:

```
Sensor command 0x40 (StoragePartRead) returned non-OK status 0x04af (SecurityOrDbError)
Firmware upload failed: Sensor command 0x06 (SecurityInitOrWriteEnable) failed with status 0x04aa
```

After pairing there were three more issues to work around:

- **Race in `synaptics009a-setup`**: `synaptics009a-upload-fwext --check` reboots the sensor on exit, and the script immediately opens it again → `Synaptics sensor 06cb:009a not found on USB bus`. Stopping `fprintd` also reboots the sensor (`atexit` reboot), so the scripts here always **wait for USB re-enumeration** between steps.
- **Enrollment failed at commit** with `Db2GetStorage (0x4b) → 0x04b3 (ObjectNotFound)`: fresh flash had no `StgWindsor` storage container. Creating it via `python-validity`'s DB helper fixed it.
- **First verify failed** (`verify-no-match`) because the test press was only ~76 ms; a firm ~1 second press produced `verify-match` immediately.

---

## What we did (overview)

1. **Installed the AUR driver** (`libfprint-2-tod1-synaptics009a`), which pulls `libfprint-tod-git` and `fprintd`.
2. **Paired the blank sensor** using `python-validity`'s `init_flash()` logic from a temporary source checkout + venv (we did **not** install `python-validity`/`open-fprintd`, because they conflict with `fprintd`). This formatted the flash partition table and wrote TLS host pairing credentials.
3. **Uploaded the firmware extension** to flash partition 2 with `synaptics009a-upload-fwext`, waiting for the sensor reboot.
4. **Generated host calibration** with `synaptics009a-calibrate` (sensor uncovered), waiting for the reboot.
5. **Created the DB2 storage container** `StgWindsor` using `python-validity`'s DB code through the TLS session.
6. **Started `fprintd`, enrolled `right-index-finger`, verified** with `fprintd-verify`.

PAM was already configured on this system:

- `/etc/pam.d/system-auth`: `auth sufficient pam_fprintd.so`
- `/etc/pam.d/sudo`: `auth sufficient pam_fprintd.so`

so fingerprint auth now works for `sudo`, SDDM/login and lock screen, with password fallback intact.

---

## Quick start

**Prerequisites**

- Arch-based system with an AUR helper (`yay` or `paru`), `git`, `python` (venv), and internet access.
- Run as your **normal desktop user** (not root). The scripts call `sudo` where needed and `yay` refuses to run as root.
- Keep your password login working.
- The scripts are short and readable — review them before running. They stop/start `fprintd`, install an AUR package, and (only if the sensor flash reports **0 partitions**) format the sensor flash and write TLS pairing credentials. Steps 2 and 5 use a temporary `python-validity` checkout in `/tmp/thinkpad-06cb009a-fp`; `python-validity` is **not** installed as a system package/daemon.

```bash
git clone https://github.com/MrLukeSmith/thinkpad-x1-carbon-6-fingerprint-linux.git
cd thinkpad-x1-carbon-6-fingerprint-linux
./scripts/setup.sh
```

The script asks for confirmation, then walks through the six steps. During calibration keep your hands off the reader; during enrollment press firmly 12 times (hold ~1 second, vary angle); then verify.

**Already have the packages and just want to run a single step?** Run the numbered scripts individually:

```bash
./scripts/01-install-packages.sh   # AUR install
./scripts/02-pair-sensor.sh        # one-time blank-flash pairing (safe: skips if partitioned)
./scripts/03-upload-firmware.sh    # firmware extension -> partition 2
./scripts/04-calibrate.sh          # host calibration
./scripts/05-init-db.sh            # create StgWindsor DB storage
./scripts/06-enroll-verify.sh      # start fprintd, enroll, verify
./scripts/doctor.sh                # read-only diagnostic summary
```

Each step is idempotent where possible: pairing refuses to reformat a partitioned flash, calibration skips if the calibration file exists, firmware upload skips if the extension is already loaded, DB init skips if `StgWindsor` exists, and enrollment is skipped if fingerprints are already enrolled.

> Steps 2–5 intentionally leave `fprintd` stopped while the sensor is being worked on (each sensor reboot releases it); step 6 starts it again. If you run intermediate steps individually, finish with `scripts/06-enroll-verify.sh` or `sudo systemctl start fprintd`.

---

## How the scripts work

| Script | What it does |
|---|---|
| `scripts/01-install-packages.sh` | `yay/paru -S --needed libfprint-2-tod1-synaptics009a`; verifies `libfprint-tod-git` and `fprintd`. |
| `scripts/02-pair-sensor.sh` | Creates `/tmp/thinkpad-06cb009a-fp/venv` (pyusb + cryptography) and clones `python-validity` at pinned commit `a6bbc21dce7b8b3c3cd92378a0b2579a2fb45920`; runs `helpers/pair_sensor.py` as root. Stops `fprintd`, resets USB, sends pre-TLS init, checks flash partitions; if 0 partitions, runs `init_flash()` to format + pair. |
| `scripts/03-upload-firmware.sh` | Stops `fprintd`, waits for sensor, runs `synaptics009a-upload-fwext /usr/share/libfprint-2-tod1-synaptics009a/6_07f_lenovo_mis_qm.xpfwext`, waits for re-enumeration. |
| `scripts/04-calibrate.sh` | Stops `fprintd`, waits, runs `synaptics009a-calibrate --output /var/lib/fprint/.synaptics_06cb_009a_calib.bin`, waits. |
| `scripts/05-init-db.sh` | Stops `fprintd`, waits, runs `helpers/init_db.py` to open TLS and create `StgWindsor` if missing. |
| `scripts/06-enroll-verify.sh` | Starts `fprintd`, waits, enrolls `right-index-finger` if none enrolled, then prompts up to 3 verify attempts. |
| `scripts/doctor.sh` | Prints OS, DMI model, USB ID, package versions, service state, enrolled prints, PAM lines and recent `fprintd` log. |

The Python helpers under `scripts/helpers/` import `python-validity` from the temp clone; they are not installed as a system package or daemon.

---

## Manual commands (what actually fixed each problem)

If you prefer to understand/reproduce without the wrapper scripts, run these from the repo root. The helpers expect the temporary environment `/tmp/thinkpad-06cb009a-fp` (venv + pinned `python-validity` checkout), which `scripts/02-pair-sensor.sh` creates — run that once first, or let it do step 2 for you.

### 1. Install

```bash
yay -S --needed libfprint-2-tod1-synaptics009a
```

### 2. Pair uninitialized flash

After stopping `fprintd` and waiting for the sensor:

```bash
# final helper worked like: sudo /tmp/thinkpad-06cb009a-fp/venv/bin/python \
#   scripts/helpers/pair_sensor.py /tmp/thinkpad-06cb009a-fp/python-validity
```

Key sequence in the helper:
- open USB device, `dev.reset()`, reopen
- `01` (RomInfo), `19` (GetConfig), `4302` (GetFwextInfo), `0x06` init blob, and clean-slate init blob when fwext is absent
- read `3e` (GetFlashInfo); blank flash returned 0 partitions
- call `python-validity`'s `init_flash()`: `reset_blob`, RSA-signed partition table `0x4f` with the 009a layout/signature, ECDH/TLS pairing, erase partitions, write TLS cert/keys to partition 1, reboot

Result in logs:
```
INFO: Flash was not initialized yet. Formatting...
INFO: Detected Flash IC: W25Q80B, 1048576 bytes
Sensor rebooted after pairing (expected).
```

### 3. Firmware extension

```bash
sudo systemctl stop fprintd; sleep 5   # wait until 06cb:009a re-enumerates
sudo synaptics009a-upload-fwext /usr/share/libfprint-2-tod1-synaptics009a/6_07f_lenovo_mis_qm.xpfwext
# wait for sensor to re-enumerate again
```

This wrote 198,016 bytes to partition 2.

### 4. Calibration

```bash
sudo install -d -m 0700 /var/lib/fprint
sudo synaptics009a-calibrate --output /var/lib/fprint/.synaptics_06cb_009a_calib.bin
# sensor must be uncovered; 13,440 bytes written; sensor reboots
```

### 5. Create `StgWindsor`

```bash
sudo /tmp/thinkpad-06cb009a-fp/venv/bin/python \
  scripts/helpers/init_db.py /tmp/thinkpad-06cb009a-fp/python-validity
```

### 6. Enroll + verify

```bash
sudo systemctl start fprintd
fprintd-enroll -f right-index-finger
fprintd-verify
```

Press flat and firmly, hold ~1 second, lift. Vary the angle between enrollment presses.

---

## Verification / daily use

```bash
fprintd-list "$USER"       # shows enrolled fingers
fprintd-verify             # expect: Verify result: verify-match
sudo -v                    # should offer fingerprint auth before password
./scripts/doctor.sh        # full status summary
```

Useful logs:

```bash
journalctl -u fprintd -b --no-pager | tail -50
systemctl status fprintd
lsusb -d 06cb:009a
```

---

## Troubleshooting

| Symptom / log | Meaning / fix |
|---|---|
| `fprintd-enroll`: `No devices available` | Driver not loaded/installed, or wrong libfprint build. Confirm `pacman -Q libfprint-tod-git libfprint-2-tod1-synaptics009a` and `libfprint-git` is **not** installed. |
| `No devices available` after a system update | A `libfprint` / `libfprint-git` package update may have replaced `libfprint-tod-git`. Check `pacman -Q libfprint-tod-git libfprint libfprint-git`; reinstall `libfprint-tod-git` and `libfprint-2-tod1-synaptics009a`. |
| `0x04af` / `StoragePartRead` / `0x04aa` on setup | Sensor flash is unpaired/blank. Run `scripts/02-pair-sensor.sh`. |
| `unpack requires a buffer of 14 bytes` (or `FlashInfo` crash) | Some blank-flash units return a short 2-byte response to `GetFlashInfo`; see [python-validity #272](https://github.com/uunicorn/python-validity/issues/272) / [PR #290](https://github.com/uunicorn/python-validity/pull/290) for the workaround. A suspend/resume cycle can also change the flash reply state. |
| `Synaptics USB sensor 06cb:009a not found on bus` | Sensor is mid-reboot/re-enumeration after `fprintd` stop, firmware upload or calibration. Wait for `lsusb -d 06cb:009a` and retry / use these scripts. |
| `Db2GetStorage (0x4b) ... 0x04b3 (ObjectNotFound)` | `StgWindsor` missing on fresh flash. Run `scripts/05-init-db.sh`. |
| `verify-no-match` on a quick tap | Press firmer and hold ~1 second. The failed attempt here was a 76 ms capture. |
| Sensor disappears / timeouts | USB autosuspend. The package installs `/usr/lib/udev/rules.d/60-synaptics-009a.rules` (`power/control=on`); verify it exists and `udevadm control --reload-rules`. |
| Enrolled but never matches | Delete and re-enroll: `fprintd-delete "$USER"` then `scripts/06-enroll-verify.sh`. Keep sensor clean/dry; calibrate with sensor uncovered. |

---

## Enabling fingerprint for sudo/login

If `/etc/pam.d/system-auth` and `/etc/pam.d/sudo` already contain `auth sufficient pam_fprintd.so`, nothing more is needed. Otherwise the AUR package ships a helper:

```bash
sudo synaptics009a-pam          # adds pam_fprintd to /etc/pam.d/system-auth
sudo synaptics009a-pam --undo   # removes it
```

Keep password fallback available. Note `sufficient` means a match skips password; a failure or cancel falls through to password. On a personal laptop this is usually fine; know the trade-off.

---

## Removing it

```bash
sudo synaptics009a-pam --undo          # if you enabled it with that helper
sudo systemctl stop fprintd
yay -Rns libfprint-2-tod1-synaptics009a
rm -rf /tmp/thinkpad-06cb009a-fp       # temporary python-validity checkout + venv
# optional: sudo rm -rf /var/lib/fprint   # cached pairing/calibration; fprintd recreates the dir
# optional: reinstall stock libfprint if you want stock fprintd back
```

Sensor flash (firmware, pairing, calibration and enrolled templates) remains on the reader; that is harmless. You can also restore stock packages with `sudo pacman -S libfprint fprintd`.

---

## Caveats

- This is a **community / AUR driver**, not upstream-supported `libfprint`; it depends on `libfprint-tod-git` (a TOD fork) and closed Synaptics firmware extracted from Lenovo's Windows driver package (`nz3gf07w.exe`).
- Tested on one X1 Carbon 6th Gen running EndeavourOS. Other X1C6 units, BIOS states, or distros may differ, especially whether the flash is already paired (e.g. if Windows was previously used, step 2 may be skipped).
- Updates to `libfprint`/`fprintd` or AUR rebuilds can break the TOD driver; after fingerprint-related updates check `pacman -Q libfprint-tod-git` and `fprintd-list "$USER"`.
- On the tested machine, `libfprint-2-tod1-xps9300-bin` (an unrelated Goodix driver for a Dell XPS 9300) was also installed. Other `libfprint-2-tod1-*` plugins are harmless as long as they don't conflict; only `libfprint-2-tod1-synaptics009a` is used for this sensor.

---

## Credits

- [`hustles/libfprint-2-tod1-synaptics009a`](https://github.com/hustles/libfprint-2-tod1-synaptics009a) — AUR packaging of the native TOD driver plus firmware/calibration helpers.
- [`blackandcold/t480s-fingerprint-driver-for-linux`](https://github.com/blackandcold/t480s-fingerprint-driver-for-linux) / original t480s driver work.
- [`uunicorn/python-validity`](https://github.com/uunicorn/python-validity) — reverse-engineered Synaptics/Validity protocol, used here only for one-time pairing and DB2 storage initialization.
- [`libfprint`](https://fprint.freedesktop.org/) / `fprintd` and the `libfprint-tod` fork.
- Relevant upstream notes: [python-validity issue #272](https://github.com/uunicorn/python-validity/issues/272) (Python 3.14/libusb quirks), [libfprint merge request !626](https://gitlab.freedesktop.org/libfprint/libfprint/-/merge_requests/626) (open native Validity support work).

---

## Contributing / reporting issues

This repo documents one working configuration, not an upstream driver. If it helps on another `06cb:009a` ThinkPad (T480/T480s/X280/P52s/etc.), issues or PRs with your laptop model, distro/kernel, and `./scripts/doctor.sh` output (redact serial numbers) are welcome.

## License

MIT — see [LICENSE](LICENSE). Scripts are provided as-is, without warranty; use at your own risk.
