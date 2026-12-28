//! Fondos: wallpapers in layers, for the lock screen's depth effect (the
//! clock behind the picture's subject, rust/nx769j-greeter/src/depth.rs).
//! QML on top (qml/, the "Fondos" module), Rust below: layers.rs (the
//! picture and its layers), model.rs (finds the subject), moving.rs (videos and GIFs), editor.rs (what
//! QML calls). lockitem.rs draws the lock screen's clock, date and
//! icons with the lock screen's own code (rust/nx769j-scene).

mod editor;
mod layers;
mod lockitem;
mod model;
mod moving;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    // without a window: nx769j-fondos --mask PICTURE OUT.png
    if args.len() == 4 && args[1] == "--mask" {
        if let Err(e) = editor::mask_file(&args[2], &args[3]) {
            eprintln!("{e}");
            std::process::exit(1);
        }
        return;
    }
    let mut app = QGuiApplication::new();
    QGuiApplication::set_desktop_file_name(&QString::from("nx769j-fondos"));
    let mut engine = QQmlApplicationEngine::new();
    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from("qrc:/qt/qml/Fondos/qml/Main.qml"));
    }
    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
