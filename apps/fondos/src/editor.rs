//! `Editor`, the QML singleton: opens a picture, asks the model for its
//! layers in a thread, edits them and saves picture and mask where the
//! shell and the lock screen look (~/Pictures/wallpapers and its .depth).

use std::path::{Path, PathBuf};
use std::pin::Pin;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use image::codecs::png::{CompressionType, FilterType, PngEncoder};
use image::ImageEncoder;

use crate::layers::{self, Doc, Place};
use crate::model;
use crate::moving;
use nx769j_scene::{Item, Painter, Style};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        /// what it is doing now ("" = nothing)
        #[qproperty(QString, busy)]
        #[qproperty(QString, error)]
        /// what goes in front of the clock, a file:// URL of a PNG
        #[qproperty(QString, front)]
        /// the picture, scaled, a file:// URL
        #[qproperty(QString, picture)]
        /// the layers, a JSON array: is each in front?
        #[qproperty(QString, layers)]
        /// top of the clock (logical pixels); -1 covered too much, -2 not reached
        #[qproperty(i32, clock_top)]
        #[qproperty(bool, can_undo)]
        #[qproperty(bool, neo)]
        /// the picture's own size, in pixels
        #[qproperty(i32, photo_w)]
        #[qproperty(i32, photo_h)]
        /// the lock screen's layout saved with it (nx769j-scene, JSON), "" = none
        #[qproperty(QString, style)]
        /// its animation, a file:// URL, "" = a still picture
        #[qproperty(QString, live)]
        /// bumped when a video's still picture is ready (`still`)
        #[qproperty(i32, stills)]
        /// the wallpapers in use, their file names ("" = none)
        #[qproperty(QString, home_wall)]
        #[qproperty(QString, lock_wall)]
        type Editor = super::EditorRust;

        /// opens a picture: the part to keep, in fractions (w 0 = all)
        #[qinvokable]
        fn open(self: Pin<&mut Editor>, url: &QString, x: f64, y: f64, w: f64, h: f64);
        #[qinvokable]
        fn separate(self: Pin<&mut Editor>, drawing: bool);
        #[qinvokable]
        fn toggle(self: Pin<&mut Editor>, layer: i32);
        #[qinvokable]
        fn tap(self: Pin<&mut Editor>, x: f64, y: f64) -> bool;
        /// points: JSON [[x, y], ...], fractions of the picture
        #[qinvokable]
        fn stroke(self: Pin<&mut Editor>, points: &QString, radius: f64, add: bool);
        #[qinvokable]
        fn undo(self: Pin<&mut Editor>);
        /// `place`: also puts it there (`put`), "" = only saves it. `style`: the lock
        /// screen's layout, "" = the ordinary one. The file's name, "" if it failed.
        #[qinvokable]
        fn save(self: Pin<&mut Editor>, place: &QString, style: &QString) -> QString;
        /// puts a wallpaper on "home", "lock" or "both"; false if it failed
        #[qinvokable]
        fn put(self: Pin<&mut Editor>, name: &QString, place: &QString) -> bool;
        /// reads again which ones are in use
        #[qinvokable]
        fn look(self: Pin<&mut Editor>);
        /// does this file move? (a video, or a GIF or WebP with several frames)
        #[qinvokable]
        fn moves(self: &Editor, url: &QString) -> bool;
        /// has this wallpaper an animation?
        #[qinvokable]
        fn has_live(self: &Editor, name: &QString) -> bool;
        /// a picture to show for a file: itself, or a video's first frame ("" until
        /// it is made: `stills` changes then; ask again)
        #[qinvokable]
        fn still(self: Pin<&mut Editor>, url: &QString) -> QString;
        /// the ordinary lock screen as a layout, to start from
        #[qinvokable]
        fn ordinary(self: &Editor) -> QString;
        /// a new item: clock, date, or an icon (its character)
        #[qinvokable]
        fn new_item(self: &Editor, kind: &QString, text: &QString) -> QString;
        /// fonts to choose from, a JSON array
        #[qinvokable]
        fn fonts(self: &Editor) -> QString;
        /// the icons there are: lines of "group name code"
        #[qinvokable]
        fn icons(self: &Editor) -> QString;
        /// has this wallpaper a lock screen of its own?
        #[qinvokable]
        fn has_style(self: &Editor, name: &QString) -> bool;
        /// a picture's size: "1116 × 2480 · 8,4 MB"
        #[qinvokable]
        fn info(self: &Editor, url: &QString) -> QString;
        /// has this wallpaper a mask with something in it?
        #[qinvokable]
        fn has_layers(self: &Editor, name: &QString) -> bool;
        /// what goes in front with the lock screen's shade on it, a file:// URL
        /// (`front`: only so that QML asks again after a change; `shade` < 0: the theme's)
        #[qinvokable]
        fn shaded(self: &Editor, front: &QString, shade: f64) -> QString;
        /// folder of the wallpapers, a file:// URL
        #[qinvokable]
        fn folder(self: &Editor) -> QString;
    }

    impl cxx_qt::Threading for Editor {}
}

