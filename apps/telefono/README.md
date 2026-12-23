# Teléfono and Mensajes

**EN.** Calls and SMS for the phone, over ModemManager. One Rust program with
a QML front, run three ways: `nx769j-telefono` (recent calls, keypad with
contact search by letters, contacts, the call screen), `--mensajes` (the
conversations) and `--daemon` (the user service that owns the modem's calls
and SMS). The windows only talk to the service, so both can be closed.

- Call audio through callaudiod: earpiece, speaker. The microphone is muted in
  the codec (`TX_DEC0 Volume`), because the DSP carries the speech and muting
  PipeWire's source mutes nothing.
- Contacts are evolution-data-server's (see `../contactos`), read only.
- History in `~/.local/share/nx769j-telefono/telefono.db` (mode 600).
  `--importar` copies the history of GNOME Calls and Chatty, once or many times.
- The shell and the lock screen read `$XDG_RUNTIME_DIR/nx769j-call-active`
  (`who<TAB>since`) and use `--do hangup|answer|speaker|mute` or D-Bus.
- No MMS, no VoLTE, no emergency call from the lock screen.

Build: `cargo build --release` (Qt 6, sqlite). Tests: `cargo test`,
`tests/service.sh` (a pretend modem on private buses: it cannot call anyone)
and, on the phone, `tests/screens.sh DIR phone|messages|wide`.

**ES.** Llamadas y SMS del teléfono, sobre ModemManager. Un programa en Rust
con pantallas en QML, que se usa de tres formas: `nx769j-telefono` (recientes,
teclado que busca contactos por letras, contactos y la llamada), `--mensajes`
(las conversaciones) y `--daemon` (el servicio de usuario que lleva las
llamadas y los SMS). Las ventanas solo hablan con el servicio: se pueden cerrar.

- Audio con callaudiod: auricular y altavoz. El micro se silencia en el códec,
  porque la voz va por el DSP y silenciar PipeWire no corta nada.
- Contactos de evolution-data-server (ver `../contactos`), solo lectura.
- Historial en `~/.local/share/nx769j-telefono/telefono.db` (permisos 600).
  `--importar` trae el de GNOME Calls y Chatty; repetirlo no duplica nada.
- Sin MMS, sin VoLTE y sin llamada de emergencia desde la pantalla de bloqueo.
