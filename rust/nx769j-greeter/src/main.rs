//! Touch login and lock screen for the RedMagic 9S Pro.
//!
//! Login (default): run by greetd inside cage; without greetd it exits.
//!
//! 1. SIM PIN: when ModemManager reports the SIM locked, a numeric keypad
//!    sends the PIN to it (polkit lets the greeter user do it). It can be
//!    skipped; the modem then stays locked until the next login.
//! 2. Password: an on-screen keyboard; greetd checks it with PAM and starts
//!    the user's session (Hyprland).
//!
//! The password step goes through greetd's PAM conversation, so a later
//! fingerprint module (pam_fprintd) fits in as one more auth message.
//!
//! Lock (--lock): run in the user's Hyprland session. If the user set a
//! short PIN (nx769j-pin), the numeric keypad asks for it first, with
//! "Usar contraseña" as the other way in; after PIN_MAX_FAILS wrong PINs
//! only the password works, until it is used once. The PIN has no OK key:
//! it is checked when its last digit is typed. Otherwise the same
//! password screen, shown through the ext-session-lock protocol
//! (gtk4-session-lock): if this program dies, the session stays locked.
//! The password is checked with PAM (service nx769j-lock). SIGUSR1 clears
//! what was typed, sent when the screen turns on, since the touchscreen
//! stays live while it is off. Needs LD_PRELOAD=libgtk4-layer-shell.so
//! (see nx769j-lock).
//!
//! Look (lock): the shell's wallpaper (~/.local/state/nx769j-wallpaper),
//! the status bar's icons (icons.rs), and a big clock (clock.rs) that forms out of glitching characters each time the screen turns
//! on or the minute changes. The keypad is hidden: a swipe up (or a tap on
//! the hint) brings it as a layer of its own over a blurred, dark copy of
//! the wallpaper, the PIN's circles a little below the middle, and the time
//! fades out; a
//! swipe down or 30 s untouched hides it again. Black, white and the
//! island's mint (#00ffb7), white PIN keys. The lock is drawn by cairo
//! (software, see nx769j-lock), so the blur is made once, on a small copy
//! of the wallpaper, and only faded in. Login mode keeps the keypad shown
//! and has no wallpaper (the greeter user cannot read the user's home).
//! Under the date, Arch's logo glitches into Hyprland's and back (logos.rs).
//! With a mask for the wallpaper, its subject stands in front of the clock,
//! which moves down to it, date and logo above (depth.rs).
//! The lock's own wallpaper is ~/.local/state/nx769j-wallpaper-lock; without
//! it, the home screen's. One with an animation (Fondos) moves (live.rs).
//! A wallpaper with a layout of its own, made in the Fondos app, shows that
//! instead (scene.rs); with a call or an alarm, the ordinary clock.
//!
//! With an enrolled finger (nx769j-fingerd), a mark over the sensor while the
//! keypad is hidden: a finger on it lights the sensor and unlocks (finger.rs).
//! Not after 5 wrong fingers, nor with the PIN blocked, until the PIN or the
//! password are used.
//!
//! --preview: the lock screen in an ordinary window, to look at it while
//! working on it. It locks nothing; unlocking closes it.

mod clock;
mod depth;
mod finger;
mod greetd;
mod icons;
mod live;
mod logos;
mod modem;
mod scene;

use gtk::prelude::*;
use gtk::{gdk, gio, glib};
use gtk::gdk_pixbuf::{InterpType, Pixbuf};
use gtk4_session_lock::Instance as SessionLock;
use nx769j_auth::{PAM_SERVICE, PIN_MAX_FAILS, PinStore, pam};
use nx769j_scene::Style;
use std::cell::{Cell, RefCell};
use std::fs;
use std::rc::Rc;
use std::time::{Duration, Instant};

const MODEM_WAIT: Duration = Duration::from_secs(25);
/// Right margin of the date.
const DATE_MARGIN: i32 = 28;
/// Space above the clock (lock mode).
const CLOCK_MARGIN: i32 = 70;
/// The clock moving between its place in the picture and the top.
const DEPTH_MOVE: Duration = Duration::from_millis(320);
/// Space under the keypad's layer (lock mode): the PIN's circles a little
/// below the middle of the screen, the password's keyboard above SOS.
const PIN_BOTTOM: i32 = 176;
const KEYBOARD_BOTTOM: i32 = 84;
/// PIN of unknown length (the first time after setting it): checked after
/// this long without typing.
const PIN_PAUSE: Duration = Duration::from_millis(1200);
/// Unlocking: the lock screen blurs (as .leaving in CSS)...
const BLUR: Duration = Duration::from_millis(200);
/// ...and the session comes out of the blur.
const FADE: Duration = Duration::from_millis(420);
/// Busy, or with no finger enrolled.
const FINGER_RETRY: Duration = Duration::from_secs(5);
/// The service stops for each sleep and takes over 1 s to come back: how often it
/// is looked for, and how many times before leaving it to tick().
const FINGER_SOON: Duration = Duration::from_millis(200);
const FINGER_LOOKS: u32 = 50;
const SWIPE_HINT: &str = "Desliza hacia arriba para desbloquear";
const SEARCHING: &str = "Buscando el módem…";
const BATTERY: &str = "/sys/class/power_supply/qcom-battmgr-bat";

