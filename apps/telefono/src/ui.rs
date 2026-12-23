//! `Tel`, what the QML side sees: the service's data and orders. No state of
//! its own.

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use std::io::Write;
use std::pin::Pin;
use std::process::{Command, Stdio};
use std::sync::mpsc::{channel, Receiver, Sender};
use std::sync::{Mutex, OnceLock};
use std::time::Duration;
use zbus::blocking::{connection::Builder, Connection, MessageIterator};

use crate::{num, BUS, IFACE, PATH};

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
        type Tel = super::TelRust;

        /// "state", "calls", "messages": read it again
        #[qsignal]
        fn changed(self: Pin<&mut Tel>, what: &QString);
        #[qsignal]
        fn failed(self: Pin<&mut Tel>, text: &QString);
        /// what this window was opened for, now or by a second start
        #[qsignal]
        fn opened(self: Pin<&mut Tel>, what: &QString);

        /// JSON ("" if the service does not answer)
        #[qinvokable]
        fn get(self: Pin<&mut Tel>, what: &QString, arg: &QString) -> QString;
        #[qinvokable]
        fn order(self: Pin<&mut Tel>, what: &QString, a: &QString, b: &QString);
        /// starts listening, and gives `opened` its first value
        #[qinvokable]
        fn start(self: Pin<&mut Tel>);
        /// same person (with or without the prefix) -> same key
        #[qinvokable]
        fn key(self: &Tel, number: &QString) -> QString;
        #[qinvokable]
        fn copy(self: &Tel, text: &QString);
        /// "phone", "messages", "contacts" or a web address
        #[qinvokable]
        fn launch(self: &Tel, what: &QString, arg: &QString);
    }
    impl cxx_qt::Threading for Tel {}
}

#[derive(Default)]
pub struct TelRust {
    conn: Option<Connection>,
}

fn session() -> zbus::Result<Connection> {
    Builder::session()?.method_timeout(Duration::from_secs(10)).build()
}

pub fn order(what: &str, a: &str, b: &str) -> zbus::Result<()> {
    session()?.call_method(Some(BUS), PATH, Some(IFACE), "Do", &(what, a, b)).map(drop)
}

// ── one window of each ──
struct Door(Mutex<Sender<String>>);

#[zbus::interface(name = "org.nx769j.Telefono.Window")]
impl Door {
    fn open(&self, what: String) {
        let _ = self.0.lock().unwrap_or_else(|e| e.into_inner()).send(what);
    }
}

static KNOCKS: OnceLock<Mutex<Option<Receiver<String>>>> = OnceLock::new();
static DOOR: OnceLock<Connection> = OnceLock::new();

/// False if that window is already open: it gets `what`, and the focus.
pub fn claim(messages: bool, what: &str) -> bool {
    let (name, class) = if messages {
        ("org.nx769j.Telefono.Messages", "nx769j-mensajes")
    } else {
        ("org.nx769j.Telefono.Phone", "nx769j-telefono")
    };
    let (tx, rx) = channel();
    let _ = tx.send(what.to_string());
    let made = Builder::session()
        .and_then(|b| b.serve_at("/", Door(Mutex::new(tx))))
        .and_then(|b| b.build());
    let Ok(conn) = made else { return true };
    use zbus::fdo::RequestNameFlags as F;
    if conn.request_name_with_flags(name, F::DoNotQueue.into()).is_ok() {
        let _ = KNOCKS.set(Mutex::new(Some(rx)));
        let _ = DOOR.set(conn);
        return true;
    }
    let _ = conn.call_method(Some(name), "/", Some("org.nx769j.Telefono.Window"), "Open", &(what,));
    let _ = Command::new("hyprctl")
        .args(["dispatch", &format!("hl.dsp.focus({{ window = \"class:{class}\" }})")])
        .stdout(Stdio::null()).stderr(Stdio::null()).status();
    false
}

