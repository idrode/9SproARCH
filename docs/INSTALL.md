# Guide: from stock Android to booting the mainline kernel

**English** · [Español](INSTALL.es.md)

> **This does not install Arch yet.** It ends in a test userspace running from RAM.
>
> **Permanent brick risk.** Tested only on NX769J-EEA with RedMagicOS 11.0.5MR1_EU. Do not flash older firmware to "recover": anti-rollback may brick the phone for good.

## 1. Prepare the PC

```bash
sudo pacman -S --needed android-tools base-devel bc lz4 zstd python git
python -m venv ~/edlvenv
~/edlvenv/bin/pip install git+https://github.com/bkerler/edl
```

udev rule to use EDL without root, in `/etc/udev/rules.d/51-edl.rules`:

```
SUBSYSTEM=="usb", ATTR{idVendor}=="05c6", ATTR{idProduct}=="9008", MODE="0660", GROUP="wheel", TAG+="uaccess"
SUBSYSTEM=="usb", ATTR{idVendor}=="05c6", ATTR{idProduct}=="900e", MODE="0660", GROUP="wheel", TAG+="uaccess"
```

On the phone, in Developer options, enable **OEM unlocking** and **USB debugging**.

## 2. Third-party files (not included here)

The production ABL rejects `fastboot flashing unlock`. The engineering ABL and firehose programmer used here come from the "RM9 Toolbox" (RedMagic 9 Pro thread on XDA). It is a closed third-party tool: **use it at your own risk** and check that you have the same files:

| File | SHA-256 |
|---|---|
| `toolbox.zip` | `91e1d24d1638d2b7bbb75dacc80f4b15003e62391becb8cb7e2833447847ecf5` |
| `firehose` | `01e4f38fd9ffff2056baffde8123ebe966feb6279f2be71bf831729ba66954d9` |
| `abl_unlock.elf` | `196876875fa02a87f8bec79f0a25d1db33bb3ce006839c15bdedb68a81216e5a` |

## 3. EDL mode

```bash
adb reboot edl            # the screen stays black: this is normal
lsusb | grep 05c6:9008
```

Without Android: with the phone off, hold **Vol+ and Vol−** while plugging in USB.

```bash
E() { ~/edlvenv/bin/edl "$@" --memory=ufs --loader=firehose; }
E printgpt
~/edlvenv/bin/edl reset --loader=firehose   # leave; the final "USBError" is normal
```

Run operations back to back: an idle phone leaves EDL by itself.

## 4. Backups (before writing anything)

| LUN | Contents |
|---|---|
| 0 | `persist`, `misc`, `frp`, `keystore`, `super`, `metadata`, `userdata` |
| 1 / 2 | `xbl_a` / `xbl_b` |
| 3 | `cdt`, `ddr` |
| 4 | A/B firmware: `abl`, `boot`, `init_boot`, `vendor_boot`, `dtbo`, `vbmeta`, `modem`… |
| 5 | `modemst1`, `modemst2`, `fsg`, `fsc` (IMEI and radio calibration) |

```bash
mkdir -p backup/gpt && adb reboot edl
E printgpt > backup/gpt.txt
E gpt backup/gpt --genxml
for l in 5 1 2 3 4; do E rf backup/lun$l.bin --lun=$l; done
E r persist backup/persist.img --lun=0
E r super   backup/super.img   --lun=0     # large (12 GiB), recommended
E r abl_a,abl_b backup/abl_a.img,backup/abl_b.img --lun=4
E r boot_b,init_boot_b backup/boot_b.img,backup/init_boot_b.img --lun=4
(cd backup && sha256sum *.img *.bin > SHA256SUMS)
```

The examples assume the active slot is **b**. Check with `adb shell getprop ro.boot.slot_suffix` and adjust the names.

Keep the backups off the phone and **do not publish them**.

## 5. Unlock the bootloader (ERASES ALL DATA)

```bash
adb reboot edl
E w abl_a abl_unlock.elf --lun=4
E w abl_b abl_unlock.elf --lun=4
~/edlvenv/bin/edl reset --loader=firehose

adb reboot bootloader          # or powered off: Vol− + Power
fastboot flashing unlock       # confirm on the phone
fastboot getvar unlocked       # unlocked: yes
```

## 6. Root with KernelSU (optional)

