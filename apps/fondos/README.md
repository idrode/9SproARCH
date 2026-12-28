# Fondos

Wallpapers in layers for the lock screen's depth effect (the clock behind the picture's
subject): QML on top, Rust below, all on the phone. / Fondos por capas para que la hora
quede detrás del sujeto en la pantalla de bloqueo, todo en el móvil.

Pick a picture, frame it, and IS-Net (ONNX Runtime, CPU, ~5 s) finds the subject; each
separate piece is a layer. Tap a layer to send it back or forward, tap elsewhere to make one
from the area of like colour, brush and eraser for the rest.

"Bloqueo" edits the lock screen on that wallpaper: clock, date and icons, their font, size,
stretch, colour and movements. "Encuadre" chooses the part of the picture it shows. Both go to
`~/Pictures/wallpapers/.lock/NAME.jpg.json`, drawn here and in the lock screen by
`rust/nx769j-scene`. Without that file, the ordinary lock screen. / «Bloqueo» edita la pantalla
de bloqueo sobre ese fondo (hora, fecha, iconos, animaciones) y «Encuadre» elige qué parte se ve.

The home and lock screens can have different wallpapers: "Guardar y poner…" (or a long press on a
wallpaper) asks where. `~/.local/state/nx769j-wallpaper` is the home screen's, `nx769j-wallpaper-lock`
the lock's; without the second, the lock shows the first (`-neo` added in that theme). / Escritorio y
bloqueo pueden tener fondos distintos: al guardar, o con una pulsación larga, pregunta dónde.

Videos, and GIF / WebP that move, become moving wallpapers (`src/moving.rs`, needs `ffmpeg`): the
first 30 s, no sound, in `.live/NAME.jpg.mp4`, with the first frame as `NAME.jpg`. Played by
`rootfs/shell/LiveWallpaper.qml` (needs `qt6-multimedia`) and `rust/nx769j-greeter/src/live.rs`.
No layers on those. / Los vídeos y GIF se convierten en fondos animados, sin capas.

Saves `~/Pictures/wallpapers/NAME.jpg` and `~/Pictures/wallpapers/.depth/NAME.jpg.png`
(white = in front), which `rust/nx769j-greeter/src/depth.rs` reads. `layers.rs` `place`
repeats its search of the clock's place, and `editor.rs` `shaded` its shade: change both alike.
A wallpaper already in the folder keeps its file; only its mask is written.

Models (from rembg's releases, ~175 MB each, downloaded when first needed) are kept in
`~/.local/share/nx769j-fondos/`: `isnet-general-use.onnx` and, for drawings, `isnet-anime.onnx`.

```sh
cargo test --release && cargo build --release
install -m 755 target/release/nx769j-fondos ~/.local/bin/
sed "s|@HOME@|$HOME|" nx769j-fondos.desktop > ~/.local/share/applications/nx769j-fondos.desktop
install -Dm 644 nx769j-fondos.svg ~/.local/share/icons/hicolor/scalable/apps/nx769j-fondos.svg
nx769j-fondos --mask PICTURE OUT.png    # without a window
```
