//! nx769j-fingerd: the under-display fingerprint sensor as a service.
//!
//! Loads Goodix's trusted app once, keeps it ready with the sensor asleep and serves
//! /run/nx769j-fp/sock to root and to the phone's user. One line per message.
//!
//! Requests: `status`, `list`, `delete ID`, `reset` (after a right PIN or password),
//! `verify`, `enroll [PASSWORD]`; during the last two, `lit` and `cancel`.
//!
//! The sensor has no light of its own: whoever asks draws it, a white disc over the
//! sensor (centre and radius in `ready`, panel pixels) with black around it.
//!   ready X Y R    put your finger
//!   down           there is one: draw the disc and answer `lit`
//!   dark           done with this press, the disc can go
//!   match ID | nomatch LEFT | locked | bad CODE        verify (bad: no usable image)
//!   step LEFT | bad CODE | enrolled ID                 enroll
//!   ok [...] | error TEXT                              the rest
//! After `match`, `locked`, `enrolled`, `ok` or `error` the request is over.

mod goodix;
mod tee;
mod touch;

use goodix::{Auth, Enroll, Goodix, Light};
use nx769j_auth::{PAM_SERVICE, pam};
use std::fs;
use std::io::{self, Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::{Arc, Mutex, TryLockError};
use std::time::{Duration, Instant};
use touch::{CENTRE, Touch};

const SOCKET: &str = "/run/nx769j-fp/sock";
const IMAGE: &str = "/var/lib/nx769j-fp/goodixfp.mbn";
const RADIUS: i32 = 94;
/// Wrong fingers in a row before only the PIN or the password work.
const MAX_FAILS: u32 = 5;
const MAX_FINGERS: usize = 5;
/// How long a finger stays before it counts as a press.
const HOLD: Duration = Duration::from_millis(100);
/// An enrolment nobody goes on with ends by itself.
const ENROLL_IDLE: Duration = Duration::from_secs(120);

struct Daemon {
    sensor: Mutex<Goodix>,
    fails: AtomicU32,
    user: u32,
}

/// Lines from the client, without blocking.
struct Client {
    s: UnixStream,
    buf: Vec<u8>,
}

/// The client went away or said `cancel`: nothing left to answer.
enum Stop {
    Cancelled,
    Io(io::Error),
}
impl From<io::Error> for Stop {
    fn from(e: io::Error) -> Self {
        Stop::Io(e)
    }
}

impl Client {
    fn say(&mut self, line: &str) -> io::Result<()> {
        self.s.write_all(format!("{line}\n").as_bytes())
    }

    fn line(&mut self) -> Option<String> {
        let end = self.buf.iter().position(|&b| b == b'\n')?;
        let l: Vec<u8> = self.buf.drain(..=end).collect();
        Some(String::from_utf8_lossy(&l[..end]).into_owned())
    }

    /// Reads once what there is.
    fn fill(&mut self) -> io::Result<()> {
        let mut b = [0u8; 512];
        match self.s.read(&mut b)? {
            0 => Err(io::ErrorKind::UnexpectedEof.into()),
            _ if self.buf.len() > 4096 => Err(io::ErrorKind::InvalidData.into()),
            n => {
                self.buf.extend_from_slice(&b[..n]);
                Ok(())
            }
        }
    }

    /// Waits until `done` likes the touchscreen or the client says `word`. Ok(false): time is up.
    fn wait(&mut self, t: &mut Touch, max: Option<Duration>, word: &str, done: impl Fn(&Touch) -> bool) -> Result<bool, Stop> {
        let end = max.map(|m| Instant::now() + m);
        loop {
            while let Some(l) = self.line() {
                if l == "cancel" {
                    return Err(Stop::Cancelled);
                }
                if !word.is_empty() && l == word {
                    return Ok(true);
                }
            }
            t.update()?;
            if done(t) {
                return Ok(true);
            }
            let left = match end {
                None => -1,
                Some(e) => match e.checked_duration_since(Instant::now()) {
                    None => return Ok(false),
                    Some(d) => d.as_millis() as i32 + 1,
                },
            };
            let mut p = [t.fd(), self.s.as_raw_fd()].map(|fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 });
            if unsafe { libc::poll(p.as_mut_ptr(), 2, left) } < 0 {
                let e = io::Error::last_os_error();
                if e.kind() != io::ErrorKind::Interrupted {
                    return Err(e.into());
                }
            }
            if p[1].revents != 0 {
                self.fill()?;
            }
        }
    }
}

