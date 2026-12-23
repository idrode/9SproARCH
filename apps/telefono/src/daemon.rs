//! The background service (user unit nx769j-telefono.service). It owns the
//! modem's calls and SMS: the call audio (callaudiod), the history, the
//! notifications, no sleep during a call. The windows, the shell and the lock
//! screen ask it over D-Bus: Get(what, arg) -> JSON, Do(what, a, b), and the
//! signals Changed(what) and Failed(text). Numbers and texts are never logged.

use serde_json::{json, Value};
use std::collections::HashMap;
use std::process::{Child, Command, Stdio};
use std::sync::mpsc::{channel, RecvTimeoutError, Sender};
use std::sync::{Arc, Mutex, MutexGuard};
use std::thread;
use std::time::Duration;
use zbus::blocking::{connection::Builder, Connection, MessageIterator};
use zbus::zvariant::Value as V;

use crate::book::Book;
use crate::db::{self, Db, Res};
use crate::modem::{self, state, Radio};
use crate::num;
use crate::{BUS, IFACE, PATH};

const NOTIFY: &str = "org.freedesktop.Notifications";
const NOTIFY_PATH: &str = "/org/freedesktop/Notifications";
const AUDIO: &str = "org.mobian_project.CallAudio";
const AUDIO_PATH: &str = "/org/mobian_project/CallAudio";

enum Ev {
    Modem,
    Do(String, String, String),
    Action(u32, String),
    Closed(u32),
    Sent(i64, bool),
    Dialed(Result<(), String>),
}

struct Shared {
    db: Db,
    book: Book,
    state: Value,
}
type Share = Arc<Mutex<Shared>>;

fn lock(s: &Share) -> MutexGuard<'_, Shared> {
    s.lock().unwrap_or_else(|e| e.into_inner())
}
fn log(m: impl std::fmt::Display) {
    eprintln!("telefono: {m}");
}

// ── what the windows see ──
struct Face {
    share: Share,
    tx: Mutex<Sender<Ev>>,
    out: Connection,
}

#[zbus::interface(name = "org.nx769j.Telefono1")]
impl Face {
    fn get(&self, what: &str, arg: &str) -> String {
        let mut s = lock(&self.share);
        let rows = match what {
            "state" => return s.state.to_string(),
            "calls" => s.db.calls(),
            "threads" => s.db.threads(),
            "messages" => return json!(s.db.messages(arg).unwrap_or_default()).to_string(),
            "contacts" => {
                s.book.refresh(&self.out);
                return json!(s.book.people).to_string();
            }
            _ => return "null".into(),
        };
        let mut rows = rows.unwrap_or_else(|e| {
            log(format!("historial: {e}"));
            Vec::new()
        });
        s.book.label(&mut rows);
        json!(rows).to_string()
    }
    #[zbus(name = "Do")]
    fn order(&self, what: String, a: String, b: String) {
        let tx = self.tx.lock().unwrap_or_else(|e| e.into_inner());
        let _ = tx.send(Ev::Do(what, a, b));
    }
}

struct Live {
    call: modem::Call,
    row: i64,
    start: i64,
    answered: Option<i64>,
    /// ended from here: not a missed call
    rejected: bool,
    notice: Option<u32>,
}

struct Daemon {
    sys: Connection,
    /// where we are served; its thread may be waiting for `share`, so what we
    /// ask others goes through `out` (it would wait for itself)
    ses: Connection,
    out: Connection,
    share: Share,
    tx: Sender<Ev>,
    live: Vec<Live>,
    /// dialled, not yet in the modem's list
    dialing: Option<String>,
    radio: Radio,
    audio: bool,
    speaker: bool,
    muted: bool,
    mic: Option<String>, // the codec's level before muting
    awake: Option<Child>,
    /// message notices: id -> conversation; 0 calls missed
    notices: HashMap<u32, String>,
    errors: u32,
}

/// `amixer` on the codec's microphone level: the speech does not go through
/// PipeWire, so muting its source would mute nothing.
fn mic_level(set: Option<&str>) -> Option<String> {
    let name = "name=TX_DEC0 Volume";
    let mut c = Command::new("amixer");
    match set {
        Some(v) => c.args(["-c0", "cset", name, v]),
        None => c.args(["-c0", "cget", name]),
    };
    let out = c.stderr(Stdio::null()).output().ok().filter(|o| o.status.success())?;
    let t = String::from_utf8_lossy(&out.stdout).into_owned();
    t.lines().find_map(|l| l.trim().strip_prefix(": values=")).map(str::to_string)
}

