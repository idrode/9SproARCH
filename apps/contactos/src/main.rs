//! Contactos: the phone's address book. QML on top (qml/, built into the
//! binary as the "Contactos" QML module), Rust below (book.rs: the
//! evolution-data-server address book over D-Bus).

mod book;
mod photo;
mod vcard;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

fn main() {
    if std::env::args().any(|a| a == "--selftest") {
        match book::selftest() {
            Ok(()) => println!("selftest: crear, modificar y borrar OK"),
            Err(e) => {
                eprintln!("selftest: FALLO: {e}");
                std::process::exit(1);
            }
        }
        return;
    }
    let mut app = QGuiApplication::new();
    // the Wayland app id: matches nx769j-contactos.desktop (icon, dock, recents)
    QGuiApplication::set_desktop_file_name(&QString::from("nx769j-contactos"));
    let mut engine = QQmlApplicationEngine::new();
    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from("qrc:/qt/qml/Contactos/qml/Main.qml"));
    }
    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