#[derive(Default)]
pub struct EditorRust {
    busy: QString,
    error: QString,
    front: QString,
    picture: QString,
    layers: QString,
    clock_top: i32,
    can_undo: bool,
    neo: bool,
    photo_w: i32,
    photo_h: i32,
    style: QString,
    live: QString,
    stills: i32,
    home_wall: QString,
    lock_wall: QString,
    /// the animation just made, to be kept when saving
    made: Option<PathBuf>,
    /// videos whose still picture was already asked for
    asked: std::collections::HashSet<PathBuf>,
    doc: Option<Doc>,
    /// where it came from, and its name among the wallpapers if it is one
    source: PathBuf,
    name: Option<String>,
    /// a new one for each picture opened (late results of others are dropped)
    turn: u32,
    count: u32,
}

/// Between Oswald Bold's digits at 140 px, for the lock screen's cells of 74.
const CLOCK_GAP: f64 = -3.3;

fn home() -> PathBuf {
    PathBuf::from(std::env::var_os("HOME").unwrap_or_default())
}
fn walls() -> PathBuf {
    home().join("Pictures/wallpapers")
}
fn state(name: &str) -> PathBuf {
    std::env::var_os("XDG_STATE_HOME").map(PathBuf::from).unwrap_or_else(|| home().join(".local/state")).join(name)
}
/// The files that say which wallpaper is in use; each theme has its own. Without
/// the lock's, the lock screen shows the home screen's (nx769j-greeter's main.rs).
fn uses() -> (PathBuf, PathBuf) {
    let neo = if is_neo() { "-neo" } else { "" };
    (state(&format!("nx769j-wallpaper{neo}")), state(&format!("nx769j-wallpaper-lock{neo}")))
}
fn used(file: &Path) -> String {
    std::fs::read_to_string(file).unwrap_or_default().trim().to_string()
}
fn local(u: &QString) -> PathBuf {
    PathBuf::from(cxx_qt_lib::QUrl::from(u).to_local_file().map(|p| p.to_string()).unwrap_or_default())
}
/// Written apart and renamed.
fn write(file: &Path, text: &str) -> Result<(), String> {
    let part = file.with_extension("part");
    std::fs::write(&part, text).and_then(|_| std::fs::rename(&part, file)).map_err(|e| e.to_string())
}
/// Puts a wallpaper on "home", "lock" or "both". A lock screen that followed the
/// home screen keeps what it showed when only the home screen changes.
fn put(name: &str, place: &str, (home, lock): (&Path, &Path)) -> Result<(), String> {
    let before = used(home);
    match place {
        "lock" => write(lock, &format!("{name}\n")),
        "home" => {
            if used(lock).is_empty() && !before.is_empty() {
                write(lock, &format!("{before}\n"))?;
            }
            write(home, &format!("{name}\n"))
        }
        "both" => {
            write(home, &format!("{name}\n"))?;
            if lock.exists() { std::fs::remove_file(lock).map_err(|e| e.to_string())?; }
            Ok(())
        }
        _ => Err("sitio desconocido".into()),
    }
}
fn is_neo() -> bool {
    std::fs::read_to_string(state("nx769j-theme")).is_ok_and(|t| t.trim() == "neo")
}
/// The animation of a wallpaper, if it has one.
fn live_file(name: &str) -> PathBuf {
    walls().join(format!(".live/{name}.mp4"))
}
/// In memory (tmpfs), only for this run.
fn tmp() -> PathBuf {
    let d = std::env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(std::env::temp_dir).join("nx769j-fondos");
    let _ = std::fs::create_dir_all(&d);
    d
}

