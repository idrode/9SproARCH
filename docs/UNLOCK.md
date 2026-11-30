# Unlocking the bootloader from Linux

**English** · [Español](UNLOCK.es.md)

> **This erases all data and can permanently brick the phone.** Done only once, on an NX769J-EEA with RedMagicOS 11.0.5MR1_EU, from an aarch64 Linux PC. No recovery package is known for that firmware.

## How it works

The production ABL (bootloader) answers `unknown command` to `fastboot flashing unlock`. Through EDL (Qualcomm 9008 mode) it is replaced with an engineering ABL that accepts it.

The method published on XDA uses the "RM9 Toolbox", a Windows tool. **It is neither run nor ported here**: only two files are taken out of its zip and written with [bkerler/edl](https://github.com/bkerler/edl), an open-source EDL client for Linux.

## What you need

- A well charged battery and a USB data cable.
- A copy of everything you want to keep from the phone.
- In Developer options: **OEM unlocking** and **USB debugging** enabled.
- The RM9 Toolbox zip (password `xda`). It was published in the RedMagic 9 Pro thread on XDA, downloaded from `chleb.me/toolbox`. It is closed third-party software and the origin of the engineering ABL is not stated. It is not distributed here.

## 1. Prepare the PC

```bash
sudo pacman -S --needed android-tools python git unzip
python -m venv ~/edlvenv
~/edlvenv/bin/pip install git+https://github.com/bkerler/edl
```

Tested with edlclient 3.62. To use EDL without root, create `/etc/udev/rules.d/51-edl.rules`:

```
SUBSYSTEM=="usb", ATTR{idVendor}=="05c6", ATTR{idProduct}=="9008", MODE="0660", GROUP="wheel", TAG+="uaccess"
SUBSYSTEM=="usb", ATTR{idVendor}=="05c6", ATTR{idProduct}=="900e", MODE="0660", GROUP="wheel", TAG+="uaccess"
```

```bash
sudo udevadm control --reload && sudo udevadm trigger
```

## 2. Extract the two files

```bash
mkdir -p ~/unlock && cd ~/unlock
unzip -j -P xda /path/to/toolbox.zip '*/res/NX769J/firehose' '*/res/NX769J/abl_unlock.elf'
sha256sum firehose abl_unlock.elf
```

You must get exactly these values. **If they do not match, stop.**

```
01e4f38fd9ffff2056baffde8123ebe966feb6279f2be71bf831729ba66954d9  firehose
196876875fa02a87f8bec79f0a25d1db33bb3ce006839c15bdedb68a81216e5a  abl_unlock.elf
```

Use only the `NX769J` ones: the zip carries files for many other models.

## 3. Enter EDL

```bash
adb reboot edl            # the screen stays black: this is normal
lsusb | grep 05c6:9008
```

Without Android: with the phone off, hold **Vol+ and Vol−** while plugging in USB.

Define this shortcut in the same terminal, inside `~/unlock`:

```bash
E() { ~/edlvenv/bin/edl "$@" --memory=ufs --loader=firehose; }
```

Run the commands back to back: an idle phone leaves EDL by itself.

## 4. Back up the original ABL (mandatory)

```bash
E r abl_a abl_a.orig.img --lun=4
E r abl_b abl_b.orig.img --lun=4
sha256sum *.orig.img | tee abl.sha256
```

Check that both files exist and are not empty, and keep a copy elsewhere. Make the [other backups](INSTALL.md#4-backups-before-writing-anything) now too, above all LUN 5 (IMEI).

## 5. Write the engineering ABL

```bash
E w abl_a abl_unlock.elf --lun=4
E w abl_b abl_unlock.elf --lun=4
~/edlvenv/bin/edl reset --loader=firehose    # the final "USBError" is normal
```

## 6. Unlock (ERASES ALL DATA)

```bash
adb reboot bootloader        # or powered off: Vol− + Power
fastboot flashing unlock     # confirm on the phone with volume and Power
```

The phone formats itself and boots.

## 7. Check

Enable Developer options and USB debugging again.

```bash
adb shell getprop ro.boot.verifiedbootstate    # orange
adb reboot bootloader
fastboot getvar unlocked                       # unlocked: yes
fastboot reboot
```

## Going back to the original ABL

**Untested.** With the bootloader unlocked, the production ABL might stop the phone from booting. Relocking has not been tested either: do not do it.

```bash
E w abl_a abl_a.orig.img --lun=4
E w abl_b abl_b.orig.img --lun=4
```

## Credits for the method

According to the XDA thread: BotchedRPR (toolbox), Renate (EDL tool), AuFiN4K and Dadovvv (testing and confirmation).