const CSS: &str = r#"
window { background: #000000; color: #ffffff; border-radius: 0; }
.shade { background: rgba(0, 0, 0, 0.22); }
.frost { opacity: 0; transition: opacity 320ms ease-out; }
.open .frost { opacity: 1; }
.frost-dim { background: rgba(0, 0, 0, 0.62); }
/* unlocking: only the blurred picture stays, without its shade */
.lock.leaving .frost { opacity: 1; transition: opacity 200ms ease-out; }
.lock.leaving .frost-dim { opacity: 0; transition: opacity 200ms ease-out; }
.lock.leaving > .frost ~ * { opacity: 0; animation: none; transition: opacity 160ms ease-out; }
/* the keypad's layer (lock): the time gives way, the keys rise a little */
.lock .gives-way { transition: opacity 220ms ease-out; }
.lock.open .gives-way { opacity: 0; }
.lock .sheet { transform: translateY(70px); transition: transform 380ms cubic-bezier(0.2, 0.8, 0.2, 1); }
.lock.open .sheet { transform: none; }
.sb { font-family: "CaskaydiaCove NF"; font-size: 19px; color: #ffffff; }
.sb-text { font-family: "CaskaydiaCove NF"; font-size: 15px; color: #ffffff; }
.sb-small { font-family: "CaskaydiaCove NF"; font-size: 12px; font-weight: bold; color: #ffffff; }
.date { font-family: "CaskaydiaCove NF"; font-size: 18px; color: #ffffff; }
.hint-arrow { font-family: "CaskaydiaCove NF"; font-size: 28px; color: #00ffb7; }
.hint-text { font-size: 15px; color: rgba(255, 255, 255, 0.8); }
/* in steps, 15 a second: GTK's cairo renderer paints the whole window for each
   one, and at the screen's 120 it left no time for the clock's movements */
.hint { animation: breathe 2.4s steps(18) infinite; }
@keyframes breathe { 0% { opacity: 0.45; } 50% { opacity: 1; } 100% { opacity: 0.45; } }
.title { font-size: 19px; font-weight: 600; }
.subtitle { font-size: 15px; color: rgba(255, 255, 255, 0.7); }
.subtitle.error { color: #ff6b6b; }
.secret { font-size: 26px; letter-spacing: 8px; min-height: 40px; color: #ffffff; }
.pad button { font-family: "Oswald"; font-size: 39px; font-weight: 500;
  min-width: 96px; min-height: 96px; padding: 0; border-radius: 48px;
  background: #ffffff; color: #000000; border: none; box-shadow: none;
  transition: background 280ms ease-out, color 280ms ease-out; }
/* lock screen: glass circles over the dark layer */
.lock .pad button { background: rgba(255, 255, 255, 0.20); color: #ffffff; }
.lock .pad button.quiet { background: transparent; }
.pad button:active, .lock .pad button:active { background: #ffffff; color: #000000; transition: none; }
.pad button.action { background: #00ffb7; color: #000000; border: none; }
.pad button.action:active { background: #7affda; }
.pad button.quiet { font-family: "CaskaydiaCove NF"; background: transparent; color: #ffffff; font-size: 32px; }
.pad button.quiet:active { color: #000000; }
.kbd button { font-size: 26px; min-height: 66px; min-width: 0;
  padding: 0; border-radius: 12px; background: rgba(255, 255, 255, 0.10); color: #ffffff;
  border: 1px solid rgba(255, 255, 255, 0.18); box-shadow: none; }
.kbd button:active { background: rgba(0, 255, 183, 0.30); border-color: #00ffb7; }
.kbd button.mod { background: rgba(255, 255, 255, 0.20); font-size: 19px; }
.kbd button.mod.on { background: #ffffff; color: #000000; }
.kbd button.action { background: #00ffb7; color: #000000; border: none; }
.finger { font-family: "Material Symbols Rounded"; font-size: 58px; color: rgba(255, 255, 255, 0.75); }
.eye { background: transparent; border: none; box-shadow: none;
  font-family: "Material Symbols Rounded"; font-size: 26px; color: rgba(255, 255, 255, 0.7);
  min-width: 48px; min-height: 44px; }
.sos { font-family: "Oswald"; font-size: 17px; font-weight: 600; min-width: 54px; min-height: 54px;
  padding: 0; border-radius: 27px; background: rgba(255, 255, 255, 0.14); color: #ffffff;
  border: 1px solid rgba(255, 255, 255, 0.28); box-shadow: none; }
.sos:active { background: #00ffb7; color: #ffffff; }
.link { background: transparent; border: none; box-shadow: none;
  color: #00ffb7; font-size: 16px; }
.card { background: rgba(0, 0, 0, 0.62); border-radius: 28px; padding: 16px;
  border: 1px solid rgba(255, 255, 255, 0.12); }
.card button { font-size: 17px; font-weight: 600; min-height: 54px; border-radius: 27px;
  background: rgba(255, 255, 255, 0.12); color: #ffffff;
  border: 1px solid rgba(255, 255, 255, 0.18); box-shadow: none; }
.card button.stop, .card button.answer { background: #00ffb7; color: #000000; border: none; }
.card button.hangup { background: #ff453a; color: #ffffff; border: none; }
.alarm label.alarm-time { font-family: "CaskaydiaCove NF"; font-size: 34px; font-weight: 300; color: #00ffb7; }
.alarm label.alarm-title { font-size: 17px; }
.call label.call-app { font-size: 15px; color: rgba(255, 255, 255, 0.7); }
.call label.call-who { font-size: 30px; font-weight: 300; }
.call label.call-hint { font-size: 14px; color: #00ffb7; }
"#;

/// The shell's neo theme over CSS (lock screen only): square, black lines,
/// hard shadows, cyan and white, some mint.
const CSS_NEO: &str = r#"
window { background: #ffffff; color: #000000; }
.shade { background: rgba(255, 255, 255, 0.45); }
.frost-dim { background: rgba(255, 255, 255, 0.80); }
.hint-arrow, .alarm label.alarm-time, .call label.call-hint { color: #000000; }
.subtitle, .call label.call-app { color: rgba(0, 0, 0, 0.75); }
.secret, .link { color: #000000; }
.subtitle.error { color: #b34700; }
.hint-text, .date, .sb, .sb-text, .sb-small { color: #000000; }
.lock .pad button, .kbd button, .sos, .card button {
  border-radius: 0; border: 3px solid #000000; background: #ffffff; color: #000000;
  box-shadow: 5px 5px 0 #000000; }
.kbd button { box-shadow: 3px 3px 0 #000000; border-width: 2px; }
.lock .pad button:active, .kbd button:active, .sos:active, .card button:active {
  background: #00ffb7; color: #000000; border-color: #000000; box-shadow: none; }
.lock .pad button.action, .kbd button.action, .kbd button.mod.on, .card button.stop, .card button.answer {
  background: #00ffff; color: #000000; border: 3px solid #000000; }
.kbd button.mod { background: #00ffb7; }
.lock .pad button.quiet { background: #00ffb7; color: #000000; }
/* the PIN's keys: round and see-through, also here */
.lock .pad button { min-width: 90px; min-height: 90px; border-radius: 48px;
  background: rgba(255, 255, 255, 0.45); box-shadow: none; }
.lock .pad button.quiet { background: rgba(0, 255, 183, 0.45); }
.lock .pad button:active, .lock .pad button.quiet:active { background: #00ffb7; }
.eye, .finger { color: #000000; }
.card { background: #ffffff; border-radius: 0; border: 3px solid #000000; box-shadow: 6px 6px 0 #000000; }
"#;

type Action = Rc<dyn Fn()>;

static DARK_INK: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// Each channel of what is drawn by hand (clock, icons): white, or black in neo.
fn ink() -> f64 {
    if DARK_INK.load(std::sync::atomic::Ordering::Relaxed) { 0.0 } else { 1.0 }
}

/// The theme chosen in the shell (Theme.qml) is neo.
fn neo_theme() -> bool {
    std::env::var("HOME").is_ok_and(|h| read(&format!("{h}/.local/state/nx769j-theme")) == "neo")
}

/// Hyprland draws the workspaces under the lock screen (on) or black (off,
/// as it must be while locked). Only on for the fade once the PIN or the
/// password was right.
fn show_session_below(on: bool) {
    let _ = std::process::Command::new("hyprctl")
        .args(["eval", &format!("hl.config({{ misc = {{ session_lock_xray = {on} }} }})")])
        .env_remove("LD_PRELOAD")
        .stdout(std::process::Stdio::null()).stderr(std::process::Stdio::null())
        .spawn();
}

/// Tells the phone shell that the lock is going, so its island is already a
/// circle between the bar's pills when the session shows (Island.qml).
fn island_leaving() {
    let _ = std::process::Command::new("qs")
        .args(["ipc", "call", "island", "leaving"])
        .env_remove("LD_PRELOAD")
        .stdout(std::process::Stdio::null()).stderr(std::process::Stdio::null())
        .spawn();
}

/// What every window shares.
struct Ctx {
    lock_mode: bool,
    user: String,
    session_cmd: Vec<String>,
    pins: PinStore,
    app: gtk::Application,
    lock: RefCell<Option<SessionLock>>,
}

impl Ctx {
    /// A PIN is set and not blocked by too many failures (lock mode only).
    fn pin_usable(&self) -> bool {
        self.lock_mode && self.pins.usable()
    }

    /// Password accepted: unlock (lock mode) or let greetd start the
    /// session (login mode).
    fn finish(&self) {
        match self.lock.borrow().as_ref() {
            Some(l) => l.unlock(),
            None => self.app.quit(),
        }
    }
}

// --- keys ----------------------------------------------------------------------

/// Files shared with the phone shell's alarms (Events.qml), in the session's
/// runtime directory.
fn alarm_path(name: &str) -> String {
    let dir = std::env::var("XDG_RUNTIME_DIR")
        .unwrap_or_else(|_| format!("/run/user/{}", unsafe { libc::getuid() }));
    format!("{dir}/{name}")
}

/// Tells the shell to stop or snooze the ringing alarm.
fn alarm_command(cmd: &str) {
    let _ = fs::write(alarm_path("nx769j-alarm-cmd"), format!("{cmd}\n"));
    let _ = fs::write(alarm_path("nx769j-alarm-ringing"), "");
}

/// Tells the shell (Notifs.qml) what to do with the incoming call:
/// "answer" opens the app's call screen (behind the lock: unlock to take
/// it), "silence" stops the ringtone.
fn call_command(cmd: &str) {
    let _ = fs::write(alarm_path("nx769j-call-cmd"), format!("{cmd}\n"));
}

/// An order to the phone's own service (apps/telefono) about the call in
/// progress: it needs no app on screen.
fn phone_command(what: &str) {
    let r = std::process::Command::new("gdbus")
        .args(["call", "--session", "--dest", "org.nx769j.Telefono", "--object-path", "/org/nx769j/Telefono",
            "--method", "org.nx769j.Telefono1.Do", what, "", ""])
        .stdout(std::process::Stdio::null())
        .spawn();
    if let Ok(mut c) = r {
        std::thread::spawn(move || c.wait());
    }
}

/// A key. It acts when the finger lands, as phone keyboards do: a
/// Button "clicked" needs the release inside the key, and a finger that
/// slides a little while typing fast lost the key (2-dic: 2 of 8 letters
/// of a password went missing).
fn button(label: &str, cb: Action, classes: &[&str]) -> gtk::Button {
    let b = gtk::Button::with_label(label);
    for c in classes {
        b.add_css_class(c);
    }
    let press = gtk::GestureClick::builder().button(0)
        .propagation_phase(gtk::PropagationPhase::Capture).build();
    // Deferred: the shift key rebuilds the keyboard, this button included.
    press.connect_pressed(move |_, _, _, _| {
        let cb = cb.clone();
        glib::idle_add_local_once(move || cb());
    });
    b.add_controller(press);
    b
}

/// Digits 0-9, in a new random order when `shuffle` (lock PIN), so smudges
/// or someone watching do not give the PIN away. Without `on_ok` there is no
/// OK key and the delete key takes its place.
fn num_pad(on_key: Rc<dyn Fn(&str)>, on_back: Action, on_ok: Option<Action>, shuffle: bool) -> gtk::Grid {
    let g = gtk::Grid::builder().row_spacing(18).column_spacing(26)
        .halign(gtk::Align::Center).build();
    g.add_css_class("pad");
    let mut keys: Vec<String> = "1234567890".chars().map(String::from).collect();
    if shuffle {
        shuffle_keys(&mut keys);
    }
    let key = |k: &String| -> Action {
        let (on_key, k) = (on_key.clone(), k.clone());
        Rc::new(move || on_key(&k))
    };
    for (i, k) in keys[..9].iter().enumerate() {
        g.attach(&button(k, key(k), &[]), (i % 3) as i32, (i / 3) as i32, 1, 1);
    }
    g.attach(&button("\u{F0B5C}", on_back, &["quiet"]), if on_ok.is_some() { 0 } else { 2 }, 3, 1, 1);
    g.attach(&button(&keys[9], key(&keys[9]), &[]), 1, 3, 1, 1);
    match on_ok {
        Some(ok) => g.attach(&button("✓", ok, &["action"]), 2, 3, 1, 1),
        // keeps the column, so the last digit stays in the middle
        None => g.attach(&gtk::Box::builder().width_request(96).build(), 0, 3, 1, 1),
    }
    // round whatever the height of the row (the glyphs' fonts differ)
    let mut key = g.first_child();
    while let Some(k) = key {
        k.set_valign(gtk::Align::Center);
        key = k.next_sibling();
    }
    g
}

/// Fisher-Yates with the kernel's random numbers.
fn shuffle_keys(keys: &mut [String]) {
    use std::io::Read;
    let mut rnd = [0u8; 4 * 10];
    if fs::File::open("/dev/urandom").and_then(|mut f| f.read_exact(&mut rnd)).is_err() {
        return;
    }
    for i in (1..keys.len()).rev() {
        let r = u32::from_ne_bytes(rnd[i * 4..i * 4 + 4].try_into().unwrap());
        keys.swap(i, (r % (i as u32 + 1)) as usize);
    }
}

/// Spanish QWERTY with a one-shot shift and a symbols layer.
struct Keyboard {
    root: gtk::Box,
    shift: Cell<bool>,
    symbols: Cell<bool>,
    on_key: Rc<dyn Fn(&str)>,
    on_back: Action,
    on_ok: Action,
}

const LETTERS: [&str; 3] = ["qwertyuiop", "asdfghjklñ", "zxcvbnm"];
const SYMBOLS: [&str; 3] = ["1234567890", "@#€_&-+()/", "*\"':;!?"];

impl Keyboard {
    fn new(on_key: Rc<dyn Fn(&str)>, on_back: Action, on_ok: Action) -> Rc<Self> {
        let root = gtk::Box::new(gtk::Orientation::Vertical, 7);
        root.add_css_class("kbd");
        let k = Rc::new(Keyboard { root, shift: Cell::new(false), symbols: Cell::new(false), on_key, on_back, on_ok });
        k.build();
        k
    }

    fn row(&self) -> gtk::Box {
        let r = gtk::Box::new(gtk::Orientation::Horizontal, 4);
        self.root.append(&r);
        r
    }

    fn key(&self, row: &gtk::Box, label: &str, cb: Action, classes: &[&str], expand: i32) -> gtk::Button {
        let b = button(label, cb, classes);
        b.set_hexpand(true);
        b.set_size_request(30 * expand, -1);
        row.append(&b);
        b
    }

    fn typer(self: &Rc<Self>, c: &str) -> Action {
        let (me, c) = (Rc::downgrade(self), c.to_string());
        Rc::new(move || if let Some(me) = me.upgrade() { me.type_char(&c) })
    }

    fn act(self: &Rc<Self>, f: fn(&Rc<Self>)) -> Action {
        let me = Rc::downgrade(self);
        Rc::new(move || if let Some(me) = me.upgrade() { f(&me) })
    }

    fn build(self: &Rc<Self>) {
        while let Some(c) = self.root.first_child() {
            self.root.remove(&c);
        }
        let (shift, symbols) = (self.shift.get(), self.symbols.get());
        let layer = if symbols { SYMBOLS } else { LETTERS };
        for (i, chars) in layer.iter().enumerate() {
            let r = self.row();
            if i == 2 {
                if symbols {
                    self.key(&r, ".", self.typer("."), &["mod"], 2);
                } else {
                    let s = self.key(&r, "⇧", self.act(|k| { k.shift.set(!k.shift.get()); k.build(); }), &["mod"], 2);
                    if shift {
                        s.add_css_class("on");
                    }
                }
            }
            for c in chars.chars() {
                let c: String = if shift && !symbols { c.to_uppercase().collect() } else { c.into() };
                self.key(&r, &c, self.typer(&c), &[], 1);
            }
            if i == 2 {
                self.key(&r, "⌫", self.on_back.clone(), &["mod"], 2);
            }
        }
        let r = self.row();
        self.key(&r, if symbols { "ABC" } else { "?123" },
                 self.act(|k| { k.symbols.set(!k.symbols.get()); k.shift.set(false); k.build(); }), &["mod"], 3);
        self.key(&r, ",", self.typer(","), &[], 1);
        self.key(&r, "espacio", self.typer(" "), &[], 8);
        self.key(&r, ".", self.typer("."), &[], 1);
        self.key(&r, "✓", self.on_ok.clone(), &["action"], 3);
    }

    fn type_char(self: &Rc<Self>, c: &str) {
        (self.on_key)(c);
        if self.shift.get() {
            self.shift.set(false);
            self.build();
        }
    }
}

// --- status line -----------------------------------------------------------------

fn read(path: &str) -> String {
    fs::read_to_string(path).map(|s| s.trim().to_string()).unwrap_or_default()
}

/// What the status bar shows, read off the UI thread (D-Bus may block).
#[derive(Default)]
struct Status {
    /// Level 0-100 and charging.
    battery: Option<(f64, bool)>,
    /// Connected: the signal in dBm (-100 when unknown).
    wifi_dbm: Option<i32>,
    cell: Option<modem::Cell>,
}

/// The connected network's level in dBm. By `iw`: the kernel has no
/// /proc/net/wireless (CONFIG_CFG80211_WEXT is off).
fn wifi_signal() -> Option<i32> {
    let out = std::process::Command::new("/usr/bin/iw").args(["dev", "wlan0", "link"])
        .env_remove("LD_PRELOAD") // the lock's layer-shell library, with all of GTK
        .output().ok()?;
    // "	signal: -50 dBm"
    String::from_utf8_lossy(&out.stdout).lines()
        .find_map(|l| l.trim().strip_prefix("signal:")?.split_whitespace().next()?.parse().ok())
}

fn read_status() -> Status {
    let battery = read(&format!("{BATTERY}/capacity")).parse::<f64>().ok().map(|cap| {
        (cap, matches!(read(&format!("{BATTERY}/status")).as_str(), "Charging" | "Full"))
    });
    let wifi_dbm = (read("/sys/class/net/wlan0/operstate") == "up").then(|| wifi_signal().unwrap_or(-100));
    Status { battery, wifi_dbm, cell: modem::cell().ok().flatten() }
}

// --- wallpaper -------------------------------------------------------------------

/// Pixels of an image, to be made a texture in the UI thread (a Pixbuf
/// cannot cross threads).
struct Raw {
    bytes: glib::Bytes,
    width: i32,
    height: i32,
    stride: usize,
    alpha: bool,
}

impl Raw {
    fn of(pb: &Pixbuf) -> Raw {
        Raw { bytes: pb.read_pixel_bytes(), width: pb.width(), height: pb.height(),
              stride: pb.rowstride() as usize, alpha: pb.has_alpha() }
    }

    fn texture(&self) -> gdk::Texture {
        let format = if self.alpha { gdk::MemoryFormat::R8g8b8a8 } else { gdk::MemoryFormat::R8g8b8 };
        gdk::MemoryTexture::new(self.width, self.height, format, &self.bytes, self.stride).upcast()
    }
}

/// The wallpaper in cairo's own format. As a texture, GTK's cairo renderer
/// converts all of it again for every picture of any animation, on every core.
struct Photo {
    bytes: Vec<u8>,
    width: i32,
    height: i32,
}

impl Photo {
    fn of(pb: &Pixbuf) -> Photo {
        let (px, stride, n) = (pb.read_pixel_bytes(), pb.rowstride() as usize, pb.n_channels() as usize);
        let (width, height) = (pb.width(), pb.height());
        let mut bytes = Vec::with_capacity(width as usize * height as usize * 4);
        for row in px.chunks(stride).take(height as usize) {
            for p in row.chunks_exact(n).take(width as usize) {
                bytes.extend_from_slice(&[p[2], p[1], p[0], 255]);
            }
        }
        Photo { bytes, width, height }
    }

    /// Fills `area` with it, centred.
    fn show(self, area: &gtk::DrawingArea) {
        let Ok(surface) = gtk::cairo::ImageSurface::create_for_data(
            self.bytes, gtk::cairo::Format::Rgb24, self.width, self.height, self.width * 4) else { return };
        let size = (self.width, self.height);
        area.set_draw_func(move |area, cr, w, h| paint_cover(&surface, size, area, cr, (w, h)));
        area.queue_draw();
    }
}

/// Fills `area` (`w` x `h`) with the picture, centred.
fn paint_cover(surface: &gtk::cairo::ImageSurface, (iw, ih): (i32, i32), area: &gtk::DrawingArea, cr: &gtk::cairo::Context, (w, h): (i32, i32)) {
    let (iw, ih) = (iw as f64, ih as f64);
    let px = area.scale_factor() as f64;
    let (w, h) = (w as f64 * px, h as f64 * px);
    let s = (w / iw).max(h / ih);
    // already of the screen's size: pixel by pixel
    let exact = s <= 1.0 && s > 0.998;
    let s = if exact { 1.0 } else { s };
    cr.scale(1.0 / px, 1.0 / px);
    cr.translate(((w - iw * s) / 2.0).round(), ((h - ih * s) / 2.0).round());
    cr.scale(s, s);
    if cr.set_source_surface(surface, 0.0, 0.0).is_ok() {
        cr.source().set_filter(if exact { gtk::cairo::Filter::Nearest } else { gtk::cairo::Filter::Bilinear });
        let _ = cr.paint();
    }
}

/// The folder of the wallpapers and the file in use (each theme has its own).
fn wallpaper() -> Option<(std::path::PathBuf, String)> {
    let home = std::env::var("HOME").ok()?;
    let suffix = if neo_theme() { "-neo" } else { "" };
    let dir = std::path::Path::new(&home).join("Pictures/wallpapers");
    // the lock's own; without one, or gone, the home screen's
    ["-lock", ""].iter().map(|which| read(&format!("{home}/.local/state/nx769j-wallpaper{which}{suffix}")))
        .find(|name| !name.is_empty() && !name.contains('/') && dir.join(name).is_file())
        .map(|name| (dir, name))
}

/// The shell's wallpaper, scaled to cover `w` x `h` pixels, and a small
/// blurred copy of it (the backdrop of the keypad).
/// And its subject, when it has a mask (depth.rs).
fn load_wallpaper(w: i32, h: i32, scale: i32, style: Option<Style>) -> Option<(Photo, Raw, Option<depth::Cut>, Option<live::Spec>)> {
    let (dir, name) = wallpaper()?;
    let path = dir.join(&name);
    let mask = dir.join(format!(".depth/{name}.png"));
    // as .shade, in CSS and CSS_NEO
    let (grey, opacity) = if neo_theme() { (1.0, 0.45) } else { (0.0, 0.22) };
    // one that moves: no subject in front, it would not follow the picture
    let file = dir.join(format!(".live/{name}.mp4"));
    let spec = file.is_file().then(|| Pixbuf::file_info(&path)).flatten().map(|(_, iw, ih)| {
        let (x, y, pw, ph) = style.as_ref().map(|s| s.view).unwrap_or_default().part((iw, ih), (w, h));
        let (iw, ih) = (iw as f64, ih as f64);
        let part = (x as f64 / iw, y as f64 / ih, pw as f64 / iw, ph as f64 / ih);
        live::Spec { fps: live::fps(&file), file, part, size: (w, h),
                     shade: (grey, style.as_ref().and_then(|s| s.shade).unwrap_or(opacity)) }
    });
    let small = |pb: &Pixbuf| pb.scale_simple((pb.width() / 14).max(8), (pb.height() / 14).max(8), InterpType::Tiles);
    if let Some(style) = style {
        // the part of the picture chosen by the user
        let part = |pb: &Pixbuf| {
            let (x, y, pw, ph) = style.view.part((pb.width(), pb.height()), (w, h));
            pb.new_subpixbuf(x, y, pw, ph).scale_simple(w, h, InterpType::Bilinear)
        };
        let sharp = part(&Pixbuf::from_file(&path).ok()?)?;
        let small = small(&sharp)?;
        let cut = (spec.is_none() && style.items.iter().any(|i| i.behind)).then(|| Pixbuf::from_file(&mask).ok()).flatten()
            .and_then(|m| part(&m)).map(|m| depth::whole(&m, &sharp, scale, (grey, style.shade.unwrap_or(opacity))));
        return Some((Photo::of(&sharp), Raw::of(&blurred(&small)), cut, spec));
    }
    let (_, iw, ih) = Pixbuf::file_info(&path)?;
    let s = (w as f64 / iw as f64).max(h as f64 / ih as f64);
    let (sw, sh) = (((iw as f64) * s).ceil() as i32, ((ih as f64) * s).ceil() as i32);
    let sharp = Pixbuf::from_file_at_scale(&path, sw, sh, false).ok()?;
    let small = small(&sharp)?;
    // from right under the date to the middle of the screen
    let cut = if spec.is_some() { None } else {
        depth::cut(&mask, &sharp, (w, h, scale), (grey, opacity), (120, h / scale / 2 - clock::HEIGHT))
    };
    Some((Photo::of(&sharp), Raw::of(&blurred(&small)), cut, spec))
}

/// Three box blur passes (radius 2) each way: close to a gaussian.
fn blurred(pb: &Pixbuf) -> Pixbuf {
    let (w, h, n, stride) = (pb.width() as usize, pb.height() as usize,
                             pb.n_channels() as usize, pb.rowstride() as usize);
    let mut px = pb.read_pixel_bytes().to_vec();
    let r = 2i64;
    let mut line = Vec::new();
    for _ in 0..3 {
        for (len, step, count, base) in [(w, n, h, stride), (h, stride, w, n)] {
            for k in 0..count {
                let start = k * base;
                for c in 0..n.min(3) {
                    line.clear();
                    line.extend((0..len).map(|i| px[start + i * step + c] as i64));
                    for i in 0..len as i64 {
                        let (a, b) = ((i - r).max(0), (i + r).min(len as i64 - 1));
                        let sum: i64 = line[a as usize..=b as usize].iter().sum();
                        px[start + i as usize * step + c] = (sum / (b - a + 1)) as u8;
                    }
                }
            }
        }
    }
    Pixbuf::from_bytes(&glib::Bytes::from_owned(px), pb.colorspace(), pb.has_alpha(),
                       pb.bits_per_sample(), pb.width(), pb.height(), pb.rowstride())
}

// --- the screen ------------------------------------------------------------------

enum SimResult {
    Wrong(modem::State),
    Done,
}

struct Greeter {
    ctx: Rc<Ctx>,
    win: gtk::ApplicationWindow,
    layers: gtk::Overlay,
    clock: Rc<clock::Clock>,
    /// The user's own layout, in place of clock, date and logos.
    scene: Option<Rc<scene::Scene>>,
    /// The wallpaper's animation, if it has one.
    live: RefCell<Option<Rc<live::Live>>>,
    minute: RefCell<String>,
    /// Top of the clock among the wallpaper's subject (None: no depth), and
    /// how much it is there: 1, or 0 with a card.
    depth_top: Cell<Option<i32>>,
    depth: Cell<f64>,
    depth_to: Cell<f64>,
    date: gtk::Label,
    logos: Rc<logos::Logos>,
    sb_operator: gtk::Label,
    sb_wifi: icons::Icon,
    sb_tech: gtk::Label,
    sb_cell: icons::Icon,
    sb_roaming: gtk::Label,
    sb_battery: icons::Icon,
    sb_bolt: gtk::Label,
    hint: gtk::Box,
    hint_text: gtk::Label,
    panel: gtk::Revealer,
    pad_open: Cell<bool>,
    last_touch: Cell<Instant>,
    alarm: gtk::Box,
    alarm_time: gtk::Label,
    alarm_title: gtk::Label,
    call: gtk::Box,
    call_app: gtk::Label,
    call_who: gtk::Label,
    call_hint: gtk::Label,
    call_reject: gtk::Button,
    /// the modem call in progress: who, how long, Altavoz / Colgar
    talk: gtk::Box,
    talk_time: gtk::Label,
    talk_who: gtk::Label,
    title: gtk::Label,
    subtitle: gtk::Label,
    dots: gtk::Label,
    eye: gtk::Button,
    keys: gtk::Box,
    link: gtk::Button,
    link_action: RefCell<Option<Action>>,
    secret: RefCell<String>,
    /// Counts changes of `secret`, for the PIN's check after a pause.
    typed: Cell<u32>,
    busy: Cell<bool>,
    reveal: Cell<bool>,
    status_busy: Cell<bool>,
    sim_path: RefCell<String>,
    mark: finger::Mark,
    finger: RefCell<Option<Rc<finger::Link>>>,
    /// Too many wrong fingers: not until the PIN or the password.
    finger_locked: Cell<bool>,
    /// When the last link ended by itself: not again at once.
    finger_gone: Cell<Option<Instant>>,
    /// Looking for the service after it went away (looks left).
    finger_looks: Cell<u32>,
    /// Counts the texts put in the hint, so an old timer does not clear a new one.
    hints: Cell<u32>,
}

impl Greeter {
    fn new(ctx: Rc<Ctx>) -> Rc<Self> {
        let win = gtk::ApplicationWindow::builder().application(&ctx.app).title("nx769j-greeter").build();
        let lock_mode = ctx.lock_mode;

        // Layers: wallpaper, a light shade, the blurred copy (shown with the
        // keypad, class "open"), then the content.
        let sharp = gtk::DrawingArea::new();
        let soft = gtk::Picture::builder().content_fit(gtk::ContentFit::Cover).can_shrink(true).build();
        let frost = gtk::Overlay::builder().child(&soft).css_classes(["frost"]).can_target(false).build();
        frost.add_overlay(&gtk::Box::builder().css_classes(["frost-dim"]).build());
        let layers = gtk::Overlay::builder().child(&sharp).build();
        let dim = gtk::Box::builder().css_classes(["shade"]).can_target(false).build();
        layers.add_overlay(&dim);
        if lock_mode {
            layers.add_css_class("lock");
        }
        layers.add_overlay(&frost);
        let style = if lock_mode { wallpaper().and_then(|(dir, name)| Style::load(&dir, &name)) } else { None };
        let scene = style.as_ref().map(|s| scene::Scene::new(s, neo_theme()));
        if let Some(scene) = &scene {
            scene.root.add_css_class("gives-way");
            layers.add_overlay(&scene.root);
        }
        if let Some(shade) = style.as_ref().and_then(|s| s.shade) {
            let css = gtk::CssProvider::new();
            let grey = if neo_theme() { 255 } else { 0 };
            css.load_from_string(&format!(".shade {{ background: rgba({grey}, {grey}, {grey}, {shade:.3}); }}"));
            gtk::style_context_add_provider_for_display(&layers.display(), &css, gtk::STYLE_PROVIDER_PRIORITY_USER + 2);
        }
        let root = gtk::Box::builder().orientation(gtk::Orientation::Vertical).spacing(10)
            .margin_bottom(24).margin_start(6).margin_end(6).build();
        layers.add_overlay(&root);
        layers.set_measure_overlay(&root, true);
        win.set_child(Some(&layers));
        let mut wallpaper = None;
        if lock_mode {
            let (w, h, scale) = gdk::Display::default()
                .and_then(|d| d.monitors().item(0).and_downcast::<gdk::Monitor>())
                .map(|m| (m.geometry().width() * m.scale_factor(), m.geometry().height() * m.scale_factor(), m.scale_factor()))
                .unwrap_or((1116, 2480, 2));
            let (sharp, soft, dim) = (sharp.downgrade(), soft.downgrade(), dim.downgrade());
            wallpaper = Some(async move {
                let (a, b, cut, spec) = gio::spawn_blocking(move || load_wallpaper(w, h, scale, style)).await.ok().flatten()?;
                let (sharp, soft, dim) = (sharp.upgrade()?, soft.upgrade()?, dim.upgrade()?);
                a.show(&sharp);
                soft.set_paintable(Some(&b.texture()));
                Some((cut, spec.and_then(|s| live::Live::play(s, &sharp, &dim))))
            });
        }

        let label = |class: &str| gtk::Label::builder().css_classes([class]).build();
        let wrapped = |class: &str| gtk::Label::builder().css_classes([class]).wrap(true)
            .justify(gtk::Justification::Center).build();

        // Status bar, as the shell's: operator left; Wi-Fi, network, battery right.
        let bar = gtk::CenterBox::builder().height_request(60).margin_start(16).margin_end(16).build();
        let sb_operator = gtk::Label::builder().css_classes(["sb-text"]).margin_top(8).build();
        bar.set_start_widget(Some(&sb_operator));
        let right = gtk::Box::builder().spacing(6).margin_top(8).build();
        let (sb_wifi, sb_cell, sb_battery) = (icons::Icon::wifi(), icons::Icon::cell(), icons::Icon::battery());
        sb_battery.area.set_margin_start(2);
        let sb_bolt = label("sb");
        let (sb_tech, sb_roaming) = (label("sb-small"), label("sb-small"));
        sb_roaming.set_text("R");
        sb_bolt.set_text("\u{F140B}"); // lightning_bolt
        sb_bolt.set_margin_start(-5);
        let cell_row = gtk::Box::builder().spacing(2).build();
        cell_row.append(&sb_tech);
        cell_row.append(&sb_cell.area);
        cell_row.append(&sb_roaming);
        for w in [sb_wifi.area.upcast_ref::<gtk::Widget>(), cell_row.upcast_ref(), sb_battery.area.upcast_ref(), sb_bolt.upcast_ref()] {
            right.append(w);
        }
        for w in [&sb_tech, &sb_roaming, &sb_bolt] {
            w.set_visible(false);
        }
        bar.set_end_widget(Some(&right));
        root.append(&bar);

        let clock = clock::Clock::new();
        clock.area.set_margin_top(if lock_mode { CLOCK_MARGIN } else { 10 });
        // the time in the middle, the date against the right margin
        let date = label("date");
        date.set_halign(gtk::Align::End);
        date.set_margin_end(DATE_MARGIN);
        root.append(&clock.area);
        root.append(&date);
        let logos = logos::Logos::new();
        logos.area.set_margin_top(14);
        logos.area.set_visible(lock_mode);
        root.append(&logos.area);

        // A calendar alarm ringing (the phone shell's Events.qml): its time,
        // title and the shell's two buttons, so it can be stopped locked.
        let alarm = gtk::Box::builder().orientation(gtk::Orientation::Vertical).spacing(6)
            .css_classes(["card", "alarm"]).margin_top(18).margin_start(18).margin_end(18).visible(false).build();
        let (alarm_time, alarm_title) = (label("alarm-time"), wrapped("alarm-title"));
        alarm.append(&alarm_time);
        alarm.append(&alarm_title);
        let alarm_buttons = gtk::Box::builder().spacing(10).homogeneous(true).margin_top(8).build();
        for (text, cmd, class) in [("Posponer 5 min", "snooze", "snooze"), ("Detener", "stop", "stop")] {
            alarm_buttons.append(&button(text, Rc::new(move || alarm_command(cmd)), &[class]));
        }
        alarm.append(&alarm_buttons);
        root.append(&alarm);

        // An incoming call (the phone shell's Notifs.qml, e.g. Telegram from
        // Droidloom): app, who, Silenciar / Contestar. Answering needs the
        // app's own screen, so Contestar opens it behind the lock and asks
        // to unlock.
        let call = gtk::Box::builder().orientation(gtk::Orientation::Vertical).spacing(4)
            .css_classes(["card", "call"]).margin_top(18).margin_start(18).margin_end(18).visible(false).build();
        let (call_app, call_who, call_hint) = (label("call-app"), wrapped("call-who"), wrapped("call-hint"));
        call_hint.set_visible(false);
        call.append(&call_app);
        call.append(&call_who);
        let call_buttons = gtk::Box::builder().spacing(10).homogeneous(true).margin_top(10).build();
        call.append(&call_buttons);
        call.append(&call_hint);
        root.append(&call);

        let talk = gtk::Box::builder().orientation(gtk::Orientation::Vertical).spacing(4)
            .css_classes(["card", "call"]).margin_top(18).margin_start(18).margin_end(18).visible(false).build();
        let (talk_time, talk_who) = (label("call-app"), wrapped("call-who"));
        talk.append(&talk_time);
        talk.append(&talk_who);
        let talk_buttons = gtk::Box::builder().spacing(10).homogeneous(true).margin_top(10).build();
        talk_buttons.append(&button("Altavoz", Rc::new(|| phone_command("speaker")), &["silence"]));
        talk_buttons.append(&button("Colgar", Rc::new(|| phone_command("hangup")), &["hangup"]));
        talk.append(&talk_buttons);
        root.append(&talk);
        let call_reject = button("Rechazar", Rc::new(|| call_command("reject")), &["hangup"]);
        call_reject.set_visible(false);
        call_buttons.append(&call_reject);
        root.append(&gtk::Box::builder().vexpand(true).build());

        let (title, subtitle) = (wrapped("title"), wrapped("subtitle"));
        let dots = gtk::Label::builder().css_classes(["secret"]).hexpand(true).build();
        let eye = gtk::Button::builder().label("visibility").css_classes(["eye"]).build();
        let dots_row = gtk::CenterBox::new();
        dots_row.set_center_widget(Some(&dots));
        dots_row.set_end_widget(Some(&eye));

        // The keypad panel slides up from the bottom; in its place, while it
        // is hidden, the hint (an overlay, so it keeps its room).
        let panel_box = gtk::Box::builder().orientation(gtk::Orientation::Vertical).spacing(10).build();
        panel_box.append(&title);
        panel_box.append(&subtitle);
        panel_box.append(&dots_row);
        let keys = gtk::Box::builder().margin_top(18).halign(gtk::Align::Fill).build();
        panel_box.append(&keys);
        let link = gtk::Button::builder().css_classes(["link"]).margin_top(8).build();
        panel_box.append(&link);
        panel_box.add_css_class("sheet");
        let panel = gtk::Revealer::builder().child(&panel_box).reveal_child(!lock_mode)
            .transition_type(gtk::RevealerTransitionType::Crossfade).transition_duration(280).build();
        let hint = gtk::Box::builder().orientation(gtk::Orientation::Vertical).spacing(2)
            .valign(gtk::Align::End).css_classes(["hint"]).margin_bottom(10).visible(lock_mode).build();
        let arrow = label("hint-arrow");
        arrow.set_text("\u{F0143}"); // chevron_up
        let hint_text = label("hint-text");
        hint_text.set_text(SWIPE_HINT);
        hint.append(&arrow);
        hint.append(&hint_text);
        if lock_mode {
            // a layer of its own, over the rest; only as big as its keys, so
            // a call's or an alarm's buttons still work
            hint.set_size_request(-1, 90);
            root.append(&hint);
            panel.set_valign(gtk::Align::End);
            panel.set_margin_start(6);
            panel.set_margin_end(6);
            panel.set_can_target(false);
            layers.add_overlay(&panel);
            for w in [clock.area.upcast_ref::<gtk::Widget>(), date.upcast_ref(), logos.area.upcast_ref()] {
                w.add_css_class("gives-way");
            }
        } else {
            root.append(&panel);
        }

        let g = Rc::new(Greeter {
            ctx, win, layers, clock, scene, live: RefCell::default(), minute: RefCell::default(), date, logos,
            depth_top: Cell::new(None), depth: Cell::new(0.0), depth_to: Cell::new(0.0),
            sb_operator, sb_wifi, sb_tech, sb_cell, sb_roaming, sb_battery, sb_bolt,
            hint, hint_text, panel, pad_open: Cell::new(!lock_mode), last_touch: Cell::new(Instant::now()),
            alarm, alarm_time, alarm_title, call, call_app, call_who, call_hint,
            call_reject, talk, talk_time, talk_who,
            title, subtitle, dots, eye, keys, link,
            link_action: RefCell::new(None),
            secret: RefCell::default(),
            typed: Cell::new(0),
            busy: Cell::new(false),
            reveal: Cell::new(false),
            status_busy: Cell::new(false),
            sim_path: RefCell::new("/".into()),
            mark: finger::Mark::new(),
            finger: RefCell::new(None),
            finger_locked: Cell::new(false),
            finger_looks: Cell::new(0),
            finger_gone: Cell::new(None),
            hints: Cell::new(0),
        });

        if let Some(wallpaper) = wallpaper {
            let w = Rc::downgrade(&g);
            glib::spawn_future_local(async move {
                let (Some((cut, live)), Some(g)) = (wallpaper.await, w.upgrade()) else { return };
                if let Some(l) = &live {
                    l.hold(g.pad_open.get());
                }
                *g.live.borrow_mut() = live;
                if let Some(cut) = cut {
                    match &g.scene {
                        Some(s) => s.set_front(depth::Layer::new(cut)),
                        None => g.start_depth(cut),
                    }
                }
            });
        }

        call_buttons.append(&button("Silenciar", g.act(|_| call_command("silence")), &["silence"]));
        call_buttons.append(&button("Contestar", g.act(|g| {
            call_command("answer");
            // the phone's own calls are answered here, others in their app
            if g.call_reject.get_visible() {
                return;
            }
            g.call_hint.set_text("Desbloquea para contestar en la app");
            g.call_hint.set_visible(true);
            g.show_pad(true);
        }), &["answer"]));

        // Emergency call, bottom left, with or without the keypad.
        if lock_mode {
            let sos = gtk::Button::builder().label("SOS").css_classes(["sos"])
                .halign(gtk::Align::Start).valign(gtk::Align::End).margin_start(20).margin_bottom(14).build();
            let w = Rc::downgrade(&g);
            sos.connect_clicked(move |_| if let Some(g) = w.upgrade() { g.emergency() });
            g.layers.add_overlay(&sos);
            g.layers.add_overlay(&g.mark.icon);
            g.layers.add_overlay(&g.mark.light); // over everything
        }

        // Swipe up anywhere: the keypad; swipe down: hide it. The hint
        // fades with the finger; a tap on it also opens.
        let drag = gtk::GestureDrag::builder().propagation_phase(gtk::PropagationPhase::Capture).build();
        let w = Rc::downgrade(&g);
        drag.connect_drag_update(move |_, dx, dy| {
            let Some(g) = w.upgrade() else { return };
            if !g.ctx.lock_mode || dy.abs() < dx.abs() {
                return;
            }
            if !g.pad_open.get() {
                g.hint.set_opacity((1.0 + dy / 90.0).clamp(0.0, 1.0));
                if dy < -90.0 {
                    g.show_pad(true);
                }
            } else if dy > 180.0 {
                g.show_pad(false);
            }
        });
        let w = Rc::downgrade(&g);
        drag.connect_drag_end(move |_, _, _| {
            if let Some(g) = w.upgrade().filter(|g| !g.pad_open.get()) {
                g.hint.set_opacity(1.0);
            }
        });
        g.layers.add_controller(drag);
        let tap = gtk::GestureClick::new();
        let w = Rc::downgrade(&g);
        tap.connect_released(move |_, _, _, _| if let Some(g) = w.upgrade() { g.show_pad(true) });
        g.hint.add_controller(tap);

        let w = Rc::downgrade(&g);
        g.eye.connect_clicked(move |_| if let Some(g) = w.upgrade() { g.toggle_reveal() });
        let w = Rc::downgrade(&g);
        g.link.connect_clicked(move |_| {
            let action = w.upgrade().and_then(|g| g.link_action.borrow().clone());
            if let Some(a) = action {
                a();
            }
        });

        g.tick();
        g.clock.play(true);
        if g.ctx.lock_mode {
            g.logos.restart();
        }
        if let Some(s) = &g.scene {
            s.restart();
        }
        let w = Rc::downgrade(&g);
        glib::timeout_add_seconds_local(1, move || match w.upgrade() {
            Some(g) => { g.tick(); glib::ControlFlow::Continue }
            None => glib::ControlFlow::Break,
        });
        g.update_status();
        let w = Rc::downgrade(&g);
        glib::timeout_add_seconds_local(5, move || match w.upgrade() {
            Some(g) => { g.update_status(); glib::ControlFlow::Continue }
            None => glib::ControlFlow::Break,
        });

        if g.ctx.lock_mode {
            g.start_unlock(None);
        } else if std::env::var("NX769J_GREETER_TEST").as_deref() == Ok("sim") {
            // Test mode, outside greetd only: the SIM screen without a modem.
            g.sim_screen(modem::State { lock: modem::LOCK_SIM_PIN, retries: Some(3), sim: "/".into() }, None);
        } else {
            g.start_sim();
        }
        g
    }

    /// A callback that calls `f` on this screen while it exists.
    fn act(self: &Rc<Self>, f: impl Fn(&Rc<Self>) + 'static) -> Action {
        let w = Rc::downgrade(self);
        Rc::new(move || if let Some(g) = w.upgrade() { f(&g) })
    }

    fn typer(self: &Rc<Self>) -> Rc<dyn Fn(&str)> {
        let w = Rc::downgrade(self);
        Rc::new(move |c: &str| if let Some(g) = w.upgrade() { g.type_char(c) })
    }

    // common ---------------------------------------------------------------------
    fn tick(self: &Rc<Self>) {
        if let Ok(now) = glib::DateTime::now_local() {
            if let Ok(t) = now.format("%H:%M") {
                self.clock.set(&t);
                let old = self.minute.replace(t.to_string());
                if !old.is_empty() && old != t.as_str() {
                    self.clock.play(true);
                } else if glib::random_int_range(0, 9) == 0 {
                    self.clock.play(false); // a flicker now and then
                }
            }
            if let Ok(d) = now.format("%A, %-d de %B") {
                self.date.set_text(&d);
            }
        }
        if let Some(s) = &self.scene {
            s.tick();
        }
        // The keypad, untouched for 30 s with nothing typed, goes away.
        if self.ctx.lock_mode && self.pad_open.get() && !self.busy.get() && self.secret.borrow().is_empty()
            && self.last_touch.get().elapsed() > Duration::from_secs(30) {
            self.show_pad(false);
        }
        self.finger_on(); // if it is not
        // "HH:MM<TAB>title" while an alarm rings, empty or missing otherwise
        let ringing = fs::read_to_string(alarm_path("nx769j-alarm-ringing")).unwrap_or_default();
        match ringing.trim_end().split_once('\t') {
            Some((time, title)) => {
                self.alarm_time.set_text(time);
                self.alarm_title.set_text(title);
                self.alarm.set_visible(true);
            }
            None => self.alarm.set_visible(false),
        }
        // "app<TAB>who[<TAB>reject]" while a call rings, empty or missing otherwise
        let call = fs::read_to_string(alarm_path("nx769j-call-ringing")).unwrap_or_default();
        match call.trim_end().split_once('\t') {
            Some((app, who)) => {
                let (who, reject) = who.strip_suffix("\treject").map_or((who, false), |w| (w, true));
                self.call_reject.set_visible(reject);
                self.call_app.set_text(&match app {
                    "Teléfono" => "Llamada entrante".to_string(),
                    "" => "Llamada de una app".to_string(),
                    _ => format!("Llamada de {app}"),
                });
                self.call_who.set_text(who);
                self.call.set_visible(true);
            }
            None => {
                self.call.set_visible(false);
                self.call_hint.set_visible(false);
            }
        }
        // "who<TAB>since" during a modem call (0: not answered yet)
        let active = fs::read_to_string(alarm_path("nx769j-call-active")).unwrap_or_default();
        match active.trim_end().split_once('\t') {
            Some((who, since)) => {
                let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
                self.talk_time.set_text(&match since.parse::<u64>() {
                    Ok(t) if t > 0 => {
                        let s = now.saturating_sub(t);
                        format!("En llamada  {}:{:02}", s / 60, s % 60)
                    }
                    _ => "Llamando…".to_string(),
                });
                self.talk_who.set_text(who);
                self.talk.set_visible(true);
            }
            None => self.talk.set_visible(false),
        }
        self.make_room();
    }

    fn card(&self) -> bool {
        self.alarm.get_visible() || self.call.get_visible() || self.talk.get_visible()
    }

    /// The cards need the room of the logos and, with the keypad, also that
    /// of the time (faded out by then).
    fn make_room(self: &Rc<Self>) {
        let card = self.card();
        let own = self.scene.is_some();
        if let Some(s) = &self.scene {
            s.root.set_visible(!card);
        }
        self.logos.area.set_visible(self.ctx.lock_mode && !card && !own && self.logos_fit());
        let time = !(self.ctx.lock_mode && card && self.pad_open.get()) && (card || !own);
        self.clock.area.set_visible(time);
        self.date.set_visible(time);
        self.settle_depth();
    }

    /// The wallpaper has a subject: logo and date go over the clock, and the
    /// clock down to it.
    fn start_depth(self: &Rc<Self>, cut: depth::Cut) {
        let top = cut.top;
        let Some(layer) = depth::Layer::new(cut) else { return };
        let Some(root) = self.clock.area.parent().and_downcast::<gtk::Box>() else { return };
        let bar = root.first_child();
        root.reorder_child_after(&self.logos.area, bar.as_ref());
        root.reorder_child_after(&self.date, Some(&self.logos.area));
        root.reorder_child_after(&self.clock.area, Some(&self.date));
        self.date.set_halign(gtk::Align::Center);
        self.date.set_margin_end(0);
        self.logos.area.set_margin_top(0);
        self.clock.area.set_margin_top(0);
        self.clock.set_front(Some(layer));
        self.depth_top.set(Some(top));
        self.logos.area.set_visible(self.logos.area.get_visible() && self.logos_fit());
        self.depth_to.set(self.depth_wanted());
        self.place_depth(self.depth_wanted());
    }

    /// There is room for the logo above the clock (always, without depth).
    fn logos_fit(&self) -> bool {
        self.depth_top.get().is_none_or(|top| top >= 240)
    }

    /// With a card the clock goes to the top, whole.
    fn depth_wanted(&self) -> f64 {
        if self.card() { 0.0 } else { 1.0 }
    }

    /// The clock at `p` between the top (0) and its place in the picture (1).
    fn place_depth(&self, p: f64) {
        let Some(top) = self.depth_top.get() else { return };
        self.depth.set(p);
        self.clock.set_front_alpha(p);
        let height = |w: &gtk::Widget| if w.get_visible() { w.measure(gtk::Orientation::Vertical, -1).1 - w.margin_top() } else { -10 };
        let bar = self.clock.area.parent().and_then(|r| r.first_child());
        // what is above the clock, with the box's spacing (10)
        let above = bar.map_or(60, |b| height(&b)) + 10
            + height(self.logos.area.upcast_ref()) + 10 + height(self.date.upcast_ref()) + 10;
        let there = (top - above).max(0) as f64;
        let start = 10.0;
        let margin = (start + (there - start) * p).round() as i32;
        // the first one visible carries the margin
        let logos = self.logos.area.get_visible();
        self.logos.area.set_margin_top(if logos { margin } else { 0 });
        self.date.set_margin_top(if logos { 0 } else { margin });
    }

    /// Moves the clock to where it should be now, if it is not.
    fn settle_depth(self: &Rc<Self>) {
        let to = self.depth_wanted();
        if self.depth_top.get().is_none() || self.depth_to.replace(to) == to {
            return;
        }
        let (from, start) = (self.depth.get(), Instant::now());
        let w = Rc::downgrade(self);
        glib::timeout_add_local(Duration::from_millis(16), move || {
            let Some(g) = w.upgrade().filter(|g| g.depth_to.get() == to) else { return glib::ControlFlow::Break };
            let t = (start.elapsed().as_secs_f64() / DEPTH_MOVE.as_secs_f64()).min(1.0);
            g.place_depth(from + (to - from) * (1.0 - (1.0 - t).powi(3)));
            if t < 1.0 { glib::ControlFlow::Continue } else { glib::ControlFlow::Break }
        });
    }

    /// Refreshes the status line off the UI thread (D-Bus may block).
    fn update_status(self: &Rc<Self>) {
        if self.status_busy.replace(true) {
            return;
        }
        let w = Rc::downgrade(self);
        glib::spawn_future_local(async move {
            let st = gio::spawn_blocking(read_status).await.unwrap_or_default();
            if let Some(g) = w.upgrade() {
                g.show_status(&st);
                g.status_busy.set(false);
            }
        });
    }

    fn show_status(&self, st: &Status) {
        self.sb_wifi.area.set_visible(st.wifi_dbm.is_some());
        if let Some(d) = st.wifi_dbm {
            self.sb_wifi.set(icons::wifi_bars(d));
        }
        let c = st.cell.clone().unwrap_or_default();
        self.sb_operator.set_text(&c.operator);
        self.sb_cell.area.set_visible(st.cell.is_some());
        self.sb_cell.set(icons::cell_bars(&c));
        self.sb_tech.set_visible(!c.tech.is_empty());
        self.sb_tech.set_text(c.tech);
        self.sb_roaming.set_visible(c.roaming);
        self.sb_battery.area.set_visible(st.battery.is_some());
        let (level, charging) = st.battery.unwrap_or((0.0, false));
        self.sb_bolt.set_visible(charging);
        self.sb_battery.set(level);
    }

    /// Covered by the blurred copy, the animation waits.
    fn hold_live(&self, held: bool) {
        if let Some(l) = self.live.borrow().as_ref() {
            l.hold(held);
        }
    }

    /// Shows or hides the keypad (lock mode; at login it is always shown).
    /// Each time it opens the PIN keys are shuffled again; hiding drops
    /// what was typed.
    fn show_pad(self: &Rc<Self>, open: bool) {
        self.last_touch.set(Instant::now());
        if !self.ctx.lock_mode || self.pad_open.get() == open || self.busy.get() {
            return;
        }
        self.pad_open.set(open);
        self.hold_live(open);
        if open {
            self.finger_off(); // the keys are over the sensor
        } else {
            self.finger_on();
        }
        if self.ctx.pin_usable() {
            self.start_unlock(None);
        } else {
            self.take_secret();
            self.say("", false);
        }
        if open {
            self.layers.add_css_class("open");
            self.hint.set_opacity(0.0);
        } else {
            self.layers.remove_css_class("open");
            self.hint.set_opacity(1.0);
        }
        self.hint.set_can_target(!open);
        self.panel.set_can_target(open);
        self.panel.set_reveal_child(open);
        self.make_room();
    }

    /// Emergency call: to be set up (needs the call audio). Until then it
    /// says so, so nobody waits for a call that is not being made.
    fn emergency(self: &Rc<Self>) {
        const TEXT: &str = "Llamada de emergencia sin configurar: no se ha llamado";
        self.last_touch.set(Instant::now());
        if self.pad_open.get() {
            self.say(TEXT, true);
            return;
        }
        self.say_hint(TEXT);
    }

    /// A text in place of the hint for a while.
    fn say_hint(self: &Rc<Self>, text: &str) {
        self.hint_text.set_text(text);
        let n = self.hints.get().wrapping_add(1);
        self.hints.set(n);
        let w = Rc::downgrade(self);
        glib::timeout_add_local_once(Duration::from_secs(4), move || {
            if let Some(g) = w.upgrade().filter(|g| g.hints.get() == n) {
                g.hint_text.set_text(SWIPE_HINT);
            }
        });
    }

    // fingerprint ------------------------------------------------------------------
    /// Starts waiting for a finger, if it may be used now.
    fn finger_on(self: &Rc<Self>) {
        if !self.ctx.lock_mode || self.pad_open.get() || self.busy.get() || self.finger_locked.get()
            || self.finger_gone.get().is_some_and(|t| t.elapsed() < FINGER_RETRY)
            || self.finger.borrow().is_some() || self.ctx.pins.fails() >= PIN_MAX_FAILS {
            return;
        }
        let w = Rc::downgrade(self);
        // No service or no enrolled finger: just no mark.
        *self.finger.borrow_mut() = finger::Link::new(move |e| if let Some(g) = w.upgrade() { g.finger_event(e) }).ok();
    }

    /// The service is on its way back: looks for it often, for a while.
    fn finger_soon(self: &Rc<Self>) {
        if self.finger_looks.replace(FINGER_LOOKS) > 0 {
            return; // already looking
        }
        let w = Rc::downgrade(self);
        glib::timeout_add_local(FINGER_SOON, move || {
            let Some(g) = w.upgrade() else { return glib::ControlFlow::Break };
            g.finger_on();
            let left = if g.finger.borrow().is_some() { 0 } else { g.finger_looks.get() - 1 };
            g.finger_looks.set(left);
            if left == 0 { glib::ControlFlow::Break } else { glib::ControlFlow::Continue }
        });
    }

    fn finger_off(&self) {
        self.mark.hide();
        let link = self.finger.take();
        // Not here: this may run inside the link's own callback.
        glib::idle_add_local_once(move || drop(link));
    }

    fn finger_event(self: &Rc<Self>, e: finger::Event) {
        use finger::Event::*;
        if self.finger.borrow().is_none() {
            return; // what was left to read of one already over
        }
        match e {
            Ready(x, y, r) => self.mark.place(x, y, r),
            Down => {
                self.last_touch.set(Instant::now());
                let w = Rc::downgrade(self);
                self.mark.shine(move || {
                    if let Some(l) = w.upgrade().and_then(|g| g.finger.borrow().clone()) {
                        l.lit();
                    }
                });
            }
            Dark => self.mark.dark(),
            Match => {
                self.finger_off();
                if !self.busy.get() {
                    self.leave();
                }
            }
            NoMatch => self.say_hint("Huella no reconocida"),
            Bad => self.say_hint("Apoya la yema entera sobre la marca"),
            Locked => {
                self.finger_locked.set(true);
                self.finger_off();
                self.say_hint("Demasiados intentos: usa el PIN");
            }
            Closed => {
                self.finger_off();
                self.finger_soon();
            }
            Gone => {
                self.finger_gone.set(Some(Instant::now())); // tick() tries again later
                self.finger_off();
            }
        }
    }

    /// Finger, PIN or password accepted: the lock screen blurs, the session
    /// comes out of the blur, then unlocks. The clock decides when, not the frames drawn, so it
    /// always unlocks on time.
    fn leave(self: &Rc<Self>) {
        if !self.ctx.lock_mode {
            self.ctx.finish();
            return;
        }
        self.busy.set(true); // no more typing
        if self.ctx.lock.borrow().is_some() {
            island_leaving();
            show_session_below(true);
        }
        self.hold_live(true);
        self.layers.add_css_class("leaving");
        // hyprctl has this long to show the session below
        let (g, start) = (self.clone(), Instant::now() + BLUR);
        glib::timeout_add_local(Duration::from_millis(16), move || {
            let p = start.elapsed().as_secs_f64() / FADE.as_secs_f64();
            if p >= 1.0 {
                g.win.set_opacity(0.0);
                g.ctx.finish();
                return glib::ControlFlow::Break;
            }
            g.win.set_opacity((1.0 - p) * (1.0 - p) * (1.0 + 2.0 * p)); // smooth at both ends
            glib::ControlFlow::Continue
        });
    }

    /// The eye that shows what is typed: only for the password.
    fn show_eye(&self, on: bool) {
        self.eye.set_visible(on);
        if !on && self.reveal.get() {
            self.toggle_reveal();
        }
    }

    fn screen(&self, title: &str, subtitle: &str, keys: &impl IsA<gtk::Widget>, link: Option<(&str, Action)>) {
        self.secret.borrow_mut().clear();
        self.update_dots();
        self.title.set_text(title);
        self.say(subtitle, false);
        if let Some(c) = self.keys.first_child() {
            self.keys.remove(&c);
        }
        keys.set_hexpand(true);
        self.keys.append(keys);
        if self.ctx.lock_mode {
            self.panel.set_margin_bottom(if keys.has_css_class("pad") { PIN_BOTTOM } else { KEYBOARD_BOTTOM });
        }
        self.link.set_visible(link.is_some());
        if let Some((label, action)) = link {
            self.link.set_label(label);
            *self.link_action.borrow_mut() = Some(action);
        }
    }

    fn say(&self, text: &str, error: bool) {
        self.subtitle.set_text(text);
        if error {
            self.subtitle.add_css_class("error");
        } else {
            self.subtitle.remove_css_class("error");
        }
    }

    fn update_dots(&self) {
        self.typed.set(self.typed.get().wrapping_add(1));
        let s = self.secret.borrow();
        let shown = if self.reveal.get() { s.clone() } else { "●".repeat(s.chars().count()) };
        self.dots.set_text(if shown.is_empty() { " " } else { &shown });
    }

    fn toggle_reveal(&self) {
        self.reveal.set(!self.reveal.get());
        self.eye.set_label(if self.reveal.get() { "visibility_off" } else { "visibility" });
        self.update_dots();
    }

    fn type_char(&self, c: &str) {
        self.last_touch.set(Instant::now());
        if !self.busy.get() && self.secret.borrow().chars().count() < 64 {
            self.secret.borrow_mut().push_str(c);
            self.update_dots();
        }
    }

    fn back(&self) {
        self.last_touch.set(Instant::now());
        if !self.busy.get() {
            self.secret.borrow_mut().pop();
            self.update_dots();
        }
    }

    /// Takes what was typed and clears it from the screen.
    fn take_secret(&self) -> String {
        let s = self.secret.take();
        self.update_dots();
        s
    }

    /// Runs job() in a thread, then done(result) in the UI.
    fn work<T: Send + 'static>(self: &Rc<Self>, job: impl FnOnce() -> T + Send + 'static,
                               done: impl FnOnce(&Rc<Self>, T) + 'static) {
        self.busy.set(true);
        let w = Rc::downgrade(self);
        glib::spawn_future_local(async move {
            let r = gio::spawn_blocking(job).await;
            let Some(g) = w.upgrade() else { return };
            g.busy.set(false);
            match r {
                Ok(v) => done(&g, v),
                Err(_) => g.say("Error interno", true),
            }
        });
    }

    // SIM PIN ----------------------------------------------------------------------
    fn start_sim(self: &Rc<Self>) {
        self.screen(SEARCHING, "", &gtk::Box::default(),
                    Some(("Omitir", self.act(|g| g.start_password()))));
        self.poll_sim(Instant::now());
    }

    /// Still on the modem screen? ("Omitir" leaves it: then a late answer
    /// must not change the screen nor drop what was typed.)
    fn searching(&self) -> bool {
        self.title.text() == SEARCHING
    }

    fn poll_sim(self: &Rc<Self>, started: Instant) {
        // Not `work`: no busy flag, typing after "Omitir" keeps working.
        let w = Rc::downgrade(self);
        glib::spawn_future_local(async move {
            let st = gio::spawn_blocking(modem::state).await.ok().flatten();
            let Some(g) = w.upgrade() else { return };
            if !g.searching() {
                return;
            }
            match st {
                Some(st) if st.sim_locked() => g.sim_screen(st, None),
                Some(st) if st.lock != 0 => g.start_password(),
                _ if started.elapsed() > MODEM_WAIT => g.start_password(),
                _ => {
                    let w = Rc::downgrade(&g);
                    glib::timeout_add_local_once(Duration::from_secs(1), move || {
                        if let Some(g) = w.upgrade().filter(|g| g.searching()) {
                            g.poll_sim(started);
                        }
                    });
                }
            }
        });
    }

    fn sim_screen(self: &Rc<Self>, st: modem::State, error: Option<&str>) {
        *self.sim_path.borrow_mut() = st.sim.clone();
        if st.lock == modem::LOCK_SIM_PUK {
            self.screen("SIM bloqueada (PUK)", "Desbloquéala con el PUK desde otro dispositivo.",
                        &gtk::Box::default(), Some(("Continuar", self.act(|g| g.start_password()))));
            return;
        }
        let left = st.retries.filter(|&r| r > 0).map(|r| format!("Quedan {r} intentos")).unwrap_or_default();
        let pad = num_pad(self.typer(), self.act(|g| g.back()), Some(self.act(|g| g.send_pin())), false);
        self.show_eye(false);
        self.screen("PIN de la SIM", error.unwrap_or(&left), &pad,
                    Some(("Omitir", self.act(|g| g.start_password()))));
        if let Some(e) = error {
            self.say(&format!("{e}. {left}"), true);
        }
    }

    fn send_pin(self: &Rc<Self>) {
        let n = self.secret.borrow().chars().count();
        if self.busy.get() || !(4..=8).contains(&n) {
            return;
        }
        let pin = self.take_secret();
        self.say("Comprobando…", false);
        let sim = self.sim_path.borrow().clone();
        self.work(move || {
            let sent = modem::send_pin(&sim, &pin);
            if sent.is_ok() {
                std::thread::sleep(Duration::from_secs(1));
            }
            match modem::state() {
                Some(st) if st.sim_locked() => SimResult::Wrong(st),
                _ => SimResult::Done,
            }
        }, |g, r| match r {
            SimResult::Wrong(st) => g.sim_screen(st, Some("PIN incorrecto")),
            SimResult::Done => g.start_password(),
        });
    }

    // lock PIN ---------------------------------------------------------------------
    fn start_unlock(self: &Rc<Self>, error: Option<&str>) {
        if !self.ctx.pin_usable() {
            self.start_password();
            if let Some(e) = error {
                self.say(e, true);
            }
            return;
        }
        let w = Rc::downgrade(self);
        let on_key = Rc::new(move |c: &str| if let Some(g) = w.upgrade() { g.type_pin(c) });
        let pad = num_pad(on_key, self.act(|g| g.back()), None, true);
        self.show_eye(false);
        self.screen("Introduce el PIN", "", &pad, Some(("Usar contraseña", self.act(|g| g.start_password()))));
        if let Some(e) = error {
            self.say(e, true);
        }
    }

    /// A digit of the lock PIN. There is no OK key: the PIN is checked when
    /// it has all its digits, or after a pause if the length is not known.
    fn type_pin(self: &Rc<Self>, c: &str) {
        if self.busy.get() {
            return;
        }
        if self.secret.borrow().is_empty() {
            self.say("", false); // the last error
        }
        self.type_char(c);
        let n = self.secret.borrow().chars().count();
        match self.ctx.pins.pin_len() {
            Some(len) if n >= len => self.check_pin(),
            Some(_) => {}
            None if n >= 8 => self.check_pin(),
            None if n >= 4 => {
                let (w, typed) = (Rc::downgrade(self), self.typed.get());
                glib::timeout_add_local_once(PIN_PAUSE, move || {
                    if let Some(g) = w.upgrade().filter(|g| g.typed.get() == typed) {
                        g.check_pin();
                    }
                });
            }
            None => {}
        }
    }

    fn check_pin(self: &Rc<Self>) {
        if self.busy.get() || self.secret.borrow().is_empty() {
            return;
        }
        // the dots stay while it is checked; a wrong PIN starts over
        let pin = self.secret.borrow().clone();
        let pins = self.ctx.pins.clone();
        self.work(move || pins.check(&pin), |g, r| match r {
            Ok(()) => {
                finger::reset();
                g.leave();
            }
            Err(e) => g.start_unlock(Some(&e)),
        });
    }

    // password -----------------------------------------------------------------------
    fn start_password(self: &Rc<Self>) {
        let kbd = Keyboard::new(self.typer(), self.act(|g| g.back()), self.act(|g| g.login()));
        self.show_eye(true);
        let title = format!("Contraseña de {}", self.ctx.user);
        let link = self.ctx.pin_usable().then(|| ("Usar PIN", self.act(|g| g.start_unlock(None))));
        self.screen(&title, "", &kbd.root, link);
        // The keyboard lives as long as its widgets.
        unsafe { kbd.root.set_data("nx769j-keyboard", kbd.clone()) };
    }

    fn login(self: &Rc<Self>) {
        if self.busy.get() || self.secret.borrow().is_empty() {
            return;
        }
        let password = self.take_secret();
        self.say("Comprobando…", false);
        let user = self.ctx.user.clone();
        let done = |g: &Rc<Self>, r: Result<(), String>| match r {
            Ok(()) => {
                if g.ctx.lock_mode {
                    g.ctx.pins.set_fails(0); // the password unblocks the PIN
                    finger::reset();
                }
                g.leave();
            }
            Err(e) => g.say(&e, true),
        };
        if self.ctx.lock_mode {
            self.work(move || match pam::check(PAM_SERVICE, &user, &password) {
                Ok(()) => Ok(()),
                Err(e) if e.code == pam::PAM_AUTH_ERR || e.reason.is_empty() => Err("Contraseña incorrecta".into()),
                Err(e) => Err(e.reason),
            }, done);
        } else {
            let cmd = self.ctx.session_cmd.clone();
            self.work(move || greetd::login(&user, &password, &cmd), done);
        }
    }

    /// The screen turned on: the clock forms again, the keypad hides, what
    /// stray touches typed is dropped, and the PIN pad comes back if a PIN
    /// is set (it may have been set after this lock started, or the
    /// password screen was left open).
    fn clear(self: &Rc<Self>) {
        self.clock.play(true);
        if self.ctx.lock_mode {
            self.logos.restart();
        }
        if let Some(s) = &self.scene {
            s.restart();
        }
        if self.busy.get() {
            return;
        }
        if self.ctx.lock_mode && self.pad_open.get() {
            self.show_pad(false);
            return;
        }
        if self.ctx.lock_mode && self.ctx.pin_usable() {
            self.start_unlock(None);
            return;
        }
        self.take_secret();
        self.say("", false);
    }
}

// --- application -----------------------------------------------------------------

fn activate(app: &gtk::Application, lock_mode: bool, preview: bool) {
    let Some(display) = gdk::Display::default() else {
        eprintln!("nx769j-greeter: no display");
        app.quit();
        return;
    };
    let css = gtk::CssProvider::new();
    if lock_mode && neo_theme() {
        DARK_INK.store(true, std::sync::atomic::Ordering::Relaxed);
        css.load_from_string(&format!("{CSS}{CSS_NEO}"));
    } else {
        css.load_from_string(CSS);
    }
    // Over the user's ~/.config/gtk-4.0/gtk.css: its "button" rules (radius,
    // height) made the round keys rectangles.
    gtk::style_context_add_provider_for_display(&display, &css, gtk::STYLE_PROVIDER_PRIORITY_USER + 1);

    // The phone has one user: the first regular account (uid 1000), whatever its name.
    let user = if lock_mode {
        std::env::var("USER").ok().filter(|u| !u.is_empty()).or_else(pam::current_user)
    } else {
        std::env::var("NX769J_GREETER_USER").ok().filter(|u| !u.is_empty()).or_else(|| pam::user_name(1000))
    }.unwrap_or_default();
    let session_cmd = std::env::var("NX769J_GREETER_CMD").unwrap_or_else(|_| "start-hyprland".into())
        .split_whitespace().map(String::from).collect();
    let ctx = Rc::new(Ctx {
        lock_mode, user, session_cmd, pins: PinStore::new(), app: app.clone(), lock: RefCell::new(None),
    });

    if !lock_mode || preview {
        let g = Greeter::new(ctx);
        g.win.fullscreen();
        g.win.present();
        // Keep the screen alive with its window.
        unsafe { g.win.set_data("nx769j-greeter", g.clone()) };
        return;
    }

    if !gtk4_session_lock::is_supported() {
        println!("nx769j-lock: no ext-session-lock in this compositor");
        app.quit();
        return;
    }
    std::mem::forget(app.hold()); // the lock windows come later
    show_session_below(false); // in case the last one died while fading
    let lock = SessionLock::new();
    let a = app.clone();
    lock.connect_failed(move |_| {
        eprintln!("nx769j-lock: the compositor refused the lock");
        a.quit();
    });
    let a = app.clone();
    lock.connect_unlocked(move |_| {
        show_session_below(false);
        a.quit();
    });
    if !lock.lock() {
        eprintln!("nx769j-lock: lock() failed");
        app.quit();
        return;
    }
    *ctx.lock.borrow_mut() = Some(lock.clone());

    let monitors = display.monitors();
    let mut screens = Vec::new();
    for i in 0..monitors.n_items() {
        let Some(m) = monitors.item(i).and_downcast::<gdk::Monitor>() else { continue };
        let g = Greeter::new(ctx.clone());
        lock.assign_window_to_monitor(&g.win, &m);
        screens.push(g);
    }
    glib_unix::unix_signal_add_local(libc::SIGUSR1, move || {
        for g in &screens {
            g.clear();
        }
        glib::ControlFlow::Continue
    });
}

fn main() -> glib::ExitCode {
    let arg = |name: &str| std::env::args().skip(1).any(|a| a == name);
    let preview = arg("--preview") && !arg("--lock");
    let lock_mode = arg("--lock") || preview;
    // Started by mistake inside a session, the login screen would cover it
    // and could never log in: only greetd may start it.
    if !lock_mode && std::env::var_os("GREETD_SOCK").is_none() {
        eprintln!("nx769j-greeter: the login screen is started by greetd (--preview: look at the lock screen)");
        return glib::ExitCode::FAILURE;
    }
    let app = gtk::Application::builder()
        .application_id(if preview { "org.nx769j.LockPreview" } else if lock_mode { "org.nx769j.Lock" } else { "org.nx769j.Greeter" })
        .flags(if lock_mode { gio::ApplicationFlags::empty() } else { gio::ApplicationFlags::NON_UNIQUE })
        .build();
    app.connect_activate(move |app| activate(app, lock_mode, preview));
    app.run_with_args::<&str>(&[])
}