fn json(v: &impl serde::Serialize) -> QString {
    QString::from(&serde_json::to_string(v).unwrap_or_default())
}

fn png(path: &Path, px: &[u8], (w, h): (u32, u32), color: image::ExtendedColorType, small: bool) -> Result<(), String> {
    // written apart and renamed: nobody reads half a file
    let part = path.with_extension("part");
    let out = std::io::BufWriter::new(std::fs::File::create(&part).map_err(|e| e.to_string())?);
    let (c, f) = if small { (CompressionType::Default, FilterType::Adaptive) } else { (CompressionType::Fast, FilterType::Sub) };
    PngEncoder::new_with_quality(out, c, f).write_image(px, w, h, color).map_err(|e| e.to_string())?;
    std::fs::rename(&part, path).map_err(|e| e.to_string())
}

fn url(p: &Path) -> QString {
    // cxx's QUrl would do, but QML takes the text: only what breaks a URL
    let s = p.display().to_string().replace('%', "%25").replace('#', "%23").replace('?', "%3F");
    QString::from(&format!("file://{s}"))
}

/// `nx769j-fondos --mask`: the same result as the app, untouched.
pub fn mask_file(picture: &str, out: &str) -> Result<(), String> {
    let img = layers::cover(&layers::open(Path::new(picture))?.0);
    let m = model::subject(&img, false, &|_| {})?;
    let mut doc = Doc::new(img);
    doc.set_subject(&m);
    let mask = doc.mask();
    println!("{} capas; {}", doc.on().len(), match layers::place(&mask) {
        Place::At(t) => format!("reloj a {t}"), Place::Hidden => "tapa demasiado la hora".into(), Place::Below => "no llega a la hora".into() });
    png(Path::new(out), mask.as_raw(), mask.dimensions(), image::ExtendedColorType::L8, true)
}

