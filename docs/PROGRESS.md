# Progress / Avance

Newest first. / Lo más reciente primero.

## 2026-12-07
- **EN:** First Python tools rewritten in Rust (`rust/`, one Cargo workspace): `nx769j-rotate` (5.9 MB of RAM instead of 15 MB), `nx769j-radio-status` (1.9 MB), `nx769j-wait-sns` and `nx769j-pin` (scrypt and PAM, same PIN file the lock screen reads). Same behaviour, tested on the phone. Still in Python: the greeter and the charger.
- **ES:** Primeras herramientas de Python reescritas en Rust (`rust/`, un workspace de Cargo): `nx769j-rotate` (5,9 MB de RAM en vez de 15 MB), `nx769j-radio-status` (1,9 MB), `nx769j-wait-sns` y `nx769j-pin` (scrypt y PAM, el mismo fichero de PIN que lee el bloqueo). Mismo comportamiento, probado en el teléfono. Siguen en Python: el greeter y el modo carga.
- **EN:** On-screen keyboard shows itself again when you tap a text field (`--auto`), and only then: an app getting the focus back (Firefox reactivates its last field) no longer brings it up. Firefox used to make it flicker and stack three keyboards: wvkbd now waits for the field to stay active (120 ms) or inactive (800 ms), and its layer has no fade in Hyprland. The bottom-right corner gesture that showed / hid the keyboard is gone. GitHub icon on the dock: GitHub CLI (`gh`) in a new kitty window.
- **ES:** El teclado en pantalla vuelve a salir solo al tocar un campo de texto (`--auto`), y solo entonces: una app que recupera el foco (Firefox reactiva su último campo) ya no lo saca. Firefox lo hacía parpadear y apilaba tres teclados: wvkbd ahora espera a que el campo siga activo (120 ms) o inactivo (800 ms), y su capa no tiene fundido en Hyprland. Se quita el gesto de la esquina inferior derecha que mostraba / ocultaba el teclado. Icono de GitHub en el dock: GitHub CLI (`gh`) en una ventana nueva de kitty.

## 2026-12-05/06
- **EN:** Battery: the phone woke up 1–2 s after suspending and stayed awake all night; `nx769j-autosleep` suspends it again when it wakes up on its own with the screen off. Power off rebooted instead: the bootloader leaves the PMIC PS_HOLD reset type at warm reset; the `nx769j-pshold` module and service set it to shutdown only when powering off. Phone shell: quick settings centred over a blurred screen, with the bar's clock flying into the panel and an elastic pull; app drawer pulled down from the bar's left part (search, terminal tools open in kitty); cut/copy/paste menu next to the finger when text is selected; pinch on kitty changes its text size. Termux-style selection: a long press on kitty selects the word (held, it grows word by word), two handles drag its ends, works in apps that grab the mouse too; the menu stays until you touch elsewhere; a long press that selects nothing offers "Pegar"; Firefox keeps its own menu. Needs a virtual mouse (`nx769j-vpointer`): with no pointer device Hyprland refuses pointer focus. On-screen keyboard: a ⌃ key cross-fades the typing preview into Esc/Tab/Ctrl/Alt/arrows, smoother edges and shadows.
- **ES:** Batería: el teléfono se despertaba a los 1–2 s de suspenderse y se quedaba despierto toda la noche; `nx769j-autosleep` lo vuelve a suspender cuando se despierta solo con la pantalla apagada. Apagar reiniciaba: el bootloader deja el PS_HOLD del PMIC en reinicio en caliente; el módulo y servicio `nx769j-pshold` lo cambian a apagado solo al apagar. Capa de teléfono: ajustes rápidos centrados sobre la pantalla difuminada, con el reloj de la barra volando al panel y un tirón elástico; cajón de apps desde la parte izquierda de la barra (buscador, las herramientas de terminal se abren en kitty); menú cortar/copiar/pegar junto al dedo al seleccionar texto; pellizco en kitty para el tamaño de letra. Selección estilo Termux: una pulsación larga en kitty selecciona la palabra (sin soltar crece palabra a palabra), dos tiradores mueven sus extremos, también en apps que capturan el ratón; el menú se queda hasta que tocas fuera; una pulsación larga que no selecciona nada ofrece «Pegar»; Firefox usa su propio menú. Necesita un ratón virtual (`nx769j-vpointer`): sin dispositivo de puntero Hyprland no da el foco del puntero. Teclado en pantalla: la tecla ⌃ cambia con un fundido la vista de lo escrito por Esc/Tab/Ctrl/Alt/flechas, bordes y sombras más suaves.

## 2026-12-02/04
- **EN:** A/B slot marked successful at every boot (`qbootctl-mark-successful`), so the phone no longer falls back to fastboot. Phone shell with Quickshell: transparent status bar, island with the system usage, quick settings pulled down with the finger, dock on the home screen and over apps. Touch gestures (Hyprland plugin patch): overview, home, back, recents, two-finger column/workspace swipe, move and swap windows, corner resize, three-finger fullscreen and close. Lock screen PIN (`nx769j-pin`, scrambled keypad). Suspend when idle. Sensors through the ADSP (hexagonrpcd + iio-sensor-proxy) and automatic screen rotation. 120 Hz. iPad-style on-screen keyboard (patched wvkbd).
- **ES:** La ranura A/B se marca como buena en cada arranque (`qbootctl-mark-successful`), así que el teléfono ya no vuelve a fastboot. Capa de teléfono con Quickshell: barra de estado transparente, isla con el consumo del sistema, ajustes rápidos que bajan con el dedo, dock en el inicio y sobre las apps. Gestos táctiles (parche del plugin de Hyprland): vista general, inicio, atrás, recientes, columnas y escritorios con dos dedos, mover e intercambiar ventanas, redimensionar desde la esquina, pantalla completa y cerrar con tres dedos. PIN de bloqueo (`nx769j-pin`, teclado aleatorio). Suspensión por inactividad. Sensores por el ADSP (hexagonrpcd + iio-sensor-proxy) y rotación automática de pantalla. 120 Hz. Teclado en pantalla tipo iPad (wvkbd parcheado).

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
