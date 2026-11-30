# Arch Linux en el RedMagic 9S Pro

[English](README.md) · **Español**

Port de **Arch Linux ARM nativo con kernel mainline** (sin chroot y sin Android debajo) al Nubia RedMagic 9S Pro (NX769J, Snapdragon 8 Gen 3 / SM8650).

> **En desarrollo: todavía no se puede instalar Arch con esto.** Hoy el kernel mainline arranca desde la RAM hasta un pequeño sistema de pruebas con consola serie por USB. El sistema de ficheros de Arch es la siguiente fase.

> **Aviso.** Estos pasos pueden dejar el teléfono inservible para siempre, y desbloquearlo borra todos los datos. No se conoce ningún paquete oficial de recuperación para el firmware probado. Lo haces bajo tu responsabilidad.

## Probado en

| | |
|---|---|
| Modelo | RedMagic 9S Pro, **NX769J-EEA** |
| Firmware de stock | RedMagicOS 11.0.5MR1_EU (Android 16) |
| PC | Arch Linux ARM, aarch64 |

Otros modelos, regiones y versiones de firmware están **sin probar**.

## Estado

| Componente | Estado | Notas |
|---|---|---|
| Arranque hasta el espacio de usuario | ✅ | `fastboot boot`, consola serie por USB |
| Batería y carga | ✅ | firmware del ADSP leído de la partición modem del propio teléfono |
| Pantalla y táctil | ✅ | |
| GPU (Adreno 750) | ✅ | necesita el firmware zap de stock |
| Wifi y Bluetooth | ✅ | firmware upstream con el fichero de placa genérico |
| Altavoces, auriculares y micrófono | ✅ | solo AMIC4 da señal limpia |
| Detección del jack al enchufar | ❌ | no llega interrupción con SoundWire suspendido |
| Micrófono de los auriculares | ❌ | solo graba ruido |
| Ventilador | ✅ | controlado por las zonas térmicas |
| Interruptor de juego y gatillos | ✅ | |
| LEDs | ✅ | driver nuevo para el AW22127 |
| Cámara | ❌ | sin empezar |
| Módem (llamadas, datos) | ❌ | necesita servicios del sistema de ficheros raíz |
| Sistema Arch Linux ARM | ❌ | sin empezar |
| Interfaz gráfica (Hyprland o niri) | ❌ | sin empezar |

La mayor parte del hardware se probó cargando módulos a mano en el sistema de pruebas, no en un sistema instalado.

## Estructura del repositorio

| Ruta | Contenido |
|---|---|
| [docs/UNLOCK.es.md](docs/UNLOCK.es.md) | Desbloquear el bootloader desde Linux |
| [docs/ROOT.es.md](docs/ROOT.es.md) | Root con KernelSU (opcional) |
| [docs/INSTALL.es.md](docs/INSTALL.es.md) | Copias, desbloqueo, compilación, arranque de prueba y recuperación |
| [docs/PROGRESS.md](docs/PROGRESS.md) | Bitácora de avance |
| `kernel/` | Parches sobre [linux-perpetua](https://github.com/denialwm/linux-perpetua); commit base en `kernel/BASE` |
| `audio/` | Parche para [audioreach-topology](https://github.com/linux-msm/audioreach-topology) |
| `initramfs/` | Sistema de pruebas |
| `rootfs/` | Ficheros UCM, udev y systemd para el futuro sistema raíz |
| `tools/` | MAC de fábrica, efectos de LEDs, ficheros de placa de ath12k |
| `scripts/` | Mantenimiento del repositorio |

## Qué no se incluye

Ni firmware propietario, ni bootloaders, ni imágenes de arranque, ni copias de particiones. Todo eso se saca de **tu propio teléfono**. No compartas nunca tus copias de `modemst*`, `fsg` o `persist`: contienen tu IMEI y la calibración.

## Créditos

- [linux-perpetua](https://github.com/denialwm/linux-perpetua) (Denial): árbol base y herramientas de arranque.
- [KernelSU](https://github.com/tiann/KernelSU): usado para leer datos del sistema de stock en marcha.
- [bkerler/edl](https://github.com/bkerler/edl): cliente EDL.
- Desarrollado con ayuda de Claude Code.

## Licencia

GPL-2.0 (ver `LICENSE`). Excepciones: el parche de `audio/` es BSD-3-Clause como su proyecto original, y los ficheros UCM de `rootfs/ucm2/` derivan de alsa-ucm-conf (BSD-3-Clause).