impl qobject::Editor {
    fn open(mut self: Pin<&mut Self>, from: &QString, x: f64, y: f64, w: f64, h: f64) {
        let path = local(from);
        self.as_mut().set_error(QString::default());
        self.as_mut().set_live(QString::default());
        self.as_mut().set_front(QString::default());
        self.as_mut().set_picture(QString::default());
        self.as_mut().set_layers(QString::from("[]"));
        self.as_mut().set_can_undo(false);
        self.as_mut().set_style(QString::default());
        self.as_mut().set_neo(is_neo());
        self.as_mut().set_busy(QString::from("Abriendo…"));
        let turn = {
            let mut r = self.as_mut().rust_mut();
            r.turn += 1;
            r.doc = None;
            r.name = None;
            r.made = None;
            r.source = path.clone();
            r.turn
        };
        let whole = w <= 0.0;
        let ui = self.qt_thread();
        std::thread::spawn(move || {
            if let Ok(old) = std::fs::read_dir(tmp()) {
                old.flatten().for_each(|f| { let _ = std::fs::remove_file(f.path()); });
            }
            let made = (|| {
                // one that moves: its animation first, then its first frame as the picture
                let mut live = None;
                let (path, whole) = if moving::moves(&path) {
                    let (out, first) = (tmp().join(format!("anima-{turn}.mp4")), tmp().join(format!("primera-{turn}.png")));
                    let say = |p: f64| {
                        let text = format!("Preparando la animación… {:.0} %", p * 100.0);
                        let _ = ui.queue(move |e| if e.rust().turn == turn { e.set_busy(QString::from(&text)) });
                    };
                    moving::make(&path, if whole { (0.0, 0.0, 0.0, 0.0) } else { (x, y, w, h) }, &out, &first, &say)?;
                    live = Some((out, true));
                    (first, true)
                } else { (path, whole) };
                let (img, rotated) = layers::open(&path)?;
                // one of the wallpapers, untouched: it keeps its file
                let name = if whole && !rotated && path.parent() == Some(walls().as_path()) {
                    path.file_name().map(|n| n.to_string_lossy().into_owned())
                } else { None };
                let img = if whole { img } else {
                    let (iw, ih) = (img.width() as f64, img.height() as f64);
                    let at = |v: f64, max: f64| (v.clamp(0.0, 1.0) * max) as u32;
                    image::imageops::crop_imm(&img, at(x, iw), at(y, ih), at(w, iw).max(1), at(h, ih).max(1)).to_image()
                };
                if let Some(f) = name.as_ref().map(|n| live_file(n)).filter(|f| f.exists()) {
                    live = Some((f, false));
                }
                let size = img.dimensions();
                let style = name.as_ref().and_then(|n| Style::load(&walls(), n)).and_then(|s| serde_json::to_string(&s).ok());
                let mut doc = Doc::new(layers::cover(&img));
                if let Some(m) = name.as_ref().filter(|_| live.is_none()).and_then(|n| image::open(walls().join(format!(".depth/{n}.png"))).ok()) {
                    doc.set_saved(&m.to_luma8());
                }
                let shown = tmp().join(format!("foto-{turn}.png"));
                png(&shown, doc.img.as_raw(), doc.img.dimensions(), image::ExtendedColorType::Rgb8, false)?;
                Ok::<_, String>((doc, name, shown, size, style, live))
            })();
            let _ = ui.queue(move |mut e| {
                if e.rust().turn != turn {
                    return;
                }
                e.as_mut().set_busy(QString::default());
                match made {
                    Ok((doc, name, shown, size, style, live)) => {
                        // no layers on one that moves: they would not follow it
                        let empty = doc.on().is_empty() && live.is_none();
                        let mut r = e.as_mut().rust_mut();
                        r.doc = Some(doc);
                        r.name = name;
                        r.made = live.as_ref().filter(|l| l.1).map(|l| l.0.clone());
                        e.as_mut().set_live(live.map(|l| url(&l.0)).unwrap_or_default());
                        e.as_mut().set_photo_w(size.0 as i32);
                        e.as_mut().set_photo_h(size.1 as i32);
                        e.as_mut().set_style(QString::from(&style.unwrap_or_default()));
                        e.as_mut().set_picture(url(&shown));
                        e.as_mut().show();
                        if empty {
                            e.separate(false);
                        }
                    }
                    Err(m) => e.set_error(QString::from(&m)),
                }
            });
        });
    }

    fn separate(mut self: Pin<&mut Self>, drawing: bool) {
        if !self.busy().is_empty() {
            return;
        }
        let Some(img) = self.rust().doc.as_ref().map(|d| d.img.clone()) else { return };
        let turn = self.rust().turn;
        self.as_mut().set_error(QString::default());
        self.as_mut().set_busy(QString::from("Separando las capas…"));
        let ui = self.qt_thread();
        std::thread::spawn(move || {
            let say = ui.clone();
            let found = model::subject(&img, drawing, &move |p| {
                let text = if p < 1.0 { format!("Descargando el modelo… {:.0} %", p * 100.0) } else { "Separando las capas…".into() };
                let _ = say.queue(move |e| if e.rust().turn == turn { e.set_busy(QString::from(&text)) });
            });
            let _ = ui.queue(move |mut e| {
                if e.rust().turn != turn {
                    return;
                }
                e.as_mut().set_busy(QString::default());
                match found {
                    Ok(m) => {
                        if let Some(d) = e.as_mut().rust_mut().doc.as_mut() {
                            d.set_subject(&m);
                        }
                        e.show();
                    }
                    Err(m) => e.set_error(QString::from(&m)),
                }
            });
        });
    }

