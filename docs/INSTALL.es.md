# Guía: de Android de stock a arrancar el kernel mainline

[English](INSTALL.md) · **Español**

> **Todavía no instala Arch.** Termina en un sistema de pruebas que corre en RAM.
>
> **Riesgo de brick permanente.** Probado solo en NX769J-EEA con RedMagicOS 11.0.5MR1_EU. No flashees firmware antiguo para "recuperar": el anti-rollback puede bloquear el teléfono definitivamente.

## 1. Preparar el PC

```bash
sudo pacman -S --needed android-tools base-devel bc lz4 zstd python git
python -m venv ~/edlvenv
~/edlvenv/bin/pip install git+https://github.com/bkerler/edl
```

Regla udev para usar EDL sin root, en `/etc/udev/rules.d/51-edl.rules`:

```
SUBSYSTEM=="usb", ATTR{idVendor}=="05c6", ATTR{idProduct}=="9008", MODE="0660", GROUP="wheel", TAG+="uaccess"
SUBSYSTEM=="usb", ATTR{idVendor}=="05c6", ATTR{idProduct}=="900e", MODE="0660", GROUP="wheel", TAG+="uaccess"
```

En el teléfono, en Opciones de desarrollador, activa **Desbloqueo OEM** y **Depuración USB**.

## 2. Ficheros de terceros (no incluidos aquí)

El ABL de producción rechaza `fastboot flashing unlock`. Se usó el ABL de ingeniería y el programador firehose que vienen en el "RM9 Toolbox" (hilo XDA del RedMagic 9 Pro). Es una herramienta cerrada de terceros: **úsala bajo tu responsabilidad** y comprueba que tienes los mismos ficheros:

| Fichero | SHA-256 |
|---|---|
| `toolbox.zip` | `91e1d24d1638d2b7bbb75dacc80f4b15003e62391becb8cb7e2833447847ecf5` |
| `firehose` | `01e4f38fd9ffff2056baffde8123ebe966feb6279f2be71bf831729ba66954d9` |
| `abl_unlock.elf` | `196876875fa02a87f8bec79f0a25d1db33bb3ce006839c15bdedb68a81216e5a` |

## 3. Modo EDL

```bash
adb reboot edl            # la pantalla se queda negra: es normal
lsusb | grep 05c6:9008
```

Sin Android: teléfono apagado, mantén **Vol+ y Vol−** mientras conectas el USB.

```bash
E() { ~/edlvenv/bin/edl "$@" --memory=ufs --loader=firehose; }
E printgpt
~/edlvenv/bin/edl reset --loader=firehose   # salir; el "USBError" final es normal
```

Encadena las operaciones sin pausas: si EDL queda inactivo, el teléfono se sale solo.

## 4. Copias de seguridad (antes de escribir nada)

| LUN | Contenido |
|---|---|
| 0 | `persist`, `misc`, `frp`, `keystore`, `super`, `metadata`, `userdata` |
| 1 / 2 | `xbl_a` / `xbl_b` |
| 3 | `cdt`, `ddr` |
| 4 | Firmware A/B: `abl`, `boot`, `init_boot`, `vendor_boot`, `dtbo`, `vbmeta`, `modem`… |
| 5 | `modemst1`, `modemst2`, `fsg`, `fsc` (IMEI y calibración de radio) |

```bash
mkdir -p backup/gpt && adb reboot edl
E printgpt > backup/gpt.txt
E gpt backup/gpt --genxml
for l in 5 1 2 3 4; do E rf backup/lun$l.bin --lun=$l; done
E r persist backup/persist.img --lun=0
E r super   backup/super.img   --lun=0     # grande (12 GiB), recomendable
E r abl_a,abl_b backup/abl_a.img,backup/abl_b.img --lun=4
E r boot_b,init_boot_b backup/boot_b.img,backup/init_boot_b.img --lun=4
(cd backup && sha256sum *.img *.bin > SHA256SUMS)
```

Los ejemplos suponen que el slot activo es **b**. Compruébalo con `adb shell getprop ro.boot.slot_suffix` y adapta los nombres.

Guarda las copias fuera del teléfono y **no las publiques**.

## 5. Desbloquear el bootloader (BORRA TODOS LOS DATOS)

```bash
adb reboot edl
E w abl_a abl_unlock.elf --lun=4
E w abl_b abl_unlock.elf --lun=4
~/edlvenv/bin/edl reset --loader=firehose

adb reboot bootloader          # o apagado: Vol− + Power
fastboot flashing unlock       # confirmar en el teléfono
fastboot getvar unlocked       # unlocked: yes
```