/// A window, outside this service's cgroup.
fn window(args: &[&str]) {
    let Ok(exe) = std::env::current_exe() else { return };
    let r = Command::new("systemd-run")
        .args(["--user", "--collect", "--quiet", "--setenv=QT_QPA_PLATFORM=wayland"])
        .arg(exe).args(args)
        .stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null())
        .spawn();
    match r {
        Ok(mut c) => { thread::spawn(move || c.wait()); }
        Err(e) => log(format!("ventana: {e}")),
    }
}

fn run_file(name: &str, text: &str) {
    if let Ok(d) = std::env::var("XDG_RUNTIME_DIR") {
        let _ = std::fs::write(format!("{d}/{name}"), text);
    }
}

fn chime(silent_ok: bool) {
    thread::spawn(move || {
        let silent = Command::new("qs").args(["ipc", "call", "silence", "get"]).stderr(Stdio::null()).output()
            .map(|o| String::from_utf8_lossy(&o.stdout).trim() == "true").unwrap_or(false);
        if !(silent && silent_ok) {
            let _ = Command::new("pw-play").arg("/usr/share/sounds/freedesktop/stereo/message-new-instant.oga")
                .stderr(Stdio::null()).status();
        }
    });
}

impl Daemon {
    fn emit(&self, signal: &str, what: &str) {
        let _ = self.ses.emit_signal(None::<&str>, PATH, IFACE, signal, &(what,));
    }
    fn fail(&self, what: &str, e: impl std::fmt::Display) {
        log(format!("{what}: {e}"));
        self.emit("Failed", what);
    }
    fn keep<T>(&self, r: Res<T>) -> Option<T> {
        r.map_err(|e| self.fail("No se pudo guardar el historial", e)).ok()
    }

    fn notify(&self, app: &str, icon: &str, title: &str, body: &str, actions: &[&str], hints: HashMap<&str, V>) -> Option<u32> {
        let r = self.out.call_method(Some(NOTIFY), NOTIFY_PATH, Some(NOTIFY), "Notify",
            &(app, 0u32, icon, title, body, actions, hints, if actions.contains(&"answer") { 0i32 } else { -1 }));
        r.and_then(|m| m.body().deserialize()).map_err(|e| log(format!("aviso: {e}"))).ok()
    }
    fn close(&self, id: u32) {
        let _ = self.out.call_method(Some(NOTIFY), NOTIFY_PATH, Some(NOTIFY), "CloseNotification", &(id,));
    }

    // ── audio ──
    fn audio_call<B: serde::Serialize + zbus::zvariant::DynamicType>(&self, method: &str, arg: &B) -> bool {
        match self.out.call_method(Some(AUDIO), AUDIO_PATH, Some(AUDIO), method, arg).and_then(|m| m.body().deserialize::<bool>()) {
            Ok(ok) => ok,
            Err(e) => { log(format!("audio {method}: {e}")); false }
        }
    }
    fn set_audio(&mut self, on: bool) {
        if self.audio == on {
            return;
        }
        if !on {
            if self.muted { self.set_mute(false); }
            if self.speaker { self.audio_call("EnableSpeaker", &(false,)); self.speaker = false; }
        }
        let ok = self.audio_call("SelectMode", &(on as u32,));
        log(format!("audio de llamada {}: {}", if on { "sí" } else { "no" }, if ok { "bien" } else { "FALLO" }));
        // a failure to start is tried again at the next look
        self.audio = on && ok;
    }
    fn set_speaker(&mut self, on: bool) {
        if self.audio && self.audio_call("EnableSpeaker", &(on,)) {
            self.speaker = on;
            // the change of device writes the microphone's level again
            if self.muted { mic_level(Some("0")); }
        } else {
            self.fail("No se pudo cambiar el altavoz", "callaudiod");
        }
    }
    fn set_mute(&mut self, on: bool) {
        if on && self.mic.is_none() {
            self.mic = mic_level(None);
        }
        let level = if on { "0".to_string() } else { self.mic.take().unwrap_or("84".into()) };
        let codec = mic_level(Some(&level)).is_some_and(|v| v == level);
        self.audio_call("MuteMic", &(on,));
        self.muted = on && codec;
        if !codec {
            self.fail("No se pudo silenciar el micrófono", "amixer");
        }
    }