/// Waits for a finger that stays, and for its light. None: it left too soon.
fn finger(c: &mut Client, t: &mut Touch, idle: Option<Duration>) -> Result<Option<Light>, Stop> {
    if !c.wait(t, idle, "", Touch::down)? {
        return Err(Stop::Cancelled);
    }
    // A finger passing by, or a panel that is off and cannot light it.
    if c.wait(t, Some(HOLD), "", |t| !t.down())? {
        return Ok(None);
    }
    if !panel_on() {
        c.wait(t, Some(Duration::from_secs(1)), "", |t| !t.down())?;
        return Ok(None);
    }
    c.say("down")?;
    let since = Instant::now();
    let lit = c.wait(t, Some(Duration::from_millis(500)), "lit", |_| false)?;
    // Let the contact settle: an image of a finger still landing is no good.
    c.wait(t, Some(Duration::from_millis(600).saturating_sub(since.elapsed())), "", |t| t.settled() || !t.down())?;
    if !lit || !t.down() {
        c.say("dark")?;
        return Ok(None);
    }
    Ok(Some(Light::on()))
}

fn panel_on() -> bool {
    fs::read_dir("/sys/class/drm").into_iter().flatten().flatten()
        .filter(|e| e.file_name().to_string_lossy().contains("DSI"))
        .any(|e| fs::read_to_string(e.path().join("dpms")).is_ok_and(|s| s.trim() == "On"))
}

fn sensor_lost(e: io::Error) -> ! {
    // The app keeps state we cannot trust after this: systemd starts us again.
    eprintln!("sensor: {e}");
    let _ = fs::write("/sys/class/backlight/ae94000.dsi.0/device/fp_hbm", "0\n");
    std::process::exit(1)
}

fn verify(d: &Daemon, g: &mut Goodix, c: &mut Client) -> Result<(), Stop> {
    if d.fails.load(Ordering::SeqCst) >= MAX_FAILS {
        return Ok(c.say("locked")?);
    }
    if g.list().unwrap_or_else(|e| sensor_lost(e)).is_empty() {
        return Ok(c.say("error no fingers enrolled")?);
    }
    let mut t = Touch::open()?;
    g.auth_start().unwrap_or_else(|e| sensor_lost(e));
    let r = verify_presses(d, g, c, &mut t);
    g.auth_end().unwrap_or_else(|e| sensor_lost(e));
    r
}

fn verify_presses(d: &Daemon, g: &mut Goodix, c: &mut Client, t: &mut Touch) -> Result<(), Stop> {
    c.say(&format!("ready {} {} {RADIUS}", CENTRE.0, CENTRE.1))?;
    loop {
        let Some(light) = finger(c, t, None)? else { continue };
        let start = Instant::now();
        let r = g.auth_press(|| t.update().is_ok() && t.down()).unwrap_or_else(|e| sensor_lost(e));
        drop(light);
        println!("verify: {r:?} in {} ms", start.elapsed().as_millis());
        c.say("dark")?;
        match r {
            Auth::Match(id) => {
                d.fails.store(0, Ordering::SeqCst);
                return Ok(c.say(&format!("match {id}"))?);
            }
            Auth::NoMatch => {
                let fails = d.fails.fetch_add(1, Ordering::SeqCst) + 1;
                if fails >= MAX_FAILS {
                    return Ok(c.say("locked")?);
                }
                c.say(&format!("nomatch {}", MAX_FAILS - fails))?;
            }
            Auth::Bad(code) => c.say(&format!("bad {code}"))?,
        }
        c.wait(t, Some(Duration::from_secs(5)), "", |t| !t.down())?;
    }
}

fn enroll(g: &mut Goodix, c: &mut Client) -> Result<(), Stop> {
    if g.list().unwrap_or_else(|e| sensor_lost(e)).len() >= MAX_FINGERS {
        return Ok(c.say("error too many fingers")?);
    }
    let mut t = Touch::open()?;
    let r = match g.enroll_start() {
        Ok(()) => enroll_presses(g, c, &mut t),
        Err(e) => c.say(&format!("error {e}")).map_err(Stop::from),
    };
    g.enroll_end().unwrap_or_else(|e| sensor_lost(e));
    r
}

fn enroll_presses(g: &mut Goodix, c: &mut Client, t: &mut Touch) -> Result<(), Stop> {
    c.say(&format!("ready {} {} {RADIUS}", CENTRE.0, CENTRE.1))?;
    loop {
        let Some(light) = finger(c, t, Some(ENROLL_IDLE))? else { continue };
        let r = g.enroll_press().unwrap_or_else(|e| sensor_lost(e));
        drop(light);
        println!("enroll: {r:?}");
        c.say("dark")?;
        match r {
            Enroll::Saved(id) => return Ok(c.say(&format!("enrolled {id}"))?),
            Enroll::Left(n) => c.say(&format!("step {n}"))?,
            Enroll::Bad(code) => c.say(&format!("bad {code}"))?,
        }
        c.wait(t, Some(Duration::from_secs(5)), "", |t| !t.down())?;
    }
}