    /// After each change: what QML shows.
    fn show(mut self: Pin<&mut Self>) {
        let start = std::time::Instant::now();
        let made = {
            let mut r = self.as_mut().rust_mut();
            r.count += 1;
            let (turn, n) = (r.turn, r.count);
            let Some(d) = r.doc.as_ref() else { return };
            let mask = d.mask();
            let front = d.front(&mask);
            let file = tmp().join(format!("delante-{turn}-{n}.png"));
            let _ = std::fs::remove_file(tmp().join(format!("delante-{turn}-{}.png", n.saturating_sub(3))));
            png(&file, front.as_raw(), front.dimensions(), image::ExtendedColorType::Rgba8, false)
                .map(|_| (file, d.on(), d.can_undo(), layers::place(&mask)))
        };
        match made {
            Ok((file, on, undo, place)) => {
                self.as_mut().set_front(url(&file));
                self.as_mut().set_layers(QString::from(&serde_json::to_string(&on).unwrap_or_default()));
                self.as_mut().set_can_undo(undo);
                self.set_clock_top(match place { Place::At(t) => t, Place::Hidden => -1, Place::Below => -2 });
            }
            Err(m) => self.set_error(QString::from(&m)),
        }
        if std::env::var_os("FONDOS_TIMES").is_some() {
            eprintln!("show: {:?}", start.elapsed());
        }
    }

    fn edit<T: Default>(mut self: Pin<&mut Self>, f: impl FnOnce(&mut Doc) -> T) -> T {
        if !self.busy().is_empty() {
            return T::default();
        }
        let out = match self.as_mut().rust_mut().doc.as_mut() {
            Some(d) => f(d),
            None => return T::default(),
        };
        self.show();
        out
    }

    fn toggle(self: Pin<&mut Self>, layer: i32) {
        self.edit(|d| d.toggle(layer.max(0) as usize))
    }
    fn tap(self: Pin<&mut Self>, x: f64, y: f64) -> bool {
        self.edit(|d| d.tap(x, y))
    }
    fn stroke(self: Pin<&mut Self>, points: &QString, radius: f64, add: bool) {
        let pts: Vec<(f64, f64)> = serde_json::from_str(&points.to_string()).unwrap_or_default();
        self.edit(|d| d.stroke(&pts, radius, add))
    }
    fn undo(self: Pin<&mut Self>) {
        self.edit(|d| d.undo())
    }

    fn save(mut self: Pin<&mut Self>, place: &QString, style: &QString) -> QString {
        self.as_mut().set_error(QString::default());
        let done = (|| {
            let r = self.rust();
            let d = r.doc.as_ref().ok_or("No hay ninguna foto abierta")?;
            let name = match &r.name {
                Some(n) => n.clone(),
                None => {
                    std::fs::create_dir_all(walls()).map_err(|e| e.to_string())?;
                    let stem: String = r.source.file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default()
                        .chars().map(|c| if c.is_alphanumeric() || "-_".contains(c) { c } else { '-' }).take(60).collect();
                    let stem = if stem.is_empty() { "fondo".to_string() } else { stem };
                    let name = (1..).map(|i| if i == 1 { format!("{stem}.jpg") } else { format!("{stem}-{i}.jpg") })
                        .find(|n| {
                            // nor one whose picture was deleted: it would take over its animation or its layers
                            !walls().join(n).exists() && !live_file(n).exists() && !walls().join(format!(".depth/{n}.png")).exists()
                        }).expect("a free name");
                    let part = walls().join(format!(".{name}.part"));
                    let out = std::io::BufWriter::new(std::fs::File::create(&part).map_err(|e| e.to_string())?);
                    d.img.write_with_encoder(image::codecs::jpeg::JpegEncoder::new_with_quality(out, 95)).map_err(|e| e.to_string())?;
                    // the mask first (below); then the picture appears
                    name
                }
            };
            if r.live.is_empty() {
                let depth = walls().join(".depth");
                std::fs::create_dir_all(&depth).map_err(|e| e.to_string())?;
                let mask = d.mask();
                png(&depth.join(format!("{name}.png")), mask.as_raw(), mask.dimensions(), image::ExtendedColorType::L8, true)?;
            }
            if let Some(made) = &r.made {
                // from memory to the disk: copied apart and renamed
                let file = live_file(&name);
                std::fs::create_dir_all(walls().join(".live")).map_err(|e| e.to_string())?;
                let part = file.with_extension("part");
                std::fs::copy(made, &part).and_then(|_| std::fs::rename(&part, &file)).map_err(|e| e.to_string())?;
            }
            // the lock screen's layout: written apart and renamed, as the lock may be reading it
            let lock = walls().join(".lock");
            let file = lock.join(format!("{name}.json"));
            let style = style.to_string();
            if style.is_empty() {
                if file.exists() {
                    std::fs::remove_file(&file).map_err(|e| e.to_string())?;
                }
            } else {
                let style = Style::parse(&style).ok_or("el diseño no es válido")?;
                std::fs::create_dir_all(&lock).map_err(|e| e.to_string())?;
                let part = lock.join(format!("{name}.part"));
                std::fs::write(&part, serde_json::to_string_pretty(&style).map_err(|e| e.to_string())?).map_err(|e| e.to_string())?;
                std::fs::rename(&part, &file).map_err(|e| e.to_string())?;
            }
            if r.name.is_none() {
                std::fs::rename(walls().join(format!(".{name}.part")), walls().join(&name)).map_err(|e| e.to_string())?;
            }
            let place = place.to_string();
            if !place.is_empty() {
                let (home, lock) = uses();
                put(&name, &place, (&home, &lock))?;
            }
            Ok::<_, String>(name)
        })();
        match done {
            Ok(name) => {
                {
                    let mut r = self.as_mut().rust_mut();
                    r.name = Some(name.clone());
                    r.made = None;
                }
                self.look();
                QString::from(&name)
            }
            Err(m) => {
                self.set_error(QString::from(&format!("No se pudo guardar: {m}")));
                QString::default()
            }
        }
    }