    fn set_awake(&mut self, on: bool) {
        if on && self.awake.is_none() {
            self.awake = Command::new("systemd-inhibit")
                .args(["--what=sleep:idle", "--who=Teléfono", "--why=Llamada en curso", "--mode=block", "sleep", "infinity"])
                .spawn().ok();
        } else if !on {
            if let Some(mut c) = self.awake.take() {
                // systemd-inhibit passes SIGTERM on to its command
                let _ = Command::new("kill").arg(c.id().to_string()).status();
                let _ = c.wait();
            }
        }
    }

    // ── calls ──
    fn look(&mut self) {
        let list = match modem::calls(&self.sys) {
            Ok(l) => { self.errors = 0; l }
            Err(e) => {
                self.errors += 1;
                if self.live.is_empty() || self.errors < 4 {
                    if !self.live.is_empty() { log(format!("llamadas: {e}")); }
                    return;
                }
                Vec::new() // ModemManager is gone, and the call with it
            }
        };
        let now = num::now();
        for c in list.iter().filter(|c| c.state != state::TERMINATED) {
            if let Some(l) = self.live.iter_mut().find(|l| l.call.path == c.path) {
                l.call.state = c.state;
                if !c.number.is_empty() { l.call.number = c.number.clone(); }
                continue;
            }
            if !c.incoming && c.state == 0 {
                continue; // created, not started
            }
            log(if c.incoming { "llamada entrante" } else { "llamada saliente" });
            if self.live.is_empty() { lock(&self.share).book.refresh(&self.out); }
            let r = lock(&self.share).db.call_new(&c.number, c.incoming, now);
            let row = self.keep(r).unwrap_or(0);
            self.live.push(Live { call: c.clone(), row, start: now, answered: None, rejected: false, notice: None });
            self.dialing = None;
        }
        for i in 0..self.live.len() {
            if self.live[i].call.state == state::ACTIVE && self.live[i].answered.is_none() {
                self.live[i].answered = Some(now);
                let r = lock(&self.share).db.call_answered(self.live[i].row, now);
                self.keep(r);
            }
            let rings = matches!(self.live[i].call.state, state::RINGING_IN | state::WAITING);
            match self.live[i].notice {
                None if rings && !self.live[i].rejected => {
                    let who = lock(&self.share).book.name(&self.live[i].call.number);
                    let hints = HashMap::from([
                        ("category", V::from("call.incoming")), ("urgency", V::from(2u8)),
                        ("desktop-entry", V::from("nx769j-telefono")),
                    ]);
                    self.live[i].notice = self.notify("Teléfono", "nx769j-telefono", &who, "Llamada entrante",
                        &["default", "Abrir", "answer", "Contestar", "reject", "Rechazar"], hints);
                }
                Some(n) if !rings => { self.close(n); self.live[i].notice = None; }
                _ => {}
            }
        }
        // over: gone from the list, or terminated
        let over = |l: &Live| !list.iter().any(|c| c.path == l.call.path && c.state != state::TERMINATED);
        let (ended, going): (Vec<Live>, Vec<Live>) = std::mem::take(&mut self.live).into_iter().partition(over);
        self.live = going;
        for l in &ended {
            log("llamada terminada");
            if let Some(n) = l.notice { self.close(n); }
            let missed = l.call.incoming && l.answered.is_none() && !l.rejected;
            let r = lock(&self.share).db.call_end(l.row, now, l.rejected, !missed);
            self.keep(r);
            modem::forget_call(&self.sys, &l.call.path);
            if missed {
                let who = lock(&self.share).book.name(&l.call.number);
                let hints = HashMap::from([("desktop-entry", V::from("nx769j-telefono")), ("category", V::from("call.unanswered"))]);
                if let Some(n) = self.notify("Teléfono", "nx769j-telefono", &who, "Llamada perdida", &["default", "Abrir"], hints) {
                    self.notices.insert(n, String::new());
                }
            }
        }
        let talking = self.live.iter().any(|l| matches!(l.call.state,
            state::DIALING | state::RINGING_OUT | state::ACTIVE | state::HELD));
        self.set_audio(talking);
        self.set_awake(!self.live.is_empty() || self.dialing.is_some());
        self.publish();
        if !ended.is_empty() { self.emit("Changed", "calls"); }
    }

