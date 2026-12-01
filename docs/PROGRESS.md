# Progress / Avance

Newest first. / Lo más reciente primero.

## 2026-12-01
- **EN:** Off-mode charging (systemd generator on `androidboot.mode=charger`). Bluetooth in Arch: factory address at boot, headphones over A2DP. Audio with PipeWire: UCM capture fixed to two channels, mono microphone source. Modem: IPA enabled, rmtfs (read only) and tqftpserv as services, ModemManager, mobile data as a fallback behind Wi-Fi. Touch login screen with greetd and cage: SIM PIN keypad, then the password. Lock screen with the same interface (ext-session-lock), battery and signal line, power key as on a phone (short press locks and turns the screen and touchscreen off), dim at 50 s and lock at 60 s idle.
- **ES:** Carga con el teléfono apagado (generador de systemd con `androidboot.mode=charger`). Bluetooth en Arch: dirección de fábrica al arrancar, auriculares por A2DP. Audio con PipeWire: captura de la UCM corregida a dos canales, micrófono mono. Módem: IPA activado, rmtfs (solo lectura) y tqftpserv como servicios, ModemManager, datos móviles como respaldo de la wifi. Inicio de sesión táctil con greetd y cage: teclado numérico para el PIN de la SIM y después la contraseña. Pantalla de bloqueo con la misma interfaz (ext-session-lock), línea de batería y cobertura, botón de encendido como en un teléfono (la pulsación corta bloquea y apaga pantalla y táctil), atenuar a los 50 s y bloquear a los 60 s sin uso.

## 2026-11-30
- **EN:** Fan driven by the thermal zones. Own audio topology and UCM (speakers, microphone, headphones). Stock Wi-Fi firmware ruled out: it crashes with ath12k, so upstream firmware and the generic board file stay. First version of this repository. Arch Linux ARM installed in `userdata` and booting on its own; Mesa (freedreno), Hyprland, on-screen keyboard.
- **ES:** Ventilador controlado por las zonas térmicas. Topología de audio propia y UCM (altavoces, micrófono, auriculares). Descartado el firmware wifi de stock: falla con ath12k, así que se quedan el firmware upstream y el fichero de placa genérico. Primera versión de este repositorio. Arch Linux ARM instalado en `userdata` y arrancando solo; Mesa (freedreno), Hyprland, teclado en pantalla.

## 2026-11-28
- **EN:** LEDs finished, triggers send macro keys, factory MAC addresses located.
- **ES:** LEDs terminados, los gatillos envían teclas de macro, localizadas las MAC de fábrica.

## 2026-11-27
- **EN:** New drivers for the shoulder triggers (AW9620x) and the LEDs (AW22127).
- **ES:** Drivers nuevos para los gatillos (AW9620x) y los LEDs (AW22127).

## 2026-11-26
- **EN:** Display, touchscreen, Wi-Fi, Bluetooth, GPU, audio, fan and game switch working.
- **ES:** Funcionan pantalla, táctil, wifi, Bluetooth, GPU, audio, ventilador e interruptor de juego.

## 2026-11-25
- **EN:** Root with KernelSU. Mainline kernel reaches userspace; battery and charging work.
- **ES:** Root con KernelSU. El kernel mainline llega al espacio de usuario; batería y carga funcionan.

## 2026-11-24
- **EN:** Reconnaissance and bootloader unlock through EDL.
- **ES:** Reconocimiento y desbloqueo del bootloader por EDL.