    fn put(mut self: Pin<&mut Self>, name: &QString, place: &QString) -> bool {
        self.as_mut().set_error(QString::default());
        let (home, lock) = uses();
        let done = put(&name.to_string(), &place.to_string(), (&home, &lock));
        self.as_mut().look();
        if let Err(m) = &done {
            self.set_error(QString::from(&format!("No se pudo poner: {m}")));
        }
        done.is_ok()
    }
    fn look(mut self: Pin<&mut Self>) {
        let (home, lock) = uses();
        let home = used(&home);
        // as the lock screen does: gone or none, the home screen's
        let lock = Some(used(&lock)).filter(|n| !n.is_empty() && walls().join(n).is_file()).unwrap_or_else(|| home.clone());
        self.as_mut().set_home_wall(QString::from(&home));
        self.set_lock_wall(QString::from(&lock));
    }
    fn moves(&self, from: &QString) -> bool {
        moving::moves(&local(from))
    }
    fn has_live(&self, name: &QString) -> bool {
        live_file(&name.to_string()).exists()
    }
    fn still(mut self: Pin<&mut Self>, from: &QString) -> QString {
        let path = local(from);
        if !moving::is_video(&path) {
            return from.clone();
        }
        let file = moving::still_path(&path);
        if file.exists() {
            return url(&file);
        }
        if self.as_mut().rust_mut().asked.insert(path.clone()) {
            let ui = self.qt_thread();
            std::thread::spawn(move || {
                let _ = moving::still(&path);
                let _ = ui.queue(|mut e| { let n = e.rust().stills + 1; e.as_mut().set_stills(n) });
            });
        }
        QString::default()
    }