    fn publish(&mut self) {
        let mut s = lock(&self.share);
        let mut calls: Vec<Value> = self.live.iter().map(|l| json!({
            "id": l.call.path, "number": l.call.number, "incoming": l.call.incoming,
            "state": l.call.state, "start": l.start, "answered": l.answered, "ending": l.rejected,
        })).collect();
        if let Some(n) = &self.dialing {
            calls.push(json!({"id": "", "number": n, "incoming": false, "state": state::DIALING, "start": 0, "answered": null, "ending": false}));
        }
        s.book.label(&mut calls);
        let new = json!({
            "calls": calls, "speaker": self.speaker, "muted": self.muted, "audio": self.audio,
            "modem": self.radio.modem, "locked": self.radio.state == 2,
            "service": self.radio.state >= 8, "operator": self.radio.operator,
        });
        if new == s.state { return; }
        // for the shell (proximity) and the lock screen (hang up)
        let line = calls.iter().find(|c| !matches!(c["state"].as_i64(), Some(3 | 6))).map(|c| {
            let who = c["name"].as_str().filter(|n| !n.is_empty()).or(c["number"].as_str()).unwrap_or_default();
            format!("{}\t{}", who.replace(['\t', '\n'], " "), c["answered"].as_i64().unwrap_or(0))
        }).unwrap_or_default();
        s.state = new;
        drop(s);
        run_file("nx769j-call-active", &format!("{line}\n"));
        self.emit("Changed", "state");
    }

    fn dial(&mut self, number: &str) {
        let n = num::dialable(number);
        if n.is_empty() || !self.live.is_empty() || self.dialing.is_some() {
            return;
        }
        self.dialing = Some(n.clone());
        self.set_awake(true);
        self.publish();
        let tx = self.tx.clone();
        thread::spawn(move || {
            let r = modem::connect(true).and_then(|c| modem::dial(&c, &n)).map_err(|e| e.to_string());
            let _ = tx.send(Ev::Dialed(r));
        });
    }

    fn answer(&mut self) {
        let Some(l) = self.live.iter().find(|l| matches!(l.call.state, state::RINGING_IN | state::WAITING)) else { return };
        let r = if l.call.state == state::WAITING || self.live.len() > 1 {
            modem::voice(&self.sys, "HangupAndAccept")
        } else {
            modem::call(&self.sys, &l.call.path, "Accept")
        };
        match r {
            Ok(()) => window(&["--llamada"]),
            Err(e) => self.fail("No se pudo contestar", e),
        }
    }

    /// One call, or ("") the one ringing, or else the one in progress.
    fn hangup(&mut self, id: &str) {
        let i = match id {
            "" => self.live.iter().position(|l| l.call.state == state::RINGING_IN || l.call.state == state::WAITING)
                .or((!self.live.is_empty()).then_some(0)),
            _ => self.live.iter().position(|l| l.call.path == id),
        };
        let Some(i) = i else { return };
        self.live[i].rejected = true;
        let r = modem::call(&self.sys, &self.live[i].call.path, "Hangup").or_else(|e| {
            log(format!("colgar: {e}; colgando todo"));
            modem::voice(&self.sys, "HangupAll")
        });
        if let Err(e) = r {
            self.live[i].rejected = false;
            self.fail("No se pudo colgar", e);
        }
    }

    // ── messages ──
    fn inbox(&mut self) {
        let list = match modem::inbox(&self.sys) {
            Ok(l) => l,
            Err(_) => return, // not ready yet: its change of state brings us back
        };
        let mut any = false;
        for m in list {
            let now = num::now();
            // the network's time, unless it is nonsense or in the future
            let t = num::time(&m.time).filter(|t| *t <= now && *t > 1_500_000_000).unwrap_or(now);
            let from = if m.number.is_empty() { "Desconocido" } else { &m.number };
            let body = if m.text.is_empty() { "[Mensaje multimedia o sin texto]" } else { &m.text };
            let r = lock(&self.share).db.received(from, body, t);
            let Some(new) = self.keep(r) else { continue }; // not stored: it stays in the modem
            if let Err(e) = modem::forget_sms(&self.sys, &m.path) { log(format!("borrar SMS del módem: {e}")); }
            if new.is_none() { continue }
            any = true;
            let who = { let mut s = lock(&self.share); s.book.refresh(&self.out); s.book.name(from) };
            let hints = HashMap::from([("desktop-entry", V::from("nx769j-mensajes")), ("category", V::from("im.received"))]);
            if let Some(n) = self.notify("Mensajes", "nx769j-mensajes", &who, body, &["default", "Abrir"], hints) {
                self.notices.insert(n, from.to_string());
            }
        }
        if any {
            log("SMS recibido");
            chime(true);
            self.emit("Changed", "messages");
        }
    }

