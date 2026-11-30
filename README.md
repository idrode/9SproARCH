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
| Boot to userspace | ✅ | `fastboot boot`, serial console over USB |
| Battery and charging | ✅ | ADSP firmware read from the phone's own modem partition |
| Display and touchscreen | ✅ | |
| GPU (Adreno 750) | ✅ | needs the zap firmware from stock |
| Wi-Fi and Bluetooth | ✅ | upstream firmware with the generic board file |
| Speakers, headphones, microphone | ✅ | only AMIC4 gives a clean signal |
| Jack hot-plug detection | ❌ | no interrupt while SoundWire is suspended |
| Headset microphone | ❌ | records noise only |
| Fan | ✅ | driven by the thermal zones |
| Game switch and shoulder triggers | ✅ | |
| LEDs | ✅ | new AW22127 driver |
| Camera | ❌ | not started |
| Modem (calls, data) | ❌ | needs userspace services from the root filesystem |
| Arch Linux ARM root filesystem | ❌ | not started |
| Graphical shell (Hyprland or niri) | ❌ | not started |

Most hardware was tested by loading modules by hand in the test userspace, not on an installed system.

## Repository layout

| Path | Contents |
|---|---|
| [docs/UNLOCK.md](docs/UNLOCK.md) | Unlocking the bootloader from Linux |
| [docs/ROOT.md](docs/ROOT.md) | Root with KernelSU (optional) |
| [docs/INSTALL.md](docs/INSTALL.md) | Backups, unlock, build, test boot, recovery |
| [docs/PROGRESS.md](docs/PROGRESS.md) | Progress log |
| `kernel/` | Patches on top of [linux-perpetua](https://github.com/denialwm/linux-perpetua); base commit in `kernel/BASE` |
| `audio/` | Patch for [audioreach-topology](https://github.com/linux-msm/audioreach-topology) |
| `initramfs/` | Test userspace |
| `rootfs/` | UCM, udev and systemd files for the future root filesystem |
| `tools/` | Factory MAC addresses, LED effects, ath12k board files |
| `scripts/` | Repository maintenance |

## Not included

No proprietary firmware, bootloaders, boot images or partition dumps. You take those from **your own phone**. Never share your `modemst*`, `fsg` or `persist` dumps: they hold your IMEI and calibration data.

## Credits

- [linux-perpetua](https://github.com/denialwm/linux-perpetua) (Denial), the base tree and its boot tools.
- [KernelSU](https://github.com/tiann/KernelSU), used to read data from the running stock system.
- [bkerler/edl](https://github.com/bkerler/edl), the EDL client.
- Developed with the help of Claude Code.

## Licence

GPL-2.0 (see `LICENSE`). Exceptions: the patch in `audio/` is BSD-3-Clause like its upstream, and the UCM files in `rootfs/ucm2/` derive from alsa-ucm-conf (BSD-3-Clause).
