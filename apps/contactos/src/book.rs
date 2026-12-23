//! The address book: evolution-data-server's "system-address-book" over
//! D-Bus (the same book GNOME Contacts, Calls and Chatty read), and the
//! QObject the QML side calls (`Book`, a QML singleton).

use std::collections::HashMap;
use std::pin::Pin;
use std::process::{Command, Stdio};

use cxx_qt::CxxQtType;
use cxx_qt_lib::QString;
use zbus::blocking::Connection;

use crate::photo;
use crate::vcard::{self, Contact};

const BUS: &str = "org.gnome.evolution.dataserver.AddressBook10";
const FACTORY_PATH: &str = "/org/gnome/evolution/dataserver/AddressBookFactory";
const FACTORY_IFACE: &str = "org.gnome.evolution.dataserver.AddressBookFactory";
const BOOK_IFACE: &str = "org.gnome.evolution.dataserver.AddressBook";
const SOURCE: &str = "system-address-book";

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
        /// bumped every time the contacts change (here or in another program)
        #[qproperty(i32, revision)]
        /// the last error, empty when all went well
        #[qproperty(QString, error)]
        type Book = super::BookRust;

        /// all contacts, a JSON array
        #[qinvokable]
        fn contacts(self: Pin<&mut Book>) -> QString;
        /// a contact (JSON) created or changed; returns its uid ("" on error)
        #[qinvokable]
        fn save(self: Pin<&mut Book>, json: &QString) -> QString;
        #[qinvokable]
        fn remove(self: Pin<&mut Book>, uid: &QString) -> bool;
        /// read the book again if another program changed it
        #[qinvokable]
        fn refresh(self: Pin<&mut Book>);
        #[qinvokable]
        fn call(self: Pin<&mut Book>, number: &QString);
        #[qinvokable]
        fn message(self: Pin<&mut Book>, number: &QString);
        #[qinvokable]
        fn email(self: Pin<&mut Book>, address: &QString);
        /// the contact's vCard to the clipboard
        #[qinvokable]
        fn share(self: Pin<&mut Book>, uid: &QString) -> bool;
    }
}

pub struct BookRust {
    revision: i32,
    error: QString,
    conn: Option<Connection>,
    path: String,
    bus: String,
    /// uid -> the card as the book has it
    cards: HashMap<String, String>,
    book_rev: String,
}

impl Default for BookRust {
    fn default() -> Self {
        let mut b = BookRust {
            revision: 0,
            error: QString::default(),
            conn: None,
            path: String::new(),
            bus: String::new(),
            cards: HashMap::new(),
            book_rev: String::new(),
        };
        let err = match b.open() {
            Err(e) => Some(format!("No se pudo abrir la agenda: {e}")),
            Ok(()) => b.load().err().map(|e| format!("No se pudo leer la agenda: {e}")),
        };
        match err {
            Some(msg) => {
                eprintln!("contactos: {msg}");
                b.error = QString::from(&msg);
            }
            None => eprintln!("contactos: {} contactos en {SOURCE}", b.cards.len()),
        }
        b
    }
}

impl BookRust {
    fn open(&mut self) -> zbus::Result<()> {
        let conn = Connection::session()?;
        let reply = conn.call_method(Some(BUS), FACTORY_PATH, Some(FACTORY_IFACE), "OpenAddressBook", &(SOURCE,))?;
        let (path, bus): (String, String) = reply.body().deserialize()?;
        conn.call_method(Some(bus.as_str()), path.as_str(), Some(BOOK_IFACE), "Open", &())?;
        self.conn = Some(conn);
        self.path = path;
        self.bus = bus;
        Ok(())
    }

    fn conn(&self) -> zbus::Result<&Connection> {
        self.conn.as_ref().ok_or_else(|| zbus::Error::Failure("sin conexión".into()))
    }

    fn call<B>(&self, method: &str, body: &B) -> zbus::Result<zbus::message::Message>
    where
        B: serde::Serialize + zbus::zvariant::DynamicType,
    {
        self.conn()?.call_method(Some(self.bus.as_str()), self.path.as_str(), Some(BOOK_IFACE), method, body)
    }

    fn book_revision(&self) -> zbus::Result<String> {
        let reply = self.conn()?.call_method(
            Some(self.bus.as_str()),
            self.path.as_str(),
            Some("org.freedesktop.DBus.Properties"),
            "Get",
            &(BOOK_IFACE, "Revision"),
        )?;
        let v: zbus::zvariant::OwnedValue = reply.body().deserialize()?;
        Ok(String::try_from(v).unwrap_or_default())
    }

    fn load(&mut self) -> zbus::Result<()> {
        let reply = self.call("GetContactList", &("",))?;
        let list: Vec<String> = reply.body().deserialize()?;
        self.cards = list.into_iter().map(|card| (vcard::parse(&card).uid, card)).collect();
        self.book_rev = self.book_revision().unwrap_or_default();
        Ok(())
    }