    fn send(&mut self, number: &str, text: &str) {
        let n = num::dialable(number);
        if n.is_empty() || text.trim().is_empty() {
            return self.fail("Ese número no admite mensajes", "número o texto vacío");
        }
        let r = lock(&self.share).db.outgoing(&n, text, num::now());
        let Some(id) = self.keep(r) else { return };
        self.emit("Changed", "messages");
        let (tx, text) = (self.tx.clone(), text.to_string());
        thread::spawn(move || {
            let r = modem::connect(true).and_then(|c| modem::send(&c, &n, &text));
            if let Err(e) = &r { log(format!("enviar SMS: {e}")); }
            let _ = tx.send(Ev::Sent(id, r.is_ok()));
        });
    }

    fn order(&mut self, what: &str, a: &str, b: &str) {
        let id = || a.parse::<i64>().unwrap_or(-1);
        let toggle = |now: bool| match a { "true" => true, "false" => false, _ => !now };
        match what {
            "dial" => self.dial(a),
            "answer" => self.answer(),
            "hangup" => self.hangup(a),
            "speaker" => { let v = toggle(self.speaker); self.set_speaker(v); self.publish(); }
            "mute" if self.audio => { let v = toggle(self.muted); self.set_mute(v); self.publish(); }
            "dtmf" => if let Some(l) = self.live.iter().find(|l| l.call.state == state::ACTIVE) {
                if let Err(e) = modem::dtmf(&self.sys, &l.call.path, a) { log(format!("tono: {e}")); }
            },
            "send" => self.send(a, b),
            "retry" => {
                let r = lock(&self.share).db.failed(id());
                if let Some(Some((n, t))) = self.keep(r) {
                    let r = lock(&self.share).db.message_delete(id());
                    self.keep(r);
                    self.send(&n, &t);
                }
            }
            "read" => {
                let r = lock(&self.share).db.read(a);
                let mine: Vec<u32> = self.notices.iter().filter(|(_, t)| !t.is_empty() && num::key(t) == a).map(|(n, _)| *n).collect();
                for n in mine { self.close(n); self.notices.remove(&n); }
                if self.keep(r) == Some(true) { self.emit("Changed", "messages"); }
            }
            "seen" => {
                let r = lock(&self.share).db.calls_seen();
                let mine: Vec<u32> = self.notices.iter().filter(|(_, t)| t.is_empty()).map(|(n, _)| *n).collect();
                for n in mine { self.close(n); self.notices.remove(&n); }
                if self.keep(r) == Some(true) { self.emit("Changed", "calls"); }
            }
            "delete-message" => { let r = lock(&self.share).db.message_delete(id()); self.keep(r); self.emit("Changed", "messages"); }
            "delete-thread" => { let r = lock(&self.share).db.thread_delete(a); self.keep(r); self.emit("Changed", "messages"); }
            "delete-call" if id() > 0 => { let r = lock(&self.share).db.call_delete(id()); self.keep(r); self.emit("Changed", "calls"); }
            "clear-calls" => { let r = lock(&self.share).db.call_delete(0); self.keep(r); self.emit("Changed", "calls"); }
            _ => {}
        }
    }