Only useful to read data from the stock system. It patches **your** `init_boot`:

```bash
ksud boot-patch -b backup/init_boot_b.img --kmi android14-6.1 -o .
adb reboot bootloader
fastboot flash init_boot_b kernelsu_patched_*.img
fastboot reboot
```

## 7. Build the kernel

On an aarch64 PC. Cross-compiling from x86 is untested. `REPO` is your clone of this repository.

```bash
REPO=$PWD/9SproARCH
git init linux-perpetua && cd linux-perpetua
git fetch --depth 1 https://github.com/denialwm/linux-perpetua $(cat $REPO/kernel/BASE)
git switch -c redmagic/9spro FETCH_HEAD
git am $REPO/kernel/patches/*.patch

ARCH=arm64 devices/config nx769j ../build-nx769j
make ARCH=arm64 O=../build-nx769j -j$(nproc) Image modules
cd ..
```

Tested with GCC 16.1.

## 8. Make the images

```bash
KBUILD=$PWD/build-nx769j GEN_INIT_CPIO=$PWD/build-nx769j/usr/gen_init_cpio \
    $REPO/initramfs/build.sh $PWD/initramfs-out

linux-perpetua/devices/boot/android-gki boot backup/boot_b.img \
    build-nx769j/arch/arm64/boot/Image boot-test.img
linux-perpetua/devices/boot/android-gki init_boot backup/init_boot_b.img \
    initramfs-out/initramfs-nx769j.cpio.lz4 init_boot-test.img
```

Details that matter:

- The kernel goes in `boot` and the ramdisk in `init_boot` (8 MB at most).
- The initramfs must be **legacy LZ4**; with gzip it does not boot.

## 9. Test boot

The kernel boots from RAM, but the ramdisk is read from the partition: **you have to write `init_boot_b`**. While the test one is there, Android will not boot properly.

```bash
adb reboot bootloader
fastboot flash init_boot_b init_boot-test.img
fastboot boot boot-test.img
```

After a few seconds `/dev/ttyACM0` appears (USB `1d6b:0104`). Connect with, for example, `picocom /dev/ttyACM0` (group `uucp`).

The test userspace only loads the ADSP modules (battery). Load the rest by hand, with their firmware.

**Back to Android** (from the console, `reboot-bootloader`):

```bash
fastboot flash init_boot_b backup/init_boot_b.img    # or your KernelSU image
fastboot reboot
```

**If it hangs:** with USB plugged in, hold Vol+ + Vol− + Power; when the screen goes black, release only Power and the phone enters fastboot.

## 10. Firmware

None is distributed here. Paths relative to `/lib/firmware`:

| File | Source |
|---|---|
| `qcom/sm8650/nubia/nx769j/adsp*`, `cdsp*`, `modem*`, `*.jsn` | the phone's `modem` partition (`image/`) |
| `qcom/sm8650/nubia/nx769j/gen70900_zap.mbn` | stock `vendor` |
| `qcom/sm8650/nubia/nx769j/aw882xx_acf.bin` | stock `vendor` (speakers) |
| `qcom/sm8650/nubia/nx769j/aw9620x_reg_0.bin`, `_1.bin` | stock `vendor` (triggers) |
| `qcom/gen70900_sqe.fw`, `qcom/gmu_gen70900.bin` | `linux-firmware` |
| `ath12k/WCN7850/hw2.0/*` | `linux-firmware` |
| `qcom/sm8650/SM8650-NX769J-tplg.bin` | build it with the patch in `audio/` on the commit in `audio/BASE` |

The stock Wi-Fi BDF and firmware **do not work** with ath12k: use the `linux-firmware` ones.

## 11. Recovery

| Symptom | What to do |
|---|---|
| Bootloop after flashing `init_boot` | enter fastboot and flash your `init_boot_b.img` again |
| Another firmware partition is broken | restore it from your backup, with fastboot or EDL |
| No fastboot either (`05c6:9008` shows up) | restore through EDL |
| No network or no IMEI | restore your `lun5.bin` |

```bash
(cd backup && sha256sum -c SHA256SUMS)     # always before writing
adb reboot edl
E w init_boot_b backup/init_boot_b.img --lun=4
E w persist     backup/persist.img     --lun=0
E ws 0          backup/lun5.bin        --lun=5   # whole LUN 5, only from YOUR phone
```