fn request(d: &Daemon, uid: u32, line: &str, c: &mut Client) -> Result<(), Stop> {
    let (word, arg) = line.split_once(' ').unwrap_or((line, ""));
    if word == "reset" {
        d.fails.store(0, Ordering::SeqCst);
        return Ok(c.say("ok")?);
    }
    // Before taking the sensor: PAM takes its time with a wrong password.
    if word == "enroll" && uid != 0 && !pam::user_name(uid).is_some_and(|u| pam::authenticate(PAM_SERVICE, &u, arg)) {
        return Ok(c.say("error wrong password")?);
    }
    let mut g = match d.sensor.try_lock() {
        Ok(g) => g,
        Err(TryLockError::WouldBlock) => return Ok(c.say("error busy")?),
        Err(TryLockError::Poisoned(_)) => std::process::exit(1),
    };
    match word {
        "status" | "list" => {
            let ids = g.list().unwrap_or_else(|e| sensor_lost(e));
            if word == "list" {
                let ids: Vec<String> = ids.iter().map(u32::to_string).collect();
                c.say(format!("ok {}", ids.join(" ")).trim_end())?;
            } else {
                let locked = d.fails.load(Ordering::SeqCst) >= MAX_FAILS;
                c.say(&format!("ok fingers={} locked={}", ids.len(), u8::from(locked)))?;
            }
        }
        "delete" => {
            let ids = g.list().unwrap_or_else(|e| sensor_lost(e));
            match arg.parse() {
                Ok(id) if ids.contains(&id) => match g.remove(id) {
                    Ok(()) => c.say("ok")?,
                    Err(e) => c.say(&format!("error {e}"))?,
                },
                _ => c.say("error no such finger")?,
            }
        }
        "verify" => verify(d, &mut g, c)?,
        "enroll" => enroll(&mut g, c)?,
        _ => c.say("error unknown request")?,
    }
    Ok(())
}

fn peer(s: &UnixStream) -> Option<u32> {
    let mut u: libc::ucred = unsafe { std::mem::zeroed() };
    let mut len = size_of::<libc::ucred>() as libc::socklen_t;
    let r = unsafe {
        libc::getsockopt(s.as_raw_fd(), libc::SOL_SOCKET, libc::SO_PEERCRED, (&raw mut u).cast(), &mut len)
    };
    (r == 0).then_some(u.uid)
}

fn serve(d: &Daemon, s: UnixStream) -> io::Result<()> {
    let uid = peer(&s).ok_or(io::ErrorKind::PermissionDenied)?;
    let mut c = Client { s, buf: Vec::new() };
    if uid != 0 && uid != d.user {
        return c.say("error not allowed");
    }
    loop {
        while let Some(l) = c.line() {
            match request(d, uid, &l, &mut c) {
                Ok(()) => {}
                Err(Stop::Cancelled) => c.say("ok cancelled")?,
                Err(Stop::Io(e)) => return Err(e),
            }
        }
        c.fill()?;
    }
}

fn main() {
    let user = std::env::var("NX769J_FP_UID").ok().and_then(|u| u.parse().ok()).unwrap_or(1000);
    let start = Instant::now();
    let sensor = match Goodix::start(IMAGE) {
        Ok(g) => g,
        Err(e) => {
            eprintln!("{e}");
            std::process::exit(1);
        }
    };
    println!("sensor ready in {} ms", start.elapsed().as_millis());
    let _ = fs::remove_file(SOCKET);
    let l = UnixListener::bind(SOCKET).unwrap_or_else(|e| panic!("{SOCKET}: {e}"));
    // Who may use it is decided by uid, in serve().
    fs::set_permissions(SOCKET, fs::Permissions::from_mode(0o666)).unwrap_or_else(|e| panic!("{SOCKET}: {e}"));
    let d = Arc::new(Daemon { sensor: Mutex::new(sensor), fails: AtomicU32::new(0), user });
    for s in l.incoming().flatten() {
        let d = d.clone();
        std::thread::spawn(move || {
            if let Err(e) = serve(&d, s) && e.kind() != io::ErrorKind::UnexpectedEof {
                eprintln!("client: {e}");
            }
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lines_come_whole() {
        let (a, mut b) = UnixStream::pair().unwrap();
        let mut c = Client { s: a, buf: Vec::new() };
        b.write_all(b"ver").unwrap();
        c.fill().unwrap();
        assert_eq!(c.line(), None);
        b.write_all(b"ify\nlit\n").unwrap();
        c.fill().unwrap();
        assert_eq!(c.line().as_deref(), Some("verify"));
        assert_eq!(c.line().as_deref(), Some("lit"));
        drop(b);
        assert!(c.fill().is_err());
    }
}
