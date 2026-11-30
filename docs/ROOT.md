# Root with KernelSU

**English** · [Español](ROOT.es.md)

This is **optional**: you do not need it to boot the mainline kernel. In this port it was only used to read data from the stock system (device tree, `iomem`, firmware, sensors).

> Tested on NX769J-EEA with RedMagicOS 11.0.5MR1_EU, kernel `6.1.145-android14`, from an aarch64 Linux PC. Flashing the wrong image can stop Android from booting.

## How it works

KernelSU in **LKM** mode: its module is added to the `init_boot` **of your own phone**. The stock kernel is not touched. Do not use the `init_boot` of another phone or another version.

## Requirements

- [Unlocked bootloader](UNLOCK.md).
- Your original `init_boot`, copied as described in the [backups](INSTALL.md#4-backups-before-writing-anything). It is your way back.
- USB debugging enabled.

## 1. Download KernelSU

From [the KernelSU releases](https://github.com/tiann/KernelSU/releases), version **v3.3.1**:

| File | SHA-256 |
|---|---|
| `ksud-aarch64-unknown-linux-musl` | `2ea47fad00d5d9de4c4affd9e733ef1ba50a9f97c10fe50b767a20fa103d581a` |
| `KernelSU_v3.3.1_32680-release.apk` | `b4a059ace71de2fa65cc7f12b1c58d55fc23ab25e057ee4230ce779742abe450` |

```bash
sha256sum ksud-aarch64-unknown-linux-musl KernelSU_v3.3.1_32680-release.apk
chmod +x ksud-aarch64-unknown-linux-musl
```

That `ksud` is for an aarch64 PC. An x86_64 PC would need a different binary; this is untested.

## 2. Check slot and kernel

```bash
adb shell getprop ro.boot.slot_suffix    # _b
adb shell uname -r                       # 6.1.145-android14...
```

- If your slot is `_a`, use `init_boot_a` in every step.
- The KMI follows from the kernel version: `6.1.x-android14` → `android14-6.1`. If yours differs, change `--kmi`.

## 3. Patch init_boot on the PC

```bash
mkdir -p ~/root-ksu && cd ~/root-ksu
cp /path/to/backup/init_boot_b.img init_boot_b.orig.img
/path/to/ksud-aarch64-unknown-linux-musl boot-patch \
    -b init_boot_b.orig.img --kmi android14-6.1 -o .
mv kernelsu_patched_*.img init_boot_b.ksu.img
ls -l init_boot_b.*.img                  # both the same size (8 MiB)
```

## 4. Flash

```bash
adb reboot bootloader
fastboot getvar unlocked                 # unlocked: yes
fastboot getvar current-slot             # b
fastboot flash init_boot_b init_boot_b.ksu.img
fastboot reboot
```

## 5. Check and install the app

```bash
adb shell cat /proc/modules | grep kernelsu    # kernelsu ... Live
adb install -r KernelSU_v3.3.1_32680-release.apk
```

In the **KernelSU** app, the home screen should show it is working in LKM mode.

## 6. Give root to the adb shell

In the app: **Superuser** → find **Shell** (`com.android.shell`) → enable Superuser.

```bash
adb shell su -c id     # uid=0(root) ... context=u:r:ksu:s0
```

Give root only where needed and review the list now and then. Beware of system apps sharing UID 1000: giving root to one gives it to all of them.

## Example use: data for porting

```bash
adb shell 'su -c "cat /sys/firmware/fdt"'  > fdt.dtb
adb shell 'su -c "cat /proc/iomem"'        > iomem.txt
adb shell 'su -c "cat /proc/cmdline"'      > cmdline.txt
```

Do not publish these files without checking them: they may hold the serial number and MAC addresses.

## Removing root

```bash
adb uninstall me.weishu.kernelsu
adb reboot bootloader
fastboot flash init_boot_b init_boot_b.orig.img
fastboot reboot
```

The bootloader stays unlocked.

## If it does not boot

Powered off, **Vol− + Power** to enter fastboot, then flash `init_boot_b.orig.img`. If it hangs, see [how to get out](INSTALL.md#9-test-boot).

## OTA updates

**Untested.** An update may remove root or fail. Before updating, go back to your original `init_boot`. Afterwards, back up the **new** `init_boot` and repeat steps 2 to 4 with it: never flash the patched image of the previous version. Also note that the unlock and this port's kernel have only been tested on 11.0.5.
