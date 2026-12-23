//! The address book, read only (Contactos writes it): evolution-data-server.

use serde_json::{json, Value};
use zbus::blocking::Connection;

use crate::num;
use crate::vcard;

const BUS: &str = "org.gnome.evolution.dataserver.AddressBook10";
const FACTORY_PATH: &str = "/org/gnome/evolution/dataserver/AddressBookFactory";
const FACTORY: &str = "org.gnome.evolution.dataserver.AddressBookFactory";
const BOOK: &str = "org.gnome.evolution.dataserver.AddressBook";

#[derive(Default)]
pub struct Book {
    place: Option<(String, String)>, // bus name, path
    revision: String,
    pub people: Vec<Value>,
    keys: Vec<(String, usize)>,
}

impl Book {
    /// Reads the book if it changed. True if so.
    pub fn refresh(&mut self, conn: &Connection) -> bool {
        let r = self.load(conn);
        if let Err(e) = &r {
            eprintln!("telefono: agenda: {e}");
            self.place = None; // open it again next time
        }
        r.unwrap_or(false)
    }

    fn load(&mut self, conn: &Connection) -> zbus::Result<bool> {
        if self.place.is_none() {
            let r = conn.call_method(Some(BUS), FACTORY_PATH, Some(FACTORY), "OpenAddressBook", &("system-address-book",))?;
            let (path, bus): (String, String) = r.body().deserialize()?;
            conn.call_method(Some(bus.as_str()), path.as_str(), Some(BOOK), "Open", &())?;
            self.place = Some((bus, path));
            self.revision.clear();
        }
        let (bus, path) = self.place.clone().unwrap_or_default();
        let r = conn.call_method(Some(bus.as_str()), path.as_str(), Some("org.freedesktop.DBus.Properties"), "Get", &(BOOK, "Revision"))?;
        let v: zbus::zvariant::OwnedValue = r.body().deserialize()?;
        let rev = String::try_from(v).unwrap_or_default();
        if !rev.is_empty() && rev == self.revision {
            return Ok(false);
        }
        let r = conn.call_method(Some(bus.as_str()), path.as_str(), Some(BOOK), "GetContactList", &("",))?;
        let cards: Vec<String> = r.body().deserialize()?;
        self.set(&cards);
        self.revision = rev;
        Ok(true)
    }

    fn set(&mut self, cards: &[String]) {
        self.people.clear();
        self.keys.clear();
        for card in cards {
            let c = vcard::parse(card);
            if c.phones.is_empty() {
                continue;
            }
            let name = [c.first.trim(), c.last.trim()].join(" ").trim().to_string();
            let name = if name.is_empty() { c.full.clone() } else { name };
            for p in &c.phones {
                self.keys.push((num::key(&p.number), self.people.len()));
            }
            self.people.push(json!({
                "name": name, "photo": c.photo, "favorite": c.favorite,
                "phones": c.phones.iter().map(|p| json!({"label": p.label, "number": p.number})).collect::<Vec<_>>(),
            }));
        }
    }

    pub fn find(&self, number: &str) -> Option<&Value> {
        let k = num::key(number);
        self.keys.iter().find(|(x, _)| *x == k).map(|(_, i)| &self.people[*i])
    }
    /// The name, or the number itself.
    pub fn name(&self, number: &str) -> String {
        match self.find(number).and_then(|p| p["name"].as_str()) {
            Some(n) if !n.is_empty() => n.to_string(),
            _ if number.is_empty() => "Número oculto".into(),
            _ => number.to_string(),
        }
    }
    /// Adds name and photo to rows that have a "number".
    pub fn label(&self, rows: &mut [Value]) {
        for r in rows {
            let n = r["number"].as_str().unwrap_or_default().to_string();
            let p = self.find(&n);
            r["name"] = p.map(|p| p["name"].clone()).unwrap_or(json!(""));
            r["photo"] = p.map(|p| p["photo"].clone()).unwrap_or(json!(""));
        }
    }
}
