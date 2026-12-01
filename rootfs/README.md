# Root filesystem files / Ficheros del sistema raíz

**EN:** Files to copy into the Arch Linux ARM root filesystem on `userdata`.
Each one says in its header what it does. Destinations:

**ES:** Ficheros que se copian al sistema Arch Linux ARM de `userdata`.
Cada uno explica en su cabecera qué hace. Destinos:

| File / Fichero | Destination / Destino | Purpose / Para qué |
|---|---|---|
| `bin/nx769j-usb-gadget` | `/usr/local/bin/` | USB serial console + network (NCM) / consola serie + red por USB |
| `bin/nx769j-charger` | `/usr/local/bin/` | off-mode charging / carga con el teléfono apagado |
| `bin/nx769j-mobile-data` | `/usr/local/bin/` | mobile data behind Wi-Fi / datos móviles detrás de la wifi |
| `etc/nx769j-mobile-data.conf.example` | `/etc/nx769j-mobile-data.conf` (600) | your APN / tu APN |
| `systemd/*.service`, `systemd/*.target` | `/etc/systemd/system/` | services; enable / servicios; activar: `nx769j-usb-gadget nx769j-tqftpserv nx769j-rmtfs nx769j-mobile-data` |
| `systemd/system-generators/*` | `/etc/systemd/system-generators/` | picks the charger target / elige el modo carga |
| `systemd/system.conf.d/*` | `/etc/systemd/system.conf.d/` | 10 s stop timeout / parada en 10 s |
| `network/*` | `/etc/systemd/network/` | USB network / red por USB |
| `udev/*` | `/etc/udev/rules.d/` | factory MACs, SoundWire, Wi-Fi power save |
| `modules-load.d/*` | `/etc/modules-load.d/` | modules at boot (`rmnet` for mobile data) / módulos al arrancar |
| `ucm2/` | `/usr/share/alsa/ucm2/` | ALSA UCM |
| `pipewire/*` | `/etc/pipewire/pipewire.conf.d/` | mono microphone / micrófono mono |
| `wireplumber/*` | `/etc/wireplumber/wireplumber.conf.d/` | microphone channels / canales del micrófono |
| `greeter/nx769j-greeter`, `greeter/nx769j-greeter-session` | `/usr/local/bin/` | touch login screen / inicio de sesión táctil |
| `greeter/config.toml` | `/etc/greetd/config.toml` | greetd |
| `greeter/50-nx769j-greeter.rules` | `/etc/polkit-1/rules.d/` | the login screen may send the SIM PIN / el inicio de sesión puede enviar el PIN |
| `greeter/nx769j-lock`, `greeter/nx769j-power-key`, `greeter/nx769j-screen` | `/usr/local/bin/` | lock screen, power key, screen + touch on/off / bloqueo, botón de encendido, pantalla y táctil |
| `greeter/nx769j-lock.pam` | `/etc/pam.d/nx769j-lock` | lock screen password / contraseña del bloqueo |
| `greeter/50-nx769j-power-key.conf` | `/etc/systemd/logind.conf.d/` | short press locks, long press powers off / pulsación corta bloquea, larga apaga |
| `hypr/nx769j.lua` | `~/.config/hypr/` + `require("nx769j")` in `hyprland.lua` | power key bind, lock restore, hypridle |
| `hypr/hypridle.conf` | `~/.config/hypr/` | 50 s dim, 60 s lock, 65 s screen off / atenuar, bloquear, apagar |

**Packages / Paquetes:** `bluez bluez-utils pipewire pipewire-audio pipewire-alsa
pipewire-pulse wireplumber alsa-utils alsa-ucm-conf modemmanager libqmi
libqrtr-glib greetd cage gtk4 gtk4-layer-shell python-gobject python-pam wlr-randr
hypridle brightnessctl`; `rmtfs` and `tqftpserv`
are built from [linux-msm](https://github.com/linux-msm) into `/usr/local/bin/`.

**Login screen / Inicio de sesión:** `systemctl enable greetd`,
`systemctl set-default graphical.target`, generate `es_ES.UTF-8` (or change
`LANG` in `nx769j-greeter-session`).

**Modem / Módem:** `rmtfs -r` reads the EFS partitions (IMEI, radio
calibration) but never writes them. Back them up first: `modemst1`, `modemst2`,
`fsg`, `fsc`. / `rmtfs -r` lee las particiones del EFS (IMEI, calibración de
radio) pero nunca las escribe. Haz antes una copia de `modemst1`, `modemst2`,
`fsg` y `fsc`.