    fn sorted(&self) -> Vec<Contact> {
        let mut v: Vec<Contact> = self.cards.values().map(|c| vcard::parse(c)).collect();
        v.sort_by_key(|c| c.full.to_lowercase());
        v
    }
}

fn spawn(cmd: &str, args: &[&str]) -> bool {
    Command::new(cmd)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .is_ok()
}

fn phone() -> String {
    let name = "nx769j-telefono";
    std::env::current_exe().map(|p| p.with_file_name(name).to_string_lossy().into_owned()).unwrap_or(name.into())
}

/// A number as the dialer takes it: digits and a leading +.
fn dialable(n: &str) -> String {
    let n = n.trim();
    let plus = n.starts_with('+');
    let digits: String = n.chars().filter(|c| c.is_ascii_digit() || *c == '*' || *c == '#').collect();
    if plus { format!("+{digits}") } else { digits }
}

impl qobject::Book {
    fn fail(mut self: Pin<&mut Self>, what: &str, e: impl std::fmt::Display) {
        let msg = format!("{what}: {e}");
        eprintln!("contactos: {msg}");
        self.as_mut().set_error(QString::from(&msg));
    }

    fn changed(mut self: Pin<&mut Self>) {
        let r = *self.revision() + 1;
        self.as_mut().set_revision(r);
    }

    pub fn contacts(self: Pin<&mut Self>) -> QString {
        let list = self.rust().sorted();
        QString::from(&serde_json::to_string(&list).unwrap_or_else(|_| "[]".into()))
    }

    pub fn save(mut self: Pin<&mut Self>, json: &QString) -> QString {
        let c: Contact = match serde_json::from_str(&json.to_string()) {
            Ok(c) => c,
            Err(e) => {
                self.fail("Datos no válidos", e);
                return QString::default();
            }
        };
        let original = self.rust().cards.get(&c.uid).cloned();
        let new_photo = match c.photo_new.as_ref().filter(|p| !p.path.is_empty()).map(photo::make) {
            Some(Ok(p)) => Some(p),
            Some(Err(e)) => {
                self.fail("Foto", e);
                return QString::default();
            }
            None => None,
        };
        let card = vcard::write(&c, original.as_deref(), new_photo.as_deref());
        let result = if original.is_some() {
            self.rust().call("ModifyContacts", &(vec![card], 0u32)).map(|_| c.uid.clone())
        } else {
            self.rust().call("CreateContacts", &(vec![card], 0u32)).and_then(|r| {
                let uids: Vec<String> = r.body().deserialize()?;
                Ok(uids.into_iter().next().unwrap_or_default())
            })
        };
        match result {
            Ok(uid) => {
                if let Err(e) = self.as_mut().rust_mut().load() {
                    self.as_mut().fail("No se pudo releer la agenda", e);
                }
                self.as_mut().set_error(QString::default());
                self.as_mut().changed();
                QString::from(&uid)
            }
            Err(e) => {
                self.fail("No se pudo guardar", e);
                QString::default()
            }
        }
    }

    pub fn remove(mut self: Pin<&mut Self>, uid: &QString) -> bool {
        let uid = uid.to_string();
        match self.rust().call("RemoveContacts", &(vec![uid], 0u32)) {
            Ok(_) => {
                let _ = self.as_mut().rust_mut().load();
                self.as_mut().changed();
                true
            }
            Err(e) => {
                self.fail("No se pudo borrar", e);
                false
            }
        }
    }

    pub fn refresh(mut self: Pin<&mut Self>) {
        if self.rust().conn.is_none() {
            if let Err(e) = self.as_mut().rust_mut().open() {
                self.fail("No se pudo abrir la agenda", e);
                return;
            }
        }
        let rev = self.rust().book_revision().unwrap_or_default();
        if !rev.is_empty() && rev == self.rust().book_rev {
            return;
        }
        match self.as_mut().rust_mut().load() {
            Ok(()) => {
                self.as_mut().set_error(QString::default());
                self.changed();
            }
            Err(e) => self.fail("No se pudo leer la agenda", e),
        }
    }

    // Calls and messages: our own Teléfono and Mensajes (apps/telefono),
    // installed next to this program.
    pub fn call(self: Pin<&mut Self>, number: &QString) {
        let n = dialable(&number.to_string());
        if !n.is_empty() && !spawn(&phone(), &[&format!("tel:{n}")]) {
            self.fail("No se pudo llamar", "nx769j-telefono no arranca");
        }
    }

    pub fn message(self: Pin<&mut Self>, number: &QString) {
        let n = dialable(&number.to_string());
        if !n.is_empty() && !spawn(&phone(), &["--mensajes", &format!("sms:{n}")]) {
            self.fail("No se pudo abrir Mensajes", "nx769j-telefono no arranca");
        }
    }

