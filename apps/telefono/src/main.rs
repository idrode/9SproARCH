//! Teléfono and Mensajes: one program, three ways to run it.
//!   nx769j-telefono [tel:NUMBER | --llamada]   the phone window
//!   nx769j-telefono --mensajes [sms:NUMBER]    the messages window
//!   nx769j-telefono --daemon                   the background service: the
//!       modem's calls and SMS, the call audio, the history, the notices
//!   nx769j-telefono --do hangup|answer|speaker|mute   for the shell
//!   nx769j-telefono --importar                 GNOME Calls' and Chatty's history
//! The windows only talk to the service (D-Bus, org.nx769j.Telefono).

mod book;
mod daemon;
mod db;
mod modem;
mod num;
#[path = "../../contactos/src/photo.rs"]
#[allow(dead_code)]
mod photo;
mod ui;
#[path = "../../contactos/src/vcard.rs"]
#[allow(dead_code)]
mod vcard;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

pub const BUS: &str = "org.nx769j.Telefono";
pub const PATH: &str = "/org/nx769j/Telefono";
pub const IFACE: &str = "org.nx769j.Telefono1";

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let has = |a: &str| args.iter().any(|x| x == a);
    if has("--daemon") {
        if let Err(e) = daemon::run() {
            eprintln!("telefono: {e}");
            std::process::exit(1);
        }
        return;
    }
    if has("--importar") {
        match db::Db::open().and_then(|d| d.import()) {
            Ok((c, m)) => println!("importados: {c} llamadas, {m} mensajes"),
            Err(e) => {
                eprintln!("importar: {e}");
                std::process::exit(1);
            }
        }
        return;
    }
    if let Some(i) = args.iter().position(|a| a == "--do") {
        let arg = |n: usize| args.get(i + n).cloned().unwrap_or_default();
        if let Err(e) = ui::order(&arg(1), &arg(2), &arg(3)) {
            eprintln!("telefono: {e}");
            std::process::exit(1);
        }
        return;
    }

    let messages = has("--mensajes");
    let what = args.iter().find(|a| *a != "--mensajes").cloned().unwrap_or_default();
    // one window of each: a second start hands its argument to the first
    if !ui::claim(messages, &what) {
        return;
    }
    let (id, page) = if messages { ("nx769j-mensajes", "Messages") } else { ("nx769j-telefono", "Phone") };
    let mut app = QGuiApplication::new();
    QGuiApplication::set_desktop_file_name(&QString::from(id));
    let mut engine = QQmlApplicationEngine::new();
    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from(&format!("qrc:/qt/qml/Telefono/qml/{page}.qml")));
    }
    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
