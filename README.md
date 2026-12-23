# Arch Linux on the RedMagic 9S Pro

**English** · [Español](README.es.md)

Port of **native Arch Linux ARM with a mainline kernel** (no chroot, no Android underneath) to the Nubia RedMagic 9S Pro (NX769J, Snapdragon 8 Gen 3 / SM8650).

> **Work in progress: you cannot install Arch with this yet.** Today the mainline kernel boots from RAM into a small test userspace with a USB serial console. The Arch root filesystem is the next phase.

> **Warning.** These steps can permanently brick your phone and unlocking erases all data. No official recovery package is known for the tested firmware. You do this at your own risk.

## Tested on

| | |
|---|---|
| Model | RedMagic 9S Pro, **NX769J-EEA** |
| Stock firmware | RedMagicOS 11.0.5MR1_EU (Android 16) |
| Host PC | Arch Linux ARM, aarch64 |

Other models, regions and firmware versions are **untested**.

## Status

| Component | State | Notes |
|---|---|---|
| Boot to userspace | ✅ | kernel in `boot_b`, own initramfs in `init_boot_b`; serial console over USB |
| Battery and charging | ✅ | ADSP firmware read from the phone's own modem partition |
| Display and touchscreen | ✅ | |
| GPU (Adreno 750) | ✅ | needs the zap firmware from stock |
| Wi-Fi and Bluetooth | ✅ | upstream firmware with the generic board file; factory MAC addresses; Bluetooth audio (A2DP) |
| Speakers, headphones, microphone | ✅ | PipeWire + UCM; only AMIC4 gives a clean signal (offered as a mono source) |
| Jack hot-plug detection | ❌ | no interrupt while SoundWire is suspended |
| Headset microphone | ❌ | records noise only |
| Fan | ✅ | driven by the thermal zones |
| Game switch and shoulder triggers | ✅ | |
| LEDs | ✅ | new AW22127 driver |
| Camera | ❌ | not started |
| Modem: mobile data | ✅ | rmtfs (read only) + tqftpserv + IPA + ModemManager; data as a fallback behind Wi-Fi |
| Modem: SMS | 🟡 | our own Mensajes ([apps/telefono](apps/telefono/README.md)) with a patched ModemManager; with Chatty, sending and receiving work with the phone awake, not tested while suspended |
| Modem: calls | 🟡 | our own Teléfono ([apps/telefono](apps/telefono/README.md)), not tried with a real call yet; with GNOME Calls: 3G (no VoLTE), audio both ways; no echo cancellation; see [audio/voice](audio/voice/README.md) |
| Arch Linux ARM root filesystem | ✅ | installed in `userdata`, boots on its own |
| Off-mode charging | ✅ | screen off, charge LED, powers off when unplugged, long power key press boots |
| Graphical shell | 🟡 | Hyprland + Quickshell phone shell: status bar, quick settings, app drawer, dock, touch gestures, Termux-style text selection (handles, copy / paste menu); on-screen keyboard; touch login and lock screen (SIM PIN, lock PIN, password); notifications and incoming call screen |
| Android apps | ✅ | Droidloom (no Google services): Firefox and Telegram for Android as windows; `nx769j-apk-update` updates them from Linux |
| Sensors and rotation | ✅ | through the ADSP (hexagonrpcd + iio-sensor-proxy) |
| Fingerprint (under the display) | ✅ | unlocks the lock screen in about 0.3 s; Goodix trusted app in QTEE without Android, own service in Rust; the app and the calibration come from your own phone; see [fingerprint](fingerprint/README.md) |
| Suspend and power off | ✅ | idle suspend, Wi-Fi traffic wakes it (WoWLAN), back to sleep when woken with the screen off; power off really powers off (`nx769j-pshold`) |

The hardware was first tested in the test userspace and now works on the installed Arch system.

## Repository layout

| Path | Contents |
|---|---|
| [docs/UNLOCK.md](docs/UNLOCK.md) | Unlocking the bootloader from Linux |
| [docs/ROOT.md](docs/ROOT.md) | Root with KernelSU (optional) |
| [docs/INSTALL.md](docs/INSTALL.md) | Backups, unlock, build, test boot, recovery |
| [docs/PROGRESS.md](docs/PROGRESS.md) | Progress log |
| `kernel/` | Patches on top of [linux-perpetua](https://github.com/denialwm/linux-perpetua); base commit in `kernel/BASE` |
| `audio/` | Patch for [audioreach-topology](https://github.com/linux-msm/audioreach-topology) |
| `initramfs/` | Initramfs: boots Arch from `userdata`, with a USB serial rescue shell |
| `rootfs/` | Files for the Arch root filesystem (systemd, udev, UCM, PipeWire, login screen, phone shell, Hyprland, on-screen keyboard, sensors); see [rootfs/README.md](rootfs/README.md) |
| `tools/` | Factory MAC addresses, LED effects, ath12k board files, `thicken-icons.py` (bolder symbolic icons) |
| `scripts/` | Repository maintenance |

## Not included

No proprietary firmware, bootloaders, boot images or partition dumps. You take those from **your own phone**. Never share your `modemst*`, `fsg` or `persist` dumps: they hold your IMEI and calibration data.

## Credits

- [linux-perpetua](https://github.com/denialwm/linux-perpetua) (Denial), the base tree and its boot tools.
- [phonewave](https://github.com/denialwm/phonewave) (Denial, MIT): the call audio method, `voicegen` and the call UCM.
- [KernelSU](https://github.com/tiann/KernelSU), used to read data from the running stock system.
- [bkerler/edl](https://github.com/bkerler/edl), the EDL client.
- Developed with the help of Claude Code.

## Licence

GPL-2.0 (see `LICENSE`). Exceptions: the patch in `audio/` is BSD-3-Clause like its upstream, and the UCM files in `rootfs/ucm2/` derive from alsa-ucm-conf (BSD-3-Clause); `VoiceCall.conf` and `audio/voice/` derive from Phonewave (MIT, `audio/voice/LICENSE.phonewave`).
