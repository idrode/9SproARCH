//! nx769j-push: one push connection for all the phone's Linux apps, what Play
//! services (or microG) do on Android. An app gives the public key of its
//! server, gets an address, hands it to that server and may then close its own
//! connection: when there is something for it, it hears the signal Push and
//! connects to fetch it. What a push says is not read nor kept: it only wakes.
//!
//! Session bus, org.nx769j.Push, /org/nx769j/Push, interface org.nx769j.Push1:
//!   Register(app, key) -> (endpoint, p256dh, auth)   the same while the key is
//!   Unregister(app)
//!   Ready() -> bool                                  connected now
//!   signals Push(app), Changed(app) (register again), Ready(bool)
//! Nobody registered: no connection.
//!
//! Usage: nx769j-push          (the service)
//!        nx769j-push --test   (a push to itself; does not touch the service)
//!        nx769j-push --test-live   (the same through the running service)

mod gcm;
mod net;
mod state;
mod wire;

use gcm::{Got, Line};
use state::{App, Res, State};
use std::io::{Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::net::UnixStream;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard};
use zbus::blocking::{Connection, MessageIterator, connection::Builder};

const BUS: &str = "org.nx769j.Push";
const PATH: &str = "/org/nx769j/Push";
const IFACE: &str = "org.nx769j.Push1";
/// Between pings while awake, and how long their answer may take (seconds).
const PING: i64 = 9 * 60;
const ANSWER: i64 = 15;

fn log(m: impl std::fmt::Display) {
    eprintln!("push: {m}");
}
fn lock(s: &Mutex<State>) -> MutexGuard<'_, State> {
    s.lock().unwrap_or_else(|e| e.into_inner())
}
/// Seconds since the start, sleep included.
fn now() -> i64 {
    let mut t: libc::timespec = unsafe { std::mem::zeroed() };
    unsafe { libc::clock_gettime(libc::CLOCK_BOOTTIME, &mut t) };
    t.tv_sec as i64
}

/// Wakes the main loop: 'n' another network, 'w' out of sleep, 'a' the apps changed.
#[derive(Clone)]
struct Bell(Arc<UnixStream>);
impl Bell {
    fn ring(&self, why: u8) -> bool {
        (&*self.0).write_all(&[why]).is_ok()
    }
}

struct Face {
    state: Arc<Mutex<State>>,
    ready: Arc<AtomicBool>,
    bell: Bell,
}

fn name_ok(app: &str) -> bool {
    !app.is_empty() && app.len() <= 40 && app.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-')
}

/// This phone's number, asked for the first time it is needed.
fn number(state: &Mutex<State>) -> Res<(u64, u64)> {
    let s = lock(state);
    if s.id != 0 { return Ok((s.id, s.secret)) }
    drop(s);
    let (id, secret) = gcm::checkin(0, 0)?;
    let mut s = lock(state);
    if s.id == 0 {
        (s.id, s.secret) = (id, secret);
        s.save()?;
    }
    Ok((s.id, s.secret))
}

impl Face {
    fn add(&self, app: &str, key: &str) -> Res<App> {
        if !name_ok(app) { return Err("nombre no válido".into()) }
        if key.len() > 200 || !key.bytes().all(|b| b.is_ascii_alphanumeric() || b"-_".contains(&b)) { return Err("clave no válida".into()) }
        if let Some(a) = lock(&self.state).apps.get(app).filter(|a| a.key == key) { return Ok(a.clone()) }
        let (id, secret) = number(&self.state)?;
        let a = gcm::subscribe(id, secret, app, key)?;
        let mut s = lock(&self.state);
        s.apps.insert(app.into(), a.clone());
        s.save()?;
        drop(s);
        log(format!("{app}: registrada"));
        self.bell.ring(b'a');
        Ok(a)
    }
}

#[zbus::interface(name = "org.nx769j.Push1")]
impl Face {
    fn register(&self, app: &str, key: &str) -> zbus::fdo::Result<(String, String, String)> {
        match self.add(app, key) {
            Ok(a) => Ok((a.endpoint, a.public, a.auth)),
            Err(e) => {
                log(format!("registro: {e}"));
                Err(zbus::fdo::Error::Failed(e.to_string()))
            }
        }
    }
    fn unregister(&self, app: &str) -> zbus::fdo::Result<()> {
        let mut s = lock(&self.state);
        if s.apps.remove(app).is_some() {
            s.save().map_err(|e| zbus::fdo::Error::Failed(e.to_string()))?;
            drop(s);
            self.bell.ring(b'a');
        }
        Ok(())
    }
    fn ready(&self) -> bool {
        self.ready.load(Ordering::Relaxed)
    }
}