    fn handle(&mut self, e: Ev) {
        match e {
            Ev::Modem => {
                self.radio = modem::radio(&self.sys);
                self.look();
                self.publish();
                self.inbox();
            }
            Ev::Do(w, a, b) => {
                self.order(&w, &a, &b);
                if matches!(w.as_str(), "answer" | "hangup") { self.look(); }
            }
            Ev::Dialed(r) => {
                self.look();
                self.dialing = None;
                if let Err(e) = r { self.fail("No se pudo llamar", e); }
                self.set_awake(!self.live.is_empty());
                self.publish();
            }
            Ev::Sent(id, ok) => {
                let r = lock(&self.share).db.status(id, if ok { db::SENT } else { db::FAILED });
                self.keep(r);
                self.emit("Changed", "messages");
                if !ok { self.fail("No se pudo enviar el mensaje", "ver arriba"); }
            }
            Ev::Closed(n) => { self.notices.remove(&n); }
            Ev::Action(n, a) => {
                if let Some(l) = self.live.iter().find(|l| l.notice == Some(n)) {
                    let path = l.call.path.clone();
                    match a.as_str() {
                        "answer" => self.answer(),
                        "reject" => self.hangup(&path),
                        _ => window(&["--llamada"]),
                    }
                    self.look();
                } else if let Some(t) = self.notices.remove(&n) {
                    if t.is_empty() { window(&["--recientes"]) } else { window(&["--mensajes", &format!("sms:{t}")]) }
                }
            }
        }
    }
}

/// Listens on a bus; if it goes away the service ends (and systemd starts it again).
fn listen(conn: Connection, rules: Vec<String>, tx: Sender<Ev>, read: fn(&zbus::Message) -> Option<Ev>) -> zbus::Result<()> {
    let it = MessageIterator::from(&conn);
    for r in &rules {
        conn.call_method(Some("org.freedesktop.DBus"), "/org/freedesktop/DBus", Some("org.freedesktop.DBus"), "AddMatch", &(r,))?;
    }
    thread::spawn(move || {
        for m in it {
            let Ok(m) = m else { break };
            if m.message_type() != zbus::message::Type::Signal { continue }
            if let Some(e) = read(&m) {
                if tx.send(e).is_err() { break }
            }
        }
        log("el bus se ha cerrado");
        std::process::exit(1);
    });
    Ok(())
}

pub fn run() -> Res<()> {
    let (tx, rx) = channel();
    let share: Share = Arc::new(Mutex::new(Shared { db: Db::open()?, book: Book::default(), state: json!({"calls": []}) }));
    lock(&share).db.tidy()?;

    let ses = Builder::session()?.method_timeout(Duration::from_secs(15)).build()?;
    let out = Builder::session()?.method_timeout(Duration::from_secs(15)).build()?;
    lock(&share).book.refresh(&out);
    let face = Face { share: share.clone(), tx: Mutex::new(tx.clone()), out: out.clone() };
    ses.object_server().at(PATH, face)?;
    ses.request_name(BUS)?;

    listen(modem::connect(false)?, modem::rules(), tx.clone(), |_| Some(Ev::Modem))?;
    listen(Connection::session()?, vec![format!("type='signal',interface='{NOTIFY}'")], tx.clone(), |m| {
        let h = m.header();
        match h.member()?.as_str() {
            "ActionInvoked" => m.body().deserialize::<(u32, String)>().ok().map(|(n, a)| Ev::Action(n, a)),
            "NotificationClosed" => m.body().deserialize::<(u32, u32)>().ok().map(|(n, _)| Ev::Closed(n)),
            _ => None,
        }
    })?;

    let mut d = Daemon {
        sys: modem::connect(false)?, ses, out, share, tx: tx.clone(), live: Vec::new(), dialing: None,
        radio: Radio::default(), audio: false, speaker: false, muted: false, mic: None, awake: None,
        notices: HashMap::new(), errors: 0,
    };
    let _ = tx.send(Ev::Modem); // what is already there
    log("en marcha");
    loop {
        // During a call also look every 3 s: a lost signal must not leave the
        // phone ringing or awake for ever. Without one only events wake this.
        let e = if d.live.is_empty() {
            rx.recv().map_err(|_| RecvTimeoutError::Disconnected)
        } else {
            rx.recv_timeout(Duration::from_secs(3))
        };
        match e {
            Ok(Ev::Modem) => {
                // signals come in bursts: one look for all of them
                let mut later = Vec::new();
                thread::sleep(Duration::from_millis(40));
                while let Ok(x) = rx.try_recv() {
                    if !matches!(x, Ev::Modem) { later.push(x); }
                }
                d.handle(Ev::Modem);
                for x in later { d.handle(x); }
            }
            Ok(e) => d.handle(e),
            Err(RecvTimeoutError::Timeout) => d.look(),
            Err(RecvTimeoutError::Disconnected) => return Ok(()),
        }
    }
}
