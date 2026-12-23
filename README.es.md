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
| Arranque hasta el espacio de usuario | ✅ | kernel en `boot_b`, initramfs propio en `init_boot_b`; consola serie por USB |
| Batería y carga | ✅ | firmware del ADSP leído de la partición modem del propio teléfono |
| Pantalla y táctil | ✅ | |
| GPU (Adreno 750) | ✅ | necesita el firmware zap de stock |
| Wifi y Bluetooth | ✅ | firmware upstream con el fichero de placa genérico; MAC de fábrica; audio por Bluetooth (A2DP) |
| Altavoces, auriculares y micrófono | ✅ | PipeWire + UCM; solo AMIC4 da señal limpia (se ofrece como fuente mono) |
| Detección del jack al enchufar | ❌ | no llega interrupción con SoundWire suspendido |
| Micrófono de los auriculares | ❌ | solo graba ruido |
| Ventilador | ✅ | controlado por las zonas térmicas |
| Interruptor de juego y gatillos | ✅ | |
| LEDs | ✅ | driver nuevo para el AW22127 |
| Cámara | ❌ | sin empezar |
| Módem: datos móviles | ✅ | rmtfs (solo lectura) + tqftpserv + IPA + ModemManager; datos como respaldo de la wifi |
| Módem: SMS | 🟡 | Mensajes propia ([apps/telefono](apps/telefono/README.md)) con un ModemManager parcheado; con Chatty, enviar y recibir funcionan con el teléfono despierto, sin probar suspendido |
| Módem: llamadas | 🟡 | Teléfono propia ([apps/telefono](apps/telefono/README.md)), sin probar aún con una llamada real; con GNOME Calls: 3G (sin VoLTE), audio en los dos sentidos; sin cancelación de eco; ver [audio/voice](audio/voice/README.md) |
| Sistema Arch Linux ARM | ✅ | instalado en `userdata`, arranca solo |
| Carga con el teléfono apagado | ✅ | pantalla apagada, LED de carga, se apaga al desenchufar, pulsación larga del botón para arrancar |
| Interfaz gráfica | 🟡 | Hyprland + capa de teléfono con Quickshell: barra de estado, ajustes rápidos, cajón de apps, dock, gestos táctiles, selección de texto estilo Termux (tiradores, menú copiar / pegar); teclado en pantalla; inicio de sesión y bloqueo táctiles (PIN de la SIM, PIN de bloqueo, contraseña); notificaciones y pantalla de llamada entrante |
| Apps Android | ✅ | Droidloom (sin servicios de Google): Firefox y Telegram para Android como ventanas; `nx769j-apk-update` las actualiza desde Linux |
| Sensores y rotación | ✅ | por el ADSP (hexagonrpcd + iio-sensor-proxy) |
| Huella (bajo la pantalla) | ✅ | desbloquea en unos 0,3 s; app de confianza de Goodix en QTEE sin Android, servicio propio en Rust; la app y la calibración salen de tu propio teléfono; ver [fingerprint](fingerprint/README.md) |
| Suspensión y apagado | ✅ | suspensión por inactividad, el tráfico wifi lo despierta (WoWLAN), vuelve a dormir si se despierta con la pantalla apagada; apagar apaga de verdad (`nx769j-pshold`) |

El hardware se probó primero en el sistema de pruebas y ahora funciona en el Arch instalado.

## Estructura del repositorio

| Ruta | Contenido |
|---|---|
| [docs/UNLOCK.es.md](docs/UNLOCK.es.md) | Desbloquear el bootloader desde Linux |
| [docs/ROOT.es.md](docs/ROOT.es.md) | Root con KernelSU (opcional) |
| [docs/INSTALL.es.md](docs/INSTALL.es.md) | Copias, desbloqueo, compilación, arranque de prueba y recuperación |
| [docs/PROGRESS.md](docs/PROGRESS.md) | Bitácora de avance |
| `kernel/` | Parches sobre [linux-perpetua](https://github.com/denialwm/linux-perpetua); commit base en `kernel/BASE` |
| `audio/` | Parche para [audioreach-topology](https://github.com/linux-msm/audioreach-topology) |
| `initramfs/` | Initramfs: arranca Arch desde `userdata`, con consola de rescate por USB |
| `rootfs/` | Ficheros para el sistema Arch (systemd, udev, UCM, PipeWire, pantalla de inicio de sesión, capa de teléfono, Hyprland, teclado en pantalla, sensores); ver [rootfs/README.md](rootfs/README.md) |
| `tools/` | MAC de fábrica, efectos de LEDs, ficheros de placa de ath12k |
| `scripts/` | Mantenimiento del repositorio |

## Qué no se incluye

Ni firmware propietario, ni bootloaders, ni imágenes de arranque, ni copias de particiones. Todo eso se saca de **tu propio teléfono**. No compartas nunca tus copias de `modemst*`, `fsg` o `persist`: contienen tu IMEI y la calibración.

## Créditos

- [linux-perpetua](https://github.com/denialwm/linux-perpetua) (Denial): árbol base y herramientas de arranque.
- [phonewave](https://github.com/denialwm/phonewave) (Denial, MIT): el método del audio de llamada, `voicegen` y el UCM de llamada.
- [KernelSU](https://github.com/tiann/KernelSU): usado para leer datos del sistema de stock en marcha.
- [bkerler/edl](https://github.com/bkerler/edl): cliente EDL.
- Desarrollado con ayuda de Claude Code.

## Licencia

GPL-2.0 (ver `LICENSE`). Excepciones: el parche de `audio/` es BSD-3-Clause como su proyecto original, y los ficheros UCM de `rootfs/ucm2/` derivan de alsa-ucm-conf (BSD-3-Clause).