/// Until something arrives at either or the time (seconds) is over.
fn wait(bell: &UnixStream, line: Option<&Line>, secs: i64) -> (bool, bool) {
    let p = |fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 };
    let mut f = [p(bell.as_raw_fd()), p(line.map_or(-1, Line::fd))];
    let ms = secs.clamp(0, 3600) as i32 * 1000;
    if unsafe { libc::poll(f.as_mut_ptr(), 2, ms) } < 0 { return (false, false) }
    (f[0].revents != 0, f[1].revents != 0)
}

fn service() -> Res<()> {
    let state = Arc::new(Mutex::new(State::load()?));
    let ready = Arc::new(AtomicBool::new(false));
    let (ring, mut heard) = UnixStream::pair()?;
    heard.set_nonblocking(true)?;
    let bell = Bell(Arc::new(ring));
    let bus = Builder::session()?
        .serve_at(PATH, Face { state: state.clone(), ready: ready.clone(), bell: bell.clone() })?
        .name(BUS)?.build()?;
    let b = bell.clone();
    if let Err(e) = net::watch(move || b.ring(b'n')) { log(format!("red: {e}")); }
    let b = bell.clone();
    if let Err(e) = Connection::system().and_then(|c| {
        let it = MessageIterator::from(&c);
        c.call_method(Some("org.freedesktop.DBus"), "/org/freedesktop/DBus", Some("org.freedesktop.DBus"), "AddMatch",
            &("type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'",))?;
        std::thread::spawn(move || {
            for m in it.flatten() {
                if m.header().member().is_some_and(|x| x.as_str() == "PrepareForSleep") && m.body().deserialize::<bool>().is_ok_and(|x| !x) {
                    b.ring(b'w');
                }
            }
        });
        Ok(())
    }) { log(format!("logind: {e}")); }

    let tell = |what: &str, app: &str| {
        if let Err(e) = bus.emit_signal(None::<&str>, PATH, IFACE, what, &(app,)) { log(format!("aviso: {e}")); }
    };
    let say = |on: bool| {
        if ready.swap(on, Ordering::Relaxed) != on {
            log(if on { "conectado" } else { "sin conexión" });
            let _ = bus.emit_signal(None::<&str>, PATH, IFACE, "Ready", &(on,));
        }
    };
    log("en marcha");
    let mut line: Option<Line> = None;
    let (mut since, mut asked): (i64, Option<i64>) = (now(), None);
    let (mut fails, mut next) = (0u32, 0i64);
    let mut checked = false;
    loop {
        let wanted = !lock(&state).apps.is_empty();
        if !wanted { line = None; say(false); }
        if wanted && line.is_none() && now() >= next {
            let made = number(&state).and_then(|(id, secret)| {
                // the number dies if it is not shown now and then
                if !checked {
                    let (i, s) = gcm::checkin(id, secret)?;
                    checked = true;
                    if i != id {
                        // another number: the addresses are gone
                        let mut st = lock(&state);
                        (st.id, st.secret) = (i, s);
                        let apps = std::mem::take(&mut st.apps);
                        st.got.clear();
                        st.save()?;
                        drop(st);
                        for a in apps.keys() { tell("Changed", a); }
                        return Err("número nuevo: las apps se registran otra vez".into());
                    }
                }
                let got = lock(&state).got.clone();
                Line::open(id, secret, &got)
            });
            match made {
                Ok(l) => { line = Some(l); since = now(); asked = Some(now()); }
                Err(e) => {
                    log(e);
                    fails += 1;
                    next = now() + (5i64 << fails.min(7));
                }
            }
        }
        let until = match (&line, asked) {
            (Some(_), Some(t)) => t + ANSWER - now(),
            (Some(_), None) => since + PING - now(),
            (None, _) if wanted => next - now(),
            _ => 3600,
        };
        let (rang, data) = wait(&heard, line.as_ref(), until);
        let mut lost: Option<String> = None;
        if rang {
            let mut b = [0u8; 64];
            let n = heard.read(&mut b).unwrap_or(0);
            if b[..n].contains(&b'n') {
                if line.is_some() { lost = Some("otra red".into()); }
                (fails, next) = (0, 0);
            } else if b[..n].contains(&b'w') {
                // is it still alive? nothing else says so
                (fails, next) = (0, 0);
                if asked.is_none() && let Some(l) = &mut line {
                    match l.ping() { Ok(()) => asked = Some(now()), Err(e) => lost = Some(e.to_string()) }
                }
            }
        }
        if data && lost.is_none() && let Some(l) = &mut line {
            match l.take() {
                Ok(all) => {
                    since = now();
                    for g in all {
                        match g {
                            Got::Open => {
                                asked = None;
                                fails = 0;
                                let mut s = lock(&state);
                                if !s.got.is_empty() { s.got.clear(); let _ = s.save(); }
                                drop(s);
                                say(true);
                            }
                            Got::Alive => asked = None,
                            Got::Push { subtype, id, bytes } => {
                                let mut s = lock(&state);
                                if !id.is_empty() {
                                    if s.got.contains(&id) { continue }
                                    s.got.push(id);
                                    if s.got.len() > 100 { s.got.remove(0); }
                                    if let Err(e) = s.save() { log(e); }
                                }
                                let app = s.apps.iter().find(|(_, a)| a.subtype == subtype).map(|(n, _)| n.clone());
                                drop(s);
                                match app {
                                    Some(a) => { log(format!("{a}: push ({bytes} bytes)")); tell("Push", &a); }
                                    None => log("push de nadie"),
                                }
                            }
                            Got::Other => {}
                        }
                    }
                }
                Err(e) => lost = Some(e.to_string()),
            }
        }
        if lost.is_none() && let Some(l) = &mut line {
            match asked {
                Some(t) if now() - t >= ANSWER && !data => lost = Some("no responde".into()),
                None if now() - since >= PING => match l.ping() {
                    Ok(()) => asked = Some(now()),
                    Err(e) => lost = Some(e.to_string()),
                },
                _ => {}
            }
        }
        if let Some(why) = lost {
            log(why);
            line = None;
            asked = None;
            say(false);
            if next != 0 || fails > 0 { fails += 1; }
            next = now() + if fails > 0 { 5i64 << fails.min(7) } else { 1 };
        }
    }
}

