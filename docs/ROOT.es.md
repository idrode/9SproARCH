# Root con KernelSU

[English](ROOT.md) · **Español**

Es **opcional**: no hace falta para arrancar el kernel mainline. En este port solo sirvió para leer datos del sistema de stock (device tree, `iomem`, firmwares, sensores).

> Probado en NX769J-EEA con RedMagicOS 11.0.5MR1_EU, kernel `6.1.145-android14`, desde un PC Linux aarch64. Flashear una imagen equivocada puede impedir que Android arranque.

## Cómo funciona

KernelSU en modo **LKM**: se añade su módulo al `init_boot` **de tu propio teléfono**. El kernel de stock no se toca. No uses el `init_boot` de otro teléfono ni de otra versión.

## Requisitos

- [Bootloader desbloqueado](UNLOCK.es.md).
- Tu `init_boot` original, copiado como se indica en las [copias de seguridad](INSTALL.es.md#4-copias-de-seguridad-antes-de-escribir-nada). Es tu forma de volver atrás.
- Depuración USB activada.

## 1. Descargar KernelSU

De [las releases de KernelSU](https://github.com/tiann/KernelSU/releases), versión **v3.3.1**:

| Fichero | SHA-256 |
|---|---|
| `ksud-aarch64-unknown-linux-musl` | `2ea47fad00d5d9de4c4affd9e733ef1ba50a9f97c10fe50b767a20fa103d581a` |
| `KernelSU_v3.3.1_32680-release.apk` | `b4a059ace71de2fa65cc7f12b1c58d55fc23ab25e057ee4230ce779742abe450` |

```bash
sha256sum ksud-aarch64-unknown-linux-musl KernelSU_v3.3.1_32680-release.apk
chmod +x ksud-aarch64-unknown-linux-musl
```

Ese `ksud` es para un PC aarch64. En un PC x86_64 haría falta otro binario; no se ha probado.

## 2. Comprobar slot y kernel

```bash
adb shell getprop ro.boot.slot_suffix    # _b
adb shell uname -r                       # 6.1.145-android14...
```

- Si tu slot es `_a`, usa `init_boot_a` en todos los pasos.
- El KMI sale de la versión del kernel: `6.1.x-android14` → `android14-6.1`. Si la tuya es otra, cambia `--kmi`.

## 3. Parchear init_boot en el PC

```bash
mkdir -p ~/root-ksu && cd ~/root-ksu
cp /ruta/a/backup/init_boot_b.img init_boot_b.orig.img
/ruta/a/ksud-aarch64-unknown-linux-musl boot-patch \
    -b init_boot_b.orig.img --kmi android14-6.1 -o .
mv kernelsu_patched_*.img init_boot_b.ksu.img
ls -l init_boot_b.*.img                  # los dos del mismo tamaño (8 MiB)
```

## 4. Flashear

```bash
adb reboot bootloader
fastboot getvar unlocked                 # unlocked: yes
fastboot getvar current-slot             # b
fastboot flash init_boot_b init_boot_b.ksu.img
fastboot reboot
```

## 5. Comprobar e instalar la app

```bash
adb shell cat /proc/modules | grep kernelsu    # kernelsu ... Live
adb install -r KernelSU_v3.3.1_32680-release.apk
```

En la app **KernelSU**, la pantalla de inicio debe indicar que funciona en modo LKM.

## 6. Dar root a la shell de adb

En la app: **Superusuario** → buscar **Shell** (`com.android.shell`) → activar Superusuario.

```bash
adb shell su -c id     # uid=0(root) ... context=u:r:ksu:s0
```

Da root solo a lo imprescindible y revisa la lista de vez en cuando. Cuidado con las apps del sistema que comparten el UID 1000: darle root a una se lo da a todas.

## Ejemplo de uso: datos para portar

```bash
adb shell 'su -c "cat /sys/firmware/fdt"'  > fdt.dtb
adb shell 'su -c "cat /proc/iomem"'        > iomem.txt
adb shell 'su -c "cat /proc/cmdline"'      > cmdline.txt
```

No publiques estos ficheros sin revisarlos: pueden llevar el número de serie y las MAC.

## Quitar el root

```bash
adb uninstall me.weishu.kernelsu
adb reboot bootloader
fastboot flash init_boot_b init_boot_b.orig.img
fastboot reboot
```

El bootloader sigue desbloqueado.

## Si no arranca

Apagado, **Vol− + Power** para entrar en fastboot, y flashea `init_boot_b.orig.img`. Si se queda colgado, ver [cómo salir](INSTALL.es.md#9-arranque-de-prueba).

## Actualizaciones OTA

**No probado.** Una actualización puede quitar el root o fallar. Antes de actualizar, vuelve a tu `init_boot` original. Después, haz copia del **nuevo** `init_boot` y repite los pasos 2 a 4 con él: nunca flashees el parcheado de la versión anterior. Ten en cuenta además que el desbloqueo y el kernel de este port solo se han probado en 11.0.5.
