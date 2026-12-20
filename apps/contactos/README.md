# Contactos

The phone's address book app: QML on top, Rust below ([cxx-qt](https://github.com/KDAB/cxx-qt) 0.8).
It replaces GNOME Contacts on the phone. / La app de agenda del teléfono: QML por encima,
Rust por debajo. Sustituye a GNOME Contacts en el móvil.

## Data / Datos

The contacts are evolution-data-server's `system-address-book` (D-Bus,
`org.gnome.evolution.dataserver.AddressBook10`): the same book GNOME Contacts, GNOME
Calls and Chatty read, so a name saved here shows in a call. Nothing is kept apart.

When a contact is saved, only the lines this app edits are written (FN, N, TEL, EMAIL,
ORG, BDAY, ADR, NOTE, X-FOLKS-FAVOURITE); every other line of the card (photo, UID,
other programs' X- fields) stays as it was. Only the first e-mail is edited; the others
are kept.

/ Los contactos son la agenda `system-address-book` de evolution-data-server, la misma
que leen GNOME Contacts, Llamadas y Chatty. Al guardar solo se reescriben los campos que
edita la app; el resto de la tarjeta (foto, UID, campos de otros programas) se conserva.

## Files / Archivos

| File | What |
|---|---|
| `src/main.rs` | starts Qt and loads `qml/Main.qml` (built in as the QML module `Contactos`) |
| `src/book.rs` | `Book`, a QML singleton: `contacts()` (JSON), `save(json)`, `remove(uid)`, `refresh()`, `call` / `message` / `email` / `share`; `--selftest` |
| `src/vcard.rs` | the vCard reading and writing, with tests |
| `src/photo.rs` | contact photos: crop the chosen square, 480 px JPEG into the card (`PHOTO:data:...`); the book then keeps it as a file in its `photos/` folder (named `*.image-2Fjpeg`: open it by content) |
| `qml/` | `Main.qml` (pages, toast), `ListPage.qml` (search, favourites, letters, letter bar), `DetailPage.qml`, `EditPage.qml` (tap the avatar for a photo), `PhotoPicker.qml` (folders and thumbnails), `PhotoCrop.qml` (drag / pinch to frame), `Theme.qml`, `Avatar.qml`, `T.qml`, `Sym.qml` |
| `nx769j-contactos.desktop`, `nx769j-contactos.svg` | launcher and icon (own drawing) |

Actions, for now: Llamar opens GNOME Calls (`gnome-calls --dial tel:N`), Mensaje opens
Chatty (`sms:N`), Correo `xdg-open mailto:`, Compartir copies the vCard (`wl-copy`).
Our own Llamadas and Mensajes apps will take their place.

## Build and install / Compilar e instalar

On the laptop or the phone (aarch64, Qt 6.12, `qt6-declarative`):

```sh
cargo build --release
cargo test --release          # vCard tests
install -m 755 target/release/nx769j-contactos ~/.local/bin/
sed "s|@HOME@|$HOME|" nx769j-contactos.desktop > ~/.local/share/applications/nx769j-contactos.desktop
install -Dm 644 nx769j-contactos.svg ~/.local/share/icons/hicolor/scalable/apps/nx769j-contactos.svg
nx769j-contactos --selftest   # creates, changes (with a photo) and deletes a "Prueba Contactos" in the real book
# screens without a finger: --test-edit, --test-picker, --test-crop=URL, --test-cropped=URL
# (e.g. in a headless cage; translucent sheets over a photo do not show there, hence the
#  darkened copy in PhotoCrop.qml)
```

The launcher holds the full path (`@HOME@` above): the phone shell's PATH has no `~/.local/bin`.

GNOME Contacts is hidden from the app drawer with a copy of its `.desktop` in
`~/.local/share/applications/` ending in `NoDisplay=true` (delete it to show it again).