/// Registers a sender of our own, pushes to it and times it.
fn test() -> Res<()> {
    let (id, secret) = gcm::checkin(0, 0)?;
    println!("número: bien");
    let from = gcm::Sender::new()?;
    let app = gcm::subscribe(id, secret, "prueba", &from.key())?;
    println!("dirección: bien");
    let mut line = Line::open(id, secret, &[])?;
    let (quiet, _keep) = UnixStream::pair()?;
    let start = std::time::Instant::now();
    let mut sent = None;
    while start.elapsed().as_secs() < 40 {
        if !wait(&quiet, Some(&line), 5).1 { continue }
        for g in line.take()? {
            match g {
                Got::Open => {
                    println!("conexión: bien");
                    // a new address takes a moment to work (410 until then)
                    for i in 0.. {
                        match from.push(&app.endpoint) {
                            Ok(()) => break,
                            Err(e) if i == 4 => return Err(e),
                            Err(_) => std::thread::sleep(std::time::Duration::from_secs(2)),
                        }
                    }
                    sent = Some(std::time::Instant::now());
                    println!("enviado");
                }
                Got::Push { subtype, .. } => {
                    println!("recibido en {} ms, {}", sent.map_or(0, |t| t.elapsed().as_millis()),
                        if subtype == app.subtype { "para la app correcta" } else { "con otro nombre" });
                    return Ok(());
                }
                _ => {}
            }
        }
    }
    Err("no ha llegado nada".into())
}

/// The same through the running service: registers "prueba", pushes, takes it off.
fn test_live() -> Res<()> {
    let bus = Builder::session()?.method_timeout(std::time::Duration::from_secs(60)).build()?;
    let from = gcm::Sender::new()?;
    let (endpoint, _, _): (String, String, String) =
        bus.call_method(Some(BUS), PATH, Some(IFACE), "Register", &("prueba", from.key()))?.body().deserialize()?;
    let rule = format!("type='signal',interface='{IFACE}',member='Push',arg0='prueba'");
    let mut heard = MessageIterator::for_match_rule(rule.as_str(), &bus, None)?;
    std::thread::sleep(std::time::Duration::from_secs(3));
    let (tx, rx) = std::sync::mpsc::channel();
    std::thread::spawn(move || { let _ = tx.send(heard.next().is_some()); });
    let start = std::time::Instant::now();
    let r = from.push(&endpoint).and_then(|()| {
        rx.recv_timeout(std::time::Duration::from_secs(20)).map_err(|_| "el servicio no lo ha recibido")?;
        println!("el servicio lo ha recibido en {} ms", start.elapsed().as_millis());
        Ok(())
    });
    bus.call_method(Some(BUS), PATH, Some(IFACE), "Unregister", &("prueba",))?;
    r
}

fn main() {
    let r = match std::env::args().nth(1).as_deref() {
        Some("--test") => test(),
        Some("--test-live") => test_live(),
        _ => service(),
    };
    if let Err(e) = r {
        log(e);
        std::process::exit(1);
    }
}
