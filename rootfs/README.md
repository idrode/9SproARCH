# Root filesystem files / Ficheros del sistema raíz

**EN:** Files to copy into the Arch Linux ARM root filesystem on `userdata`.
Each one says in its header what it does. Destinations:

**ES:** Ficheros que se copian al sistema Arch Linux ARM de `userdata`.
Cada uno explica en su cabecera qué hace. Destinos:

| File / Fichero | Destination / Destino | Purpose / Para qué |
|---|---|---|
| `../rust/` | `cargo build --release` in `rust/`, copy `target/release/nx769j-*` to `/usr/local/bin/` (aarch64, needs `pam`) | the small tools rewritten in Rust: `nx769j-greeter`, `nx769j-charger`, `nx769j-pin`, `nx769j-rotate`, `nx769j-radio-status`, `nx769j-wait-sns` / herramientas pequeñas reescritas en Rust |
| `bin/nx769j-usb-gadget` | `/usr/local/bin/` | USB serial console + network (NCM) / consola serie + red por USB |
| `nx769j-charger` (Rust, `../rust/`) | `/usr/local/bin/` | off-mode charging / carga con el teléfono apagado |
| `bin/nx769j-mobile-data` | `/usr/local/bin/` | mobile data behind Wi-Fi / datos móviles detrás de la wifi |
| `bin/nx769j-gh` | `~/.local/bin/` | GitHub CLI in a kitty window, logs in if needed (dock icon) / GitHub CLI en una ventana de kitty, inicia sesión si hace falta (icono del dock) |
| `applications/nx769j-github.desktop`, `applications/nx769j-github.svg` | `~/.local/share/applications/`, `~/.local/share/icons/hicolor/scalable/apps/` | dock entry and icon for `nx769j-gh` / entrada e icono del dock para `nx769j-gh` |
| `../rust/nx769j-apk-update` (binary) | `~/.local/bin/` | updates the Droidloom Android apps listed in `~/.config/nx769j-apk-update/apps.conf` (Mozilla, F-Droid, GitHub releases; `update`, `check`, `list`, `install <apk|url>`) / actualiza las apps Android de Droidloom de esa lista (Mozilla, F-Droid, releases de GitHub) |
| `bin/nx769j-apk-update-window` | `~/.local/bin/` | runs the updater in a kitty window (launcher entry) / lanza el actualizador en una ventana de kitty (entrada del lanzador) |
| `applications/nx769j-apk-update.desktop`, `applications/nx769j-apk-update.svg` | `~/.local/share/applications/`, `~/.local/share/icons/hicolor/scalable/apps/` | launcher entry and robot-penguin icon for the updater / entrada del lanzador e icono del pingüino robot |
| `etc/nx769j-mobile-data.conf.example` | `/etc/nx769j-mobile-data.conf` (600) | your APN / tu APN |
| `systemd/*.service`, `systemd/*.target` | `/etc/systemd/system/` | services; enable / servicios; activar: `nx769j-usb-gadget nx769j-tqftpserv nx769j-rmtfs nx769j-mobile-data` |
| `systemd/ModemManager.service.d/nx769j.conf` | `/etc/systemd/system/ModemManager.service.d/` | ModemManager keeps the modem across suspend (`--test-quick-suspend-resume`) / ModemManager conserva el módem al suspender |
| `systemd/system-generators/*` | `/etc/systemd/system-generators/` | picks the charger target / elige el modo carga |
| `systemd/system.conf.d/*` | `/etc/systemd/system.conf.d/` | 10 s stop timeout / parada en 10 s |
| `network/*` | `/etc/systemd/network/` | USB network / red por USB |
| `udev/*` | `/etc/udev/rules.d/` | factory MACs, SoundWire, Wi-Fi power save |
| `modules-load.d/*` | `/etc/modules-load.d/` | modules at boot (`rmnet` for mobile data) / módulos al arrancar |
| `ucm2/` | `/usr/share/alsa/ucm2/` | ALSA UCM |
| `pipewire/*` | `/etc/pipewire/pipewire.conf.d/` | mono microphone / micrófono mono |
| `wireplumber/*` | `/etc/wireplumber/wireplumber.conf.d/` | microphone channels / canales del micrófono |
| `nx769j-greeter` (Rust, `../rust/`), `greeter/nx769j-greeter-session` | `/usr/local/bin/` | touch login and lock screen / inicio de sesión y bloqueo táctiles |
| `greeter/config.toml` | `/etc/greetd/config.toml` | greetd |
| `greeter/50-nx769j-greeter.rules` | `/etc/polkit-1/rules.d/` | the login screen may send the SIM PIN / el inicio de sesión puede enviar el PIN |
| `greeter/nx769j-lock`, `greeter/nx769j-power-key`, `greeter/nx769j-screen` | `/usr/local/bin/` | lock screen (GTK software rendering: the GL renderer crashed in Mesa), power key, screen + touch on/off / bloqueo, botón de encendido, pantalla y táctil |
| `nx769j-pin` (Rust, `../rust/`) | `/usr/local/bin/` | short PIN for the lock screen (`nx769j-pin`, `--remove`); login and sudo keep the password / PIN corto del bloqueo; inicio de sesión y sudo siguen con la contraseña |
| `greeter/nx769j-lock.pam` | `/etc/pam.d/nx769j-lock` | lock screen password / contraseña del bloqueo |
| `greeter/50-nx769j-power-key.conf` | `/etc/systemd/logind.conf.d/` | short press locks, long press powers off / pulsación corta bloquea, larga apaga |
| `hypr/nx769j.lua` | `~/.config/hypr/` + `require("nx769j")` in `hyprland.lua` | power key bind, lock restore, hypridle, nx769j-autosleep |
| `hypr/scrolloverview-phone.patch` | applied to the ScrollOverview aarch64 fork, built in `~/src/hyprland-scroll-overview` (loaded from `nx769j.lua`) | overview with touch + window touch gestures (resize from corners, two fingers held to move (one-finger long press stays with the app for text selection; on kitty it selects the word, Termux style, with handles to drag the ends), two fingers to swap or change column/workspace, three fingers up for fullscreen, down to leave it or close the app, pinched together to float the window, spread to tile it again) / overview táctil + gestos sobre ventanas |
| `vpointer/` | `make` in `~/src/nx769j-vpointer` (started from `nx769j.lua`) | a virtual mouse that never moves (wlr-virtual-pointer): with no pointer device Hyprland gives no app a pointer, and the plugin's kitty touch selection sends kitty clicks / ratón virtual quieto para la selección táctil en kitty |
| `kitty/kitty.conf` | `~/.config/kitty/` | remote control socket (pinch to zoom) and `super+left/right` mouse maps for the touch selection, also in apps that grab the mouse / control remoto y atajos de ratón para la selección táctil |
| `hypr/hypridle.conf` | `~/.config/hypr/` | 50 s dim, 60 s lock, 65 s screen off, 90 s suspend / atenuar, bloquear, apagar, suspender |
| `bin/nx769j-autosleep` | `/usr/local/bin/` (started from `nx769j.lua`) | back to sleep 30 s after waking up alone (charger/modem/RTC event) with the screen still off, no cable and no sleep inhibitor: hypridle only suspends once per idle period / vuelve a suspender si se despierta solo con la pantalla apagada |
| `bin/nx769j-alarm-wake`, `systemd/nx769j-alarm-wake.{path,service}` | `/usr/local/bin/`, `/etc/systemd/system/` (enable both) | wakes the phone from suspend for the calendar alarms: each time in `~/.local/state/nx769j-alarms` becomes a systemd timer with `WakeSystem=true` (RTC), 45 s early / despierta al móvil para las alarmas del calendario |
| `pshold/` | `nx769j-pshold.ko` built against the phone's kernel (`make -C build-dir M=$PWD modules`) into `/lib/modules/$(uname -r)/extra/` + `depmod`; `nx769j-pshold.service` in `/etc/systemd/system/`, enabled | power off really powers off: the bootloader leaves the PMIC PS_HOLD reset type at warm reset, so the phone rebooted; loaded only when powering off / apagar apaga de verdad (antes se reiniciaba) |
| `hypr/50-nx769j-suspend.rules` | `/etc/polkit-1/rules.d/` | wheel may suspend (hypridle, 90 s) even with other sessions open / suspender sin contraseña |
| `udev/93-nx769j-backlight.rules` | `/etc/udev/rules.d/` | video group may set the brightness (hypridle restores it) / brillo para el grupo video |
| `shell/*.qml` | `~/.config/quickshell/` (started from `nx769j.lua`) | phone shell: transparent status bar, quick settings pulled down from the bar's right part in two stages (8 buttons under the bar, then clock, sliders, more buttons and power; follows the finger, elastic), island (black, iPhone-wide) with the laptop island's htop-like system view, bottom bar, edge gestures, home-screen dock (only on an empty workspace; short swipe up shows it over the apps), app drawer pulled down from the bar's left part (blurred screen, search; terminal tools open in kitty), text selection menu that stays until you touch elsewhere, a "Pegar" bubble on a long press that selects nothing, handles on kitty selections (`SelectionHandles.qml`); not shown in Firefox/Chromium, which have their own (needs `wl-clipboard` and the plugin's `hyprctl touchpos` / `kselclear` and socket2 `phonetouch>>` events); wallpaper drawn by Quickshell (`Wallpaper.qml`, files in `~/Pictures/wallpapers`, picked in the island) / barra, ajustes rápidos, isla con el consumo, gestos, dock, lanzador de apps, menú copiar/pegar estilo Termux; fondo pintado por Quickshell, elegido en la isla |
| `shell/icons/` (+ `COPYING`, GPL-3.0) | `~/.config/quickshell/icons/` | quick settings icons: MacTahoe symbolic icons in white, tinted by `SymIcon.qml`, plus a torch drawn in the same style; `image-x-generic` for the wallpaper button / iconos de los ajustes rápidos (MacTahoe, en blanco; linterna dibujada aparte) |
| `sensors/` | `nx769j-sensors.service` and `iio-sensor-proxy-nx769j.conf` (drop-in) in systemd, `81-nx769j-sensors.rules` in udev; `nx769j-wait-sns` (Rust, `../rust/`) in `/usr/local/bin/`; hexagonrpcd + libssc + iio-sensor-proxy (`-Dssc-support=enabled`) built in /usr/local | sensors on the ADSP (accelerometer, light, proximity, compass): hexagonrpcd starts the sensors PD with the phone's own DSP firmware and registry (not in this repo; `hexagonrpcd-registry-write.patch` lets it save the registry) / sensores del ADSP |
| `nx769j-radio-status` (Rust, `../rust/`) | `/usr/local/bin/` (started by `Status.qml`) | wifi and mobile network for the status bar, one JSON line when it changes / wifi y red móvil para la barra |
| `nx769j-rotate` (Rust, `../rust/`) | `/usr/local/bin/` (started from `nx769j.lua`) | screen rotation from the accelerometer (lock screen stays portrait; lock tile in quick settings) / rotación de pantalla |
| `wvkbd/` | `build.sh` in a wvkbd 0.21 tree, `wvkbd-mobintl -H 400 -L 260 --hidden --auto` | iPad-like Spanish keyboard: light, drag a key down for its grey character, hold a vowel for accents, hold ⇧ for caps lock, floating top row (typing preview; `>` slides out Esc/Tab/Ctrl/Alt/arrows); `--auto` shows it only on a tapped text field / teclado tipo iPad, sale solo al tocar un campo de texto |
| (`sudoers.d/10-wheel`) | `/etc/sudoers.d/10-wheel`: `%wheel ALL=(ALL:ALL) ALL` | sudo for the user, asking the password / sudo con contraseña |

**Packages / Paquetes:** `bluez bluez-utils pipewire pipewire-audio pipewire-alsa
pipewire-pulse wireplumber alsa-utils alsa-ucm-conf modemmanager libqmi
libqrtr-glib greetd cage gtk4 gtk4-layer-shell python-gobject python-pam wlr-randr
hypridle brightnessctl quickshell`; apps: `firefox telegram-desktop chatty
gnome-calls kitty`; `rmtfs` and `tqftpserv`
are built from [linux-msm](https://github.com/linux-msm) into `/usr/local/bin/`.

**Login screen / Inicio de sesión:** `systemctl enable greetd`,
`systemctl set-default graphical.target`, generate `es_ES.UTF-8` (or change
`LANG` in `nx769j-greeter-session`).

**Modem / Módem:** `rmtfs -r` reads the EFS partitions (IMEI, radio
calibration) but never writes them. Back them up first: `modemst1`, `modemst2`,
`fsg`, `fsc`. / `rmtfs -r` lee las particiones del EFS (IMEI, calibración de
radio) pero nunca las escribe. Haz antes una copia de `modemst1`, `modemst2`,
`fsg` y `fsc`.
