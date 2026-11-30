# Desbloquear el bootloader desde Linux

[English](UNLOCK.md) · **Español**

> **Borra todos los datos y puede dejar el teléfono inservible para siempre.** Hecho una sola vez, en un NX769J-EEA con RedMagicOS 11.0.5MR1_EU, desde un PC Linux aarch64. No hay paquete de recuperación conocido para ese firmware.

## Cómo funciona

El ABL (bootloader) de producción responde `unknown command` a `fastboot flashing unlock`. Por EDL (modo 9008 de Qualcomm) se sustituye por un ABL de ingeniería que sí lo acepta.

El método publicado en XDA usa el "RM9 Toolbox", una herramienta para Windows. **Aquí no se ejecuta ni se ha portado**: solo se sacan dos ficheros de su zip y se escriben con [bkerler/edl](https://github.com/bkerler/edl), un cliente EDL libre para Linux.

## Qué necesitas

- Batería bien cargada y un cable USB de datos.
- Copia de todo lo que quieras conservar del teléfono.
- En Opciones de desarrollador: **Desbloqueo OEM** y **Depuración USB** activados.
- El zip del RM9 Toolbox (contraseña `xda`). Se publicó en el hilo de XDA del RedMagic 9 Pro, con descarga en `chleb.me/toolbox`. Es un programa cerrado de terceros y el origen del ABL de ingeniería no está declarado. No se distribuye aquí.

## 1. Preparar el PC

```bash
sudo pacman -S --needed android-tools python git unzip
python -m venv ~/edlvenv
~/edlvenv/bin/pip install git+https://github.com/bkerler/edl
```

Probado con edlclient 3.62. Para usar EDL sin root, crea `/etc/udev/rules.d/51-edl.rules`:

```
SUBSYSTEM=="usb", ATTR{idVendor}=="05c6", ATTR{idProduct}=="9008", MODE="0660", GROUP="wheel", TAG+="uaccess"
SUBSYSTEM=="usb", ATTR{idVendor}=="05c6", ATTR{idProduct}=="900e", MODE="0660", GROUP="wheel", TAG+="uaccess"
```

```bash
sudo udevadm control --reload && sudo udevadm trigger
```

## 2. Sacar los dos ficheros

```bash
mkdir -p ~/unlock && cd ~/unlock
unzip -j -P xda /ruta/a/toolbox.zip '*/res/NX769J/firehose' '*/res/NX769J/abl_unlock.elf'
sha256sum firehose abl_unlock.elf
```

Tienen que salir exactamente estos valores. **Si no coinciden, para.**

```
01e4f38fd9ffff2056baffde8123ebe966feb6279f2be71bf831729ba66954d9  firehose
196876875fa02a87f8bec79f0a25d1db33bb3ce006839c15bdedb68a81216e5a  abl_unlock.elf
```

Usa solo los de `NX769J`: el zip trae ficheros de otros muchos modelos.

## 3. Entrar en EDL

```bash
adb reboot edl            # la pantalla se queda negra: es normal
lsusb | grep 05c6:9008
```

Sin Android: teléfono apagado, mantén **Vol+ y Vol−** mientras conectas el USB.

Define este atajo en la misma terminal, dentro de `~/unlock`:

```bash
E() { ~/edlvenv/bin/edl "$@" --memory=ufs --loader=firehose; }
```

Encadena las órdenes sin pausas: si EDL queda inactivo, el teléfono se sale solo.

## 4. Copiar el ABL original (obligatorio)

```bash
E r abl_a abl_a.orig.img --lun=4
E r abl_b abl_b.orig.img --lun=4
sha256sum *.orig.img | tee abl.sha256
```

Comprueba que los dos ficheros existen y no están vacíos, y guarda una copia en otro sitio. Haz también ahora las [demás copias](INSTALL.es.md#4-copias-de-seguridad-antes-de-escribir-nada), sobre todo la de la LUN 5 (IMEI).

## 5. Escribir el ABL de ingeniería

```bash
E w abl_a abl_unlock.elf --lun=4
E w abl_b abl_unlock.elf --lun=4
~/edlvenv/bin/edl reset --loader=firehose    # el "USBError" final es normal
```

## 6. Desbloquear (BORRA TODOS LOS DATOS)

```bash
adb reboot bootloader        # o apagado: Vol− + Power
fastboot flashing unlock     # confirmar en el teléfono con volumen y Power
```

El teléfono se formatea y arranca.

## 7. Comprobar

Vuelve a activar Opciones de desarrollador y Depuración USB.

```bash
adb shell getprop ro.boot.verifiedbootstate    # orange
adb reboot bootloader
fastboot getvar unlocked                       # unlocked: yes
fastboot reboot
```

## Volver al ABL original

**Sin probar.** Con el bootloader desbloqueado, el ABL de producción podría impedir el arranque. Tampoco se ha probado a volver a bloquear: no lo hagas.

```bash
E w abl_a abl_a.orig.img --lun=4
E w abl_b abl_b.orig.img --lun=4
```

## Créditos del método

Según el hilo de XDA: BotchedRPR (toolbox), Renate (herramienta EDL), AuFiN4K y Dadovvv (pruebas y confirmación).