    pub fn email(self: Pin<&mut Self>, address: &QString) {
        let a = address.to_string();
        if !spawn("xdg-open", &[&format!("mailto:{}", a.trim())]) {
            self.fail("No se pudo abrir el correo", "xdg-open no arranca");
        }
    }

    pub fn share(self: Pin<&mut Self>, uid: &QString) -> bool {
        let Some(card) = self.rust().cards.get(&uid.to_string()).cloned() else { return false };
        let child = Command::new("wl-copy")
            .args(["--type", "text/vcard"])
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
        match child {
            Ok(mut ch) => {
                use std::io::Write;
                let ok = ch.stdin.take().map(|mut s| s.write_all(card.as_bytes()).is_ok()).unwrap_or(false);
                let _ = ch.wait();
                ok
            }
            Err(e) => {
                self.fail("No se pudo copiar", e);
                false
            }
        }
    }
}

/// `nx769j-contactos --selftest`: create a throwaway contact in the real
/// book, change it, check what the book kept, delete it. Touches no other
/// contact.
pub fn selftest() -> Result<(), String> {
    let mut b = BookRust::default();
    if b.conn.is_none() {
        return Err(b.error.to_string());
    }
    let before = b.cards.len();
    let mut c = Contact {
        first: "Prueba".into(),
        last: "Contactos".into(),
        phones: vec![vcard::Phone { label: "Móvil".into(), number: "+34 600 000 000".into() }],
        emails: vec!["prueba@example.org".into()],
        bday: "14/03/1990".into(),
        notes: "una\ndos; tres".into(),
        ..Default::default()
    };
    let r = b.call("CreateContacts", &(vec![vcard::write(&c, None, None)], 0u32)).map_err(|e| format!("crear: {e}"))?;
    let uids: Vec<String> = r.body().deserialize().map_err(|e| e.to_string())?;
    let uid = uids.into_iter().next().ok_or("crear: sin uid")?;
    let cleanup = |b: &BookRust| {
        let _ = b.call("RemoveContacts", &(vec![uid.clone()], 0u32));
    };
    let check = (|| -> Result<(), String> {
        b.load().map_err(|e| e.to_string())?;
        let orig = b.cards.get(&uid).cloned().ok_or("no aparece tras crear")?;
        c = vcard::parse(&orig);
        if c.first != "Prueba" || c.phones.len() != 1 || c.notes != "una\ndos; tres" || c.bday != "14/03/1990" {
            return Err(format!("leído distinto: {c:?}"));
        }
        c.first = "Prueba2".into();
        c.favorite = true;
        c.phones.push(vcard::Phone { label: "Casa".into(), number: "943 00 00 00".into() });
        // a photo: a made-up 300x200 picture, its right square
        let tmp = std::env::temp_dir().join("nx769j-contactos-selftest.png");
        image::RgbImage::from_fn(300, 200, |x, _| image::Rgb([(x % 256) as u8, 120, 200]))
            .save(&tmp)
            .map_err(|e| e.to_string())?;
        let crop = photo::Crop { path: format!("file://{}", tmp.display()), x: 1.0 / 3.0, y: 0.0, size: 2.0 / 3.0 };
        let pic = photo::make(&crop)?;
        let _ = std::fs::remove_file(&tmp);
        b.call("ModifyContacts", &(vec![vcard::write(&c, Some(&orig), Some(&pic))], 0u32)).map_err(|e| format!("modificar: {e}"))?;
        b.load().map_err(|e| e.to_string())?;
        let m = vcard::parse(b.cards.get(&uid).ok_or("no aparece tras modificar")?);
        if m.first != "Prueba2" || !m.favorite || m.phones.len() != 2 || m.phones[1].label != "Casa" {
            return Err(format!("modificado distinto: {m:?}"));
        }
        let shown = m.photo.strip_prefix("file://").unwrap_or("");
        // the book names it ".image-2Fjpeg": go by the content, as Qt does
        let size = image::ImageReader::open(shown)
            .and_then(|r| r.with_guessed_format())
            .map_err(|e| e.to_string())
            .and_then(|r| r.into_dimensions().map_err(|e| e.to_string()))
            .map_err(|e| format!("foto guardada ilegible ({}): {e}", m.photo))?;
        if size != (200, 200) {
            return Err(format!("foto de {size:?}, se esperaba 200x200"));
        }
        println!("selftest: foto en {}", m.photo);
        Ok(())
    })();
    cleanup(&b);
    b.load().map_err(|e| e.to_string())?;
    if b.cards.contains_key(&uid) || b.cards.len() != before {
        return Err(format!("no se borró bien: {} antes, {} ahora", before, b.cards.len()));
    }
    check
}