    fn has_layers(&self, name: &QString) -> bool {
        // an empty mask of the screen's size weighs some 5 KB at most
        std::fs::metadata(walls().join(format!(".depth/{name}.png"))).is_ok_and(|m| m.len() > 6500)
    }
    fn has_style(&self, name: &QString) -> bool {
        walls().join(format!(".lock/{name}.json")).exists()
    }
    fn info(&self, from: &QString) -> QString {
        let path = cxx_qt_lib::QUrl::from(from).to_local_file().map(|p| p.to_string()).unwrap_or_default();
        if moving::is_video(Path::new(&path)) {
            let mb = std::fs::metadata(&path).map(|m| m.len()).unwrap_or(0) as f64 / 1e6;
            return QString::from(&format!("vídeo · {mb:.1} MB").replace('.', ","));
        }
        let size = image::ImageReader::open(&path).and_then(|r| r.with_guessed_format()).ok().and_then(|r| r.into_dimensions().ok());
        let mb = std::fs::metadata(&path).map(|m| m.len()).unwrap_or(0) as f64 / 1e6;
        QString::from(&size.map(|(w, h)| format!("{w} × {h} · {mb:.1} MB").replace('.', ",")).unwrap_or_default())
    }
    /// The same places as in the lock screen's main.rs (`Greeter::new`,
    /// `start_depth`): change both alike.
    fn ordinary(&self) -> QString {
        let top = self.rust().clock_top;
        let (mut clock, mut date, mut logos) = (Item::clock(), Item::date(), Item::icon("\u{F303}", "\u{F359}"));
        clock.behind = top >= 0;
        date.behind = false;
        logos.behind = false;
        // clock.rs gives each digit 74 px
        clock.gap = CLOCK_GAP;
        let mut items = vec![];
        if top >= 0 {
            clock.y = top as f64 + 75.0;
            date.y = top as f64 - 22.0;
            logos.y = top as f64 - 100.0;
        } else {
            clock.y = 215.0;
            date.y = 312.0;
            date.x = 558.0 - 34.0 - Painter::new(&date).size().0 / 2.0;
            logos.y = 404.0;
        }
        items.push(clock);
        items.push(date);
        if top < 0 || top >= 240 {
            items.push(logos);
        }
        json(&Style { items, ..Style::default() })
    }
    fn new_item(&self, kind: &QString, text: &QString) -> QString {
        let item = match kind.to_string().as_str() {
            "clock" => Item::clock(),
            "date" => Item::date(),
            _ => Item { y: 620.0, ..Item::icon(&text.to_string(), "") },
        };
        json(&Item { behind: false, ..item })
    }
    fn fonts(&self) -> QString {
        json(&nx769j_scene::fonts())
    }
    fn icons(&self) -> QString {
        QString::from(include_str!("../glyphs.txt"))
    }
    fn shaded(&self, _front: &QString, shade: f64) -> QString {
        let r = self.rust();
        let Some(d) = r.doc.as_ref() else { return QString::default() };
        // grey level and opacity: main.rs `load_wallpaper` of the lock screen
        let (grey, opacity) = if r.neo { (255.0, 0.45) } else { (0.0, 0.22) };
        let opacity = if shade < 0.0 { opacity } else { shade as f32 };
        let mut front = d.front(&d.mask());
        front.pixels_mut().for_each(|p| (0..3).for_each(|c| p[c] = (p[c] as f32 * (1.0 - opacity) + grey * opacity) as u8));
        let file = tmp().join(format!("ver-{}-{}-{:.0}.png", r.turn, r.count, opacity * 1000.0));
        match png(&file, front.as_raw(), front.dimensions(), image::ExtendedColorType::Rgba8, false) {
            Ok(()) => url(&file),
            Err(_) => QString::default(),
        }
    }
    fn folder(&self) -> QString {
        url(&walls())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn home_and_lock_apart() {
        let d = std::env::temp_dir().join(format!("fondos-put-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        let (home, lock) = (d.join("w"), d.join("w-lock"));
        let go = |n: &str, p: &str| { put(n, p, (&home, &lock)).unwrap(); (used(&home), used(&lock)) };
        let is = |a: &str, b: &str| (a.to_string(), b.to_string());
        assert_eq!(go("a", "both"), is("a", ""));
        // the lock followed: it keeps what it showed
        assert_eq!(go("b", "home"), is("b", "a"));
        assert_eq!(go("c", "home"), is("c", "a"));
        assert_eq!(go("d", "lock"), is("c", "d"));
        assert_eq!(go("e", "both"), is("e", ""));
        assert!(put("a", "nowhere", (&home, &lock)).is_err());
        std::fs::remove_dir_all(&d).unwrap();
    }
}
