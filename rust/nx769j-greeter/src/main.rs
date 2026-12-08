//! Touch login and lock screen for the RedMagic 9S Pro.
//!
//! Login (default): run by greetd inside cage.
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
//! only the password works, until it is used once. Otherwise the same
//! password screen, shown through the ext-session-lock protocol
//! (gtk4-session-lock): if this program dies, the session stays locked.
//! The password is checked with PAM (service nx769j-lock). SIGUSR1 clears
//! what was typed, sent when the screen turns on, since the touchscreen
//! stays live while it is off. Needs LD_PRELOAD=libgtk4-layer-shell.so
//! (see nx769j-lock).

mod greetd;
mod modem;

use gtk::prelude::*;
use gtk::{gdk, gio, glib};
use gtk4_session_lock::Instance as SessionLock;
use nx769j_auth::{PAM_SERVICE, PinStore, pam};
use std::cell::{Cell, RefCell};
use std::fs;
use std::rc::Rc;
use std::time::{Duration, Instant};

const MODEM_WAIT: Duration = Duration::from_secs(25);
const SEARCHING: &str = "Buscando el módem…";
const BATTERY: &str = "/sys/class/power_supply/qcom-battmgr-bat";

const CSS: &str = r#"
window { background: #0d0f14; color: #e8eaf0; }
.clock { font-size: 64px; font-weight: 300; }
.date { font-size: 17px; color: #9aa0b0; }
.status { font-size: 15px; color: #9aa0b0; }
.title { font-size: 21px; font-weight: 600; }
.subtitle { font-size: 15px; color: #9aa0b0; }
.subtitle.error { color: #ff7b72; }
.secret { font-size: 30px; letter-spacing: 6px; min-height: 44px; }
.pad button { font-size: 30px; min-width: 96px; min-height: 76px;
  border-radius: 38px; background: #1b1f29; color: #e8eaf0;
  border: none; box-shadow: none; }
.pad button:active { background: #2d3445; }
.pad button.action { background: #2f6fde; }
.pad button.action:active { background: #3d7ff0; }
.pad button.quiet { background: transparent; font-size: 22px; }
.kbd button { font-size: 26px; min-height: 66px; min-width: 0;
  padding: 0; border-radius: 10px; background: #1b1f29; color: #e8eaf0;
  border: none; box-shadow: none; }
.kbd button:active { background: #2d3445; }
.kbd button.mod { background: #262b38; font-size: 19px; }
.kbd button.mod.on { background: #3a4153; }
.kbd button.action { background: #2f6fde; }
.eye { background: transparent; border: none; box-shadow: none;
  font-family: "Material Symbols Rounded"; font-size: 26px; color: #9aa0b0;
  min-width: 48px; min-height: 44px; }
.link { background: transparent; border: none; box-shadow: none;
  color: #8ab4ff; font-size: 16px; }
.alarm { background: #12211c; border-radius: 24px; padding: 14px; }
.alarm label.alarm-time { font-size: 34px; font-weight: 300; color: #00ffb7; }
.alarm label.alarm-title { font-size: 17px; }
.alarm button { font-size: 17px; font-weight: 600; min-height: 52px; border-radius: 26px;
  background: #242827; color: #e8eaf0; border: none; box-shadow: none; }
.alarm button.stop { background: #00ffb7; color: #000000; }
"#;

type Action = Rc<dyn Fn()>;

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
/// or someone watching do not give the PIN away.
fn num_pad(on_key: Rc<dyn Fn(&str)>, on_back: Action, on_ok: Action, shuffle: bool) -> gtk::Grid {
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
    g.attach(&button("⌫", on_back, &["quiet"]), 0, 3, 1, 1);
    g.attach(&button(&keys[9], key(&keys[9]), &[]), 1, 3, 1, 1);
    g.attach(&button("✓", on_ok, &["action"]), 2, 3, 1, 1);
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

/// Battery · operator, technology and signal · Wi-Fi.
fn status_text() -> String {
    let mut parts = Vec::new();
    let cap = read(&format!("{BATTERY}/capacity"));
    if !cap.is_empty() {
        let charging = matches!(read(&format!("{BATTERY}/status")).as_str(), "Charging" | "Full");
        parts.push(format!("{}{cap} %", if charging { "⚡" } else { "" }));
    }
    if let Ok(r) = modem::radio() {
        parts.push(r);
    }
    if read("/sys/class/net/wlan0/operstate") == "up" {
        parts.push("Wi-Fi".into());
    }
    parts.retain(|p| !p.is_empty());
    parts.join("   ·   ")
}

// --- the screen ------------------------------------------------------------------

enum SimResult {
    Wrong(modem::State),
    Done,
}

struct Greeter {
    ctx: Rc<Ctx>,
    win: gtk::ApplicationWindow,
    clock: gtk::Label,
    date: gtk::Label,
    status: gtk::Label,
    alarm: gtk::Box,
    alarm_time: gtk::Label,
    alarm_title: gtk::Label,
    title: gtk::Label,
    subtitle: gtk::Label,
    dots: gtk::Label,
    eye: gtk::Button,
    keys: gtk::Box,
    link: gtk::Button,
    link_action: RefCell<Option<Action>>,
    secret: RefCell<String>,
    busy: Cell<bool>,
    reveal: Cell<bool>,
    status_busy: Cell<bool>,
    sim_path: RefCell<String>,
}

impl Greeter {
    fn new(ctx: Rc<Ctx>) -> Rc<Self> {
        let win = gtk::ApplicationWindow::builder().application(&ctx.app).title("nx769j-greeter").build();
        let root = gtk::Box::builder().orientation(gtk::Orientation::Vertical).spacing(10)
            .margin_top(70).margin_bottom(24).margin_start(6).margin_end(6).build();
        win.set_child(Some(&root));
        let label = |class: &str| gtk::Label::builder().css_classes([class]).build();
        let wrapped = |class: &str| gtk::Label::builder().css_classes([class]).wrap(true)
            .justify(gtk::Justification::Center).build();
        let (clock, date, status) = (label("clock"), label("date"), label("status"));
        root.append(&clock);
        root.append(&date);
        root.append(&status);

        // A calendar alarm ringing (the phone shell's Events.qml): its time,
        // title and the shell's two buttons, so it can be stopped locked.
        let alarm = gtk::Box::builder().orientation(gtk::Orientation::Vertical).spacing(6)
            .css_classes(["alarm"]).margin_top(18).margin_start(18).margin_end(18).visible(false).build();
        let (alarm_time, alarm_title) = (label("alarm-time"), wrapped("alarm-title"));
        alarm.append(&alarm_time);
        alarm.append(&alarm_title);
        let alarm_buttons = gtk::Box::builder().spacing(10).homogeneous(true).margin_top(8).build();
        for (text, cmd, class) in [("Posponer 5 min", "snooze", "snooze"), ("Detener", "stop", "stop")] {
            alarm_buttons.append(&button(text, Rc::new(move || alarm_command(cmd)), &[class]));
        }
        alarm.append(&alarm_buttons);
        root.append(&alarm);
        root.append(&gtk::Box::builder().vexpand(true).build());

        let (title, subtitle) = (wrapped("title"), wrapped("subtitle"));
        let dots = gtk::Label::builder().css_classes(["secret"]).hexpand(true).build();
        let eye = gtk::Button::builder().label("visibility").css_classes(["eye"]).build();
        let dots_row = gtk::CenterBox::new();
        dots_row.set_center_widget(Some(&dots));
        dots_row.set_end_widget(Some(&eye));
        root.append(&title);
        root.append(&subtitle);
        root.append(&dots_row);
        let keys = gtk::Box::builder().margin_top(18).halign(gtk::Align::Fill).build();
        root.append(&keys);
        let link = gtk::Button::builder().css_classes(["link"]).margin_top(8).build();
        root.append(&link);

        let g = Rc::new(Greeter {
            ctx, win, clock, date, status, alarm, alarm_time, alarm_title, title, subtitle, dots, eye, keys, link,
            link_action: RefCell::new(None),
            secret: RefCell::default(),
            busy: Cell::new(false),
            reveal: Cell::new(false),
            status_busy: Cell::new(false),
            sim_path: RefCell::new("/".into()),
        });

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
    fn tick(&self) {
        if let Ok(now) = glib::DateTime::now_local() {
            if let Ok(t) = now.format("%H:%M") {
                self.clock.set_text(&t);
            }
            if let Ok(d) = now.format("%A, %-d de %B") {
                self.date.set_text(&d);
            }
        }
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
    }

    /// Refreshes the status line off the UI thread (D-Bus may block).
    fn update_status(self: &Rc<Self>) {
        if self.status_busy.replace(true) {
            return;
        }
        let w = Rc::downgrade(self);
        glib::spawn_future_local(async move {
            let text = gio::spawn_blocking(status_text).await.unwrap_or_default();
            if let Some(g) = w.upgrade() {
                g.status.set_text(&text);
                g.status_busy.set(false);
            }
        });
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
        if !self.busy.get() && self.secret.borrow().chars().count() < 64 {
            self.secret.borrow_mut().push_str(c);
            self.update_dots();
        }
    }

    fn back(&self) {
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
        let pad = num_pad(self.typer(), self.act(|g| g.back()), self.act(|g| g.send_pin()), false);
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
        let pad = num_pad(self.typer(), self.act(|g| g.back()), self.act(|g| g.check_pin()), true);
        self.screen("Introduce el PIN", "", &pad, Some(("Usar contraseña", self.act(|g| g.start_password()))));
        if let Some(e) = error {
            self.say(e, true);
        }
    }

    fn check_pin(self: &Rc<Self>) {
        if self.busy.get() || self.secret.borrow().is_empty() {
            return;
        }
        let pin = self.take_secret();
        self.say("Comprobando…", false);
        let pins = self.ctx.pins.clone();
        self.work(move || pins.check(&pin), |g, r| match r {
            Ok(()) => g.ctx.finish(),
            Err(e) => g.start_unlock(Some(&e)),
        });
    }

    // password -----------------------------------------------------------------------
    fn start_password(self: &Rc<Self>) {
        let kbd = Keyboard::new(self.typer(), self.act(|g| g.back()), self.act(|g| g.login()));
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
                }
                g.ctx.finish();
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

    /// The screen turned on: drop what stray touches typed, and show the
    /// PIN pad again if a PIN is set (it may have been set after this lock
    /// started, or the password screen was left open).
    fn clear(self: &Rc<Self>) {
        if self.busy.get() {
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

fn activate(app: &gtk::Application, lock_mode: bool) {
    let Some(display) = gdk::Display::default() else {
        eprintln!("nx769j-greeter: no display");
        app.quit();
        return;
    };
    let css = gtk::CssProvider::new();
    css.load_from_string(CSS);
    gtk::style_context_add_provider_for_display(&display, &css, gtk::STYLE_PROVIDER_PRIORITY_APPLICATION);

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

    if !lock_mode {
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
    let lock = SessionLock::new();
    let a = app.clone();
    lock.connect_failed(move |_| {
        eprintln!("nx769j-lock: the compositor refused the lock");
        a.quit();
    });
    let a = app.clone();
    lock.connect_unlocked(move |_| a.quit());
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
    let lock_mode = std::env::args().skip(1).any(|a| a == "--lock");
    let app = gtk::Application::builder()
        .application_id(if lock_mode { "org.nx769j.Lock" } else { "org.nx769j.Greeter" })
        .flags(if lock_mode { gio::ApplicationFlags::empty() } else { gio::ApplicationFlags::NON_UNIQUE })
        .build();
    app.connect_activate(move |app| activate(app, lock_mode));
    app.run_with_args::<&str>(&[])
}
