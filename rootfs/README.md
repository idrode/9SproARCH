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
| `../rust/nx769j-notif-bridge` (binary), `systemd/user/nx769j-notif-bridge.service` | `~/.local/bin/`, `~/.config/systemd/user/` (enable) | Android (Droidloom) notifications to the shell as freedesktop notifications, their actions back to Android (open the app, answer a call) / notificaciones de Android a la shell y sus acciones de vuelta (abrir la app, contestar una llamada) |
| `../rust/nx769j-call-bridge` (binary), `systemd/user/nx769j-call-bridge.service` | `~/.local/bin/`, `~/.config/systemd/user/` (enable) | modem calls to the shell: call screen and ringing (GNOME Calls sends no notification), answer, no sleep during a call / llamadas del módem a la shell: pantalla de llamada y tono, contestar, sin suspender en llamada |
| `bin/nx769j-apk-update-window` | `~/.local/bin/` | runs the updater in a kitty window (launcher entry) / lanza el actualizador en una ventana de kitty (entrada del lanzador) |
| `applications/nx769j-apk-update.desktop`, `applications/nx769j-apk-update.svg` | `~/.local/share/applications/`, `~/.local/share/icons/hicolor/scalable/apps/` | launcher entry and robot-penguin icon for the updater / entrada del lanzador e icono del pingüino robot |
| `etc/nx769j-mobile-data.conf.example` | `/etc/nx769j-mobile-data.conf` (600) | your APN / tu APN |
| `systemd/*.service`, `systemd/*.target` | `/etc/systemd/system/` | services; enable / servicios; activar: `nx769j-usb-gadget nx769j-tqftpserv nx769j-rmtfs nx769j-mobile-data` |
| `systemd/ModemManager.service.d/nx769j.conf` | `/etc/systemd/system/ModemManager.service.d/` | ModemManager keeps the modem across suspend (`--test-quick-suspend-resume`) / ModemManager conserva el módem al suspender |
| `modemmanager/` | `makepkg -f`, `pacman -U` | ModemManager 1.24.2 with upstream fixes: no crash on suspend or on connecting / ModemManager 1.24.2 con arreglos de upstream: no se cae al suspender ni al conectar |
| `systemd/user/nx769j-chatty.service` | `~/.config/systemd/user/` (`systemctl --user enable --now`) | Chatty in the background: SMS arrive with its window closed / Chatty en segundo plano: los SMS llegan con la ventana cerrada |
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
| `bin/nx769j-autosleep` | `/usr/local/bin/` (started from `nx769j.lua`) | back to sleep 30 s after waking up alone (charger/modem/RTC/Wi-Fi event; wall-clock timing, every wake gets the full 30 s) with the screen still off, no cable and no sleep inhibitor: hypridle only suspends once per idle period / vuelve a suspender si se despierta solo con la pantalla apagada |
| `bin/nx769j-wowlan`, `systemd/nx769j-wowlan.service` | `/usr/local/bin/`, `/etc/systemd/system/` (enable) | Wi-Fi traffic wakes the phone: s2idle + WoWLAN (magic packet, disconnect, any incoming TCP) / el tráfico wifi despierta el móvil: s2idle + WoWLAN |
| `bin/nx769j-sleeplog` | `/usr/lib/systemd/system-sleep/` | logs the battery before / after each suspend to `/var/log/nx769j-sleep.log` / registra la batería antes y después de cada suspensión |
| `bin/nx769j-alarm-wake`, `systemd/nx769j-alarm-wake.{path,service}` | `/usr/local/bin/`, `/etc/systemd/system/` (enable both) | wakes the phone from suspend for the calendar alarms: each time in `~/.local/state/nx769j-alarms` becomes a systemd timer with `WakeSystem=true` (RTC), 45 s early / despierta al móvil para las alarmas del calendario |
| `pshold/` | `nx769j-pshold.ko` built against the phone's kernel (`make -C build-dir M=$PWD modules`) into `/lib/modules/$(uname -r)/extra/` + `depmod`; `nx769j-pshold.service` in `/etc/systemd/system/`, enabled | power off really powers off: the bootloader leaves the PMIC PS_HOLD reset type at warm reset, so the phone rebooted; loaded only when powering off / apagar apaga de verdad (antes se reiniciaba) |
| `hypr/50-nx769j-suspend.rules` | `/etc/polkit-1/rules.d/` | wheel may suspend (hypridle, 90 s) even with other sessions open / suspender sin contraseña |
| `udev/93-nx769j-backlight.rules` | `/etc/udev/rules.d/` | video group may set the brightness (hypridle restores it) / brillo para el grupo video |
| `shell/*.qml` | `~/.config/quickshell/` (started from `nx769j.lua`) | phone shell: transparent status bar, quick settings pulled down from the bar's right part in two stages (8 buttons under the bar, then clock, sliders, more buttons and power; follows the finger, elastic), island (black, iPhone-wide) with the laptop island's htop-like system view, bottom bar, edge gestures, home-screen dock (only on an empty workspace; short swipe up shows it over the apps), app drawer pulled down from the bar's left part (blurred screen, search; terminal tools open in kitty), text selection menu that stays until you touch elsewhere, a "Pegar" bubble on a long press that selects nothing, handles on kitty selections (`SelectionHandles.qml`); not shown in Firefox/Chromium, which have their own (needs `wl-clipboard` and the plugin's `hyprctl touchpos` / `kselclear` and socket2 `phonetouch>>` events); wallpaper drawn by Quickshell (`Wallpaper.qml`, files in `~/Pictures/wallpapers`, picked in the island) / barra, ajustes rápidos, isla con el consumo, gestos, dock, lanzador de apps, menú copiar/pegar estilo Termux; fondo pintado por Quickshell, elegido en la isla |
| `shell/scripts/nx769j-theme`, `kitty/neo.conf` | `~/.config/quickshell/scripts/`, `~/.config/kitty/` | theme change (black / neobrutalist cyan and white): Hyprland and kitty follow the shell / cambio de tema: Hyprland y kitty siguen al shell |
| `shell/WifiPanel.qml`, `shell/qr.js`, `shell/scripts/nx769j-wifi` | `~/.config/quickshell/` | Wi-Fi panel of the quick settings (long press on the Wi-Fi button): current network, the three strongest others plus an arrow for the rest, join (password asked in place), share as a QR code (own JS encoder, byte mode, level M); `nx769j-wifi` talks to iwd over D-Bus (Python + gi, no root) and keeps passwords typed in the panel in `~/.local/share/nx769j/wifi.json` (600) / panel Wi‑Fi de los ajustes rápidos (pulsación larga): red actual, las tres más fuertes y flecha para el resto, conectar (pide la contraseña ahí mismo), compartir con QR |
| `shell/BtPanel.qml`, `shell/BtAgent.qml` | `~/.config/quickshell/` | Bluetooth panel of the quick settings (long press on the Bluetooth button): my devices (connect, battery, unpair) and nearby ones (pair); `BtAgent` runs `bluetoothctl` as the pairing agent while it is open / panel Bluetooth de los ajustes rápidos (pulsación larga): mis dispositivos (conectar, batería, desemparejar) y los cercanos (emparejar); `BtAgent` usa `bluetoothctl` como agente de emparejamiento mientras está abierto |
| `shell/TailscalePanel.qml` | `~/.config/quickshell/` | Tailscale panel of the quick settings (long press on its button): on / off, exit node, this phone as an exit node, devices (a tap copies the address) / panel Tailscale de los ajustes rápidos (pulsación larga): encender y apagar, nodo de salida, este teléfono como nodo de salida, dispositivos (un toque copia la dirección) |
| `shell/HyprMenu.qml`, `shell/BorderSwatch.qml`, `shell/HyprSettings.qml` | `~/.config/quickshell/` | Hyprland menu of the quick settings: layout, gaps, border, animations, blur, 60 / 90 / 120 Hz...; applied live and kept in `~/.local/state/nx769j-hypr.conf`, which `hypr/nx769j.lua` loads last / menú de Hyprland de los ajustes rápidos; se aplica al momento y se guarda en ese archivo, que `hypr/nx769j.lua` carga al final |
| `shell/QuickOrder.qml`, `shell/QuickSlot.qml` | `~/.config/quickshell/` | Order of the quick settings buttons (long press and drag), kept in `~/.local/state/nx769j-quick.json` / orden de los botones de los ajustes rápidos (pulsación larga y arrastrar) |
| `shell/Media.qml`, `shell/MiniPlayer.qml`, `shell/CoverArt.qml` | `~/.config/quickshell/` | the song playing in Lemon, in the island: cover and title closed, a small player with a tap / la canción que suena en Lemon, en la isla: carátula y título cerrada, minirreproductor al tocarla |
| `shell/MoonIcon.qml` | `~/.config/quickshell/` | brightness icon of the quick settings: a moon whose phase follows the level / icono del brillo: una luna cuya fase sigue el nivel |
| `shell/BarIcons.qml` | `~/.config/quickshell/` | Wi-Fi, network and battery icons of the bar and the quick settings / iconos de wifi, red y batería de la barra y los ajustes rápidos |
| `shell/DockApps.qml` | `~/.config/quickshell/` | the dock's apps (saved list) and the drag that changes them / apps del dock (lista guardada) y el arrastre que las cambia |
| `shell/DockDragLayer.qml` | `~/.config/quickshell/` | the dragged icon, under the finger / el icono arrastrado, bajo el dedo |
| `shell/slash.js` | `~/.config/quickshell/` | the slash of the "off" icons (`WifiIcon`, `CellIcon`, `BtIcon`) / la raya de los iconos apagados |
| `fonts/oswald/` (OFL) | `/usr/local/share/fonts/oswald/` + `fc-cache` | Oswald, the lock screen's clock and PIN keys / la fuente del reloj y del PIN del bloqueo |
| `tailscale-setup.sh`, `systemd/tailscaled.service.d/nx769j.conf` | run once with sudo; `/etc/systemd/system/tailscaled.service.d/` | installs Tailscale, nftables mode (no `NFT_COMPAT` in the kernel), user as operator; then `tailscale login` / instala Tailscale en modo nftables, con el usuario como operador; después `tailscale login` |
| `shell/icons/` (+ `COPYING`, GPL-3.0) | `~/.config/quickshell/icons/` | quick settings icons: MacTahoe symbolic icons in white, tinted by `SymIcon.qml`, plus a torch drawn in the same style; `image-x-generic` for the wallpaper button / iconos de los ajustes rápidos (MacTahoe, en blanco; linterna dibujada aparte) |
| `sensors/` | `nx769j-sensors.service` and `iio-sensor-proxy-nx769j.conf` (drop-in) in systemd, `81-nx769j-sensors.rules` in udev; `nx769j-wait-sns` (Rust, `../rust/`) in `/usr/local/bin/`; `hexagonrpc/` (PKGBUILD + `hexagonrpcd-registry-write.patch`); libssc and iio-sensor-proxy are in Arch's extra; `nx769j-sensors-migrate` (root) changes a phone that has them built by hand in /usr/local over to the packages, `--undo` goes back (the service here still says /usr/local/bin: the script changes it) | sensors on the ADSP (accelerometer, light, proximity, compass): hexagonrpcd starts the sensors PD with the phone's own DSP firmware and registry (not in this repo; `hexagonrpcd-registry-write.patch` lets it save the registry) / sensores del ADSP |
| `nx769j-radio-status` (Rust, `../rust/`) | `/usr/local/bin/` (started by `Status.qml`) | wifi and mobile network for the status bar, one JSON line when it changes / wifi y red móvil para la barra |
| `systemd/nx769j-ipa-awake.service`, `etc/sysctl.d/90-nx769j-hung-task.conf` | `/etc/systemd/system/` (enable), `/etc/sysctl.d/` | workaround: the IPA (mobile data) never sleeps, because its driver can hang on suspend until a reboot; a blocked task is logged and no longer restarts the phone / apaño: el IPA (datos móviles) no duerme, porque su driver puede colgarse al suspender; una tarea bloqueada se apunta y ya no reinicia el móvil |
| `nx769j-switch` (Rust, `../rust/`), `udev/94-nx769j-switch.rules` | `/usr/local/bin/` (started by `Silence.qml`), `/etc/udev/rules.d/` | position of the side switch, `on` / `off` when it moves; the rule lets the video group read it / posición del interruptor lateral; la regla deja leerlo al grupo video |
| `shell/Silence.qml` | `~/.config/quickshell/` (before `Notifs.qml`, `BarIcons.qml`, `Island.qml`) | side switch = silence: calls and notifications without sound, still shown; alarms and media sound / interruptor lateral = silencio: llamadas y avisos sin sonido pero visibles; alarmas y multimedia suenan |
| `bin/nx769j-updates`, `bin/nx769j-updates-window` | `~/.local/bin/` | packages to update: `check` (own copy of the databases, no root, the system's are not touched) and `install` (`sudo pacman -Syu` in a kitty window; offers to leave out our ModemManager and Quickshell builds) / paquetes por actualizar: `check` sin root y sin tocar las bases del sistema; `install` hace `pacman -Syu` en una ventana de kitty |
| `shell/{Updates,NotifRow,UpdatesCard,NotifPage}.qml` | `~/.config/quickshell/` (before `Notifs.qml`, `Island.qml`, `shell.qml`) | the island's third page: notifications kept, and the packages to update, unfolded with versions; checks every 12 h on Wi-Fi only, one notice a day / tercera página de la isla: notificaciones guardadas y paquetes por actualizar; comprueba cada 12 h solo con Wi-Fi, un aviso al día |
| `nx769j-rotate` (Rust, `../rust/`) | `/usr/local/bin/` (started from `nx769j.lua`) | screen rotation from the accelerometer (lock screen stays portrait; lock tile in quick settings) / rotación de pantalla |
| `wvkbd/` | `build.sh` in a wvkbd 0.21 tree, `wvkbd-mobintl -H 400 -L 260 --hidden --auto` | iPad-like Spanish keyboard: light, drag a key down for its grey character, hold a vowel for accents, hold ⇧ for caps lock, floating top row (typing preview; `>` slides out Esc/Tab/Ctrl/Alt/arrows); `--auto` shows it only on a tapped text field / teclado tipo iPad, sale solo al tocar un campo de texto |
| `wvkbd/words/es.*` | `~/.local/share/wvkbd/` | Spanish word lists for the keyboard's suggestions (`build_dict.py` makes them) / listas de palabras para las sugerencias del teclado |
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