## 6. Root con KernelSU (opcional)

Solo sirve para leer datos del sistema de stock. Se parchea **tu** `init_boot`:

```bash
ksud boot-patch -b backup/init_boot_b.img --kmi android14-6.1 -o .
adb reboot bootloader
fastboot flash init_boot_b kernelsu_patched_*.img
fastboot reboot
```

## 7. Compilar el kernel

En un PC aarch64. La compilación cruzada desde x86 está sin probar. `REPO` es tu clon de este repositorio.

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

Probado con GCC 16.1.

## 8. Crear las imágenes

```bash
KBUILD=$PWD/build-nx769j GEN_INIT_CPIO=$PWD/build-nx769j/usr/gen_init_cpio \
    $REPO/initramfs/build.sh $PWD/initramfs-out

linux-perpetua/devices/boot/android-gki boot backup/boot_b.img \
    build-nx769j/arch/arm64/boot/Image boot-test.img
linux-perpetua/devices/boot/android-gki init_boot backup/init_boot_b.img \
    initramfs-out/initramfs-nx769j.cpio.lz4 init_boot-test.img
```

Detalles que importan:

- El kernel va en `boot` y el ramdisk en `init_boot` (máximo 8 MB).
- El initramfs tiene que ser **LZ4 legacy**; con gzip no arranca.

## 9. Arranque de prueba

El kernel arranca desde RAM, pero el ramdisk se lee de la partición: **hay que escribir `init_boot_b`**. Mientras esté escrito el de pruebas, Android no arrancará bien.

```bash
adb reboot bootloader
fastboot flash init_boot_b init_boot-test.img
fastboot boot boot-test.img
```

A los pocos segundos aparece `/dev/ttyACM0` (USB `1d6b:0104`). Entra con, por ejemplo, `picocom /dev/ttyACM0` (grupo `uucp`).

El sistema de pruebas solo carga los módulos del ADSP (batería). El resto se carga a mano, con sus firmwares.

**Volver a Android** (desde la consola, `reboot-bootloader`):

```bash
fastboot flash init_boot_b backup/init_boot_b.img    # o tu imagen con KernelSU
fastboot reboot
```

**Si se cuelga:** con el USB conectado, mantén Vol+ + Vol− + Power; cuando la pantalla se ponga negra, suelta solo Power y entrarás en fastboot.

## 10. Firmwares

Ninguno se distribuye aquí. Rutas relativas a `/lib/firmware`:

| Fichero | De dónde sale |
|---|---|
| `qcom/sm8650/nubia/nx769j/adsp*`, `cdsp*`, `modem*`, `*.jsn` | partición `modem` del teléfono (`image/`) |
| `qcom/sm8650/nubia/nx769j/gen70900_zap.mbn` | `vendor` de stock |
| `qcom/sm8650/nubia/nx769j/aw882xx_acf.bin` | `vendor` de stock (altavoces) |
| `qcom/sm8650/nubia/nx769j/aw9620x_reg_0.bin`, `_1.bin` | `vendor` de stock (gatillos) |
| `qcom/gen70900_sqe.fw`, `qcom/gmu_gen70900.bin` | `linux-firmware` |
| `ath12k/WCN7850/hw2.0/*` | `linux-firmware` |
| `qcom/sm8650/SM8650-NX769J-tplg.bin` | se compila con el parche de `audio/` sobre el commit de `audio/BASE` |

El BDF y el firmware wifi de stock **no funcionan** con ath12k: usa los de `linux-firmware`.

## 11. Recuperación

| Síntoma | Qué hacer |
|---|---|
| Bootloop tras flashear `init_boot` | entrar en fastboot y volver a flashear tu `init_boot_b.img` |
| Falla otra partición de firmware | restaurarla desde tu copia, por fastboot o EDL |
| Ni fastboot (aparece `05c6:9008`) | restaurar por EDL |
| Sin red o sin IMEI | restaurar tu `lun5.bin` |

```bash
(cd backup && sha256sum -c SHA256SUMS)     # siempre antes de escribir
adb reboot edl
E w init_boot_b backup/init_boot_b.img --lun=4
E w persist     backup/persist.img     --lun=0
E ws 0          backup/lun5.bin        --lun=5   # LUN 5 entera, solo la de TU teléfono
```