fn spawn(cmd: &str, args: &[&str]) {
    let r = Command::new(cmd).args(args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn();
    match r {
        Ok(mut c) => { std::thread::spawn(move || c.wait()); }
        Err(e) => eprintln!("telefono: {cmd}: {e}"),
    }
}

impl qobject::Tel {
    fn call(mut self: Pin<&mut Self>, method: &str, args: &[&str]) -> Option<String> {
        if self.rust().conn.is_none() {
            let c = session().ok();
            self.as_mut().rust_mut().conn = c;
        }
        let c = self.rust().conn.clone()?;
        let r = match args {
            [a, b, d] => c.call_method(Some(BUS), PATH, Some(IFACE), method, &(*a, *b, *d)),
            [a, b] => c.call_method(Some(BUS), PATH, Some(IFACE), method, &(*a, *b)),
            _ => return None,
        };
        match r {
            Ok(m) => Some(m.body().deserialize::<String>().unwrap_or_default()),
            Err(e) => {
                eprintln!("telefono: {method}: {e}");
                None
            }
        }
    }

    pub fn get(self: Pin<&mut Self>, what: &QString, arg: &QString) -> QString {
        QString::from(&self.call("Get", &[&what.to_string(), &arg.to_string()]).unwrap_or_default())
    }

    pub fn order(mut self: Pin<&mut Self>, what: &QString, a: &QString, b: &QString) {
        let ok = self.as_mut().call("Do", &[&what.to_string(), &a.to_string(), &b.to_string()]);
        if ok.is_none() {
            self.failed(&QString::from("El servicio del teléfono no responde"));
        }
    }

    pub fn start(self: Pin<&mut Self>) {
        let Some(rx) = KNOCKS.get().and_then(|k| k.lock().ok()?.take()) else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            for what in rx {
                if qt.queue(move |t| t.opened(&QString::from(&what))).is_err() { return }
            }
        });
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let Ok(c) = Connection::session() else { return };
            let it = MessageIterator::from(&c);
            for r in [
                format!("type='signal',interface='{IFACE}'"),
                format!("type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0='{BUS}'"),
            ] {
                let _ = c.call_method(Some("org.freedesktop.DBus"), "/org/freedesktop/DBus", Some("org.freedesktop.DBus"), "AddMatch", &(r,));
            }
            for m in it.flatten() {
                let h = m.header();
                let Some(member) = h.member().map(|x| x.to_string()) else { continue };
                let what = match member.as_str() {
                    "Changed" | "Failed" => m.body().deserialize::<(String,)>().map(|x| x.0).unwrap_or_default(),
                    "NameOwnerChanged" => "all".to_string(), // the service started again
                    _ => continue,
                };
                let r = qt.queue(move |t| {
                    let q = QString::from(&what);
                    if member == "Failed" { t.failed(&q) } else { t.changed(&q) }
                });
                if r.is_err() { return }
            }
        });
    }

    pub fn key(&self, number: &QString) -> QString {
        QString::from(&num::key(&number.to_string()))
    }

    pub fn copy(&self, text: &QString) {
        let r = Command::new("wl-copy").stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::null()).spawn();
        if let Ok(mut c) = r {
            if let Some(mut i) = c.stdin.take() { let _ = i.write_all(text.to_string().as_bytes()); }
            std::thread::spawn(move || c.wait());
        }
    }

    pub fn launch(&self, what: &QString, arg: &QString) {
        let (what, arg) = (what.to_string(), arg.to_string());
        let me = std::env::current_exe().map(|p| p.to_string_lossy().into_owned()).unwrap_or_default();
        match what.as_str() {
            "phone" => spawn(&me, &[&format!("tel:{arg}")]),
            "messages" => spawn(&me, &["--mensajes", &format!("sms:{arg}")]),
            "contacts" => spawn(&me.replace("nx769j-telefono", "nx769j-contactos"), &[]),
            "web" if arg.starts_with("https://") || arg.starts_with("http://") => spawn("xdg-open", &[&arg]),
            _ => {}
        }
    }
}
