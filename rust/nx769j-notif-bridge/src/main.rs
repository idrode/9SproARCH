//! nx769j-notif-bridge: shows the notifications of the Android apps
//! (Droidloom cell) as freedesktop notifications, so the phone shell
//! (Quickshell's NotificationServer) handles them like any Linux app's,
//! and sends their actions back to Android.
//!
//! - Android side, read with adb: the `events` log buffer announces every
//!   post (`notification_enqueue`) and removal (`notification_canceled`,
//!   `notification_cancel_all`); title and text come from
//!   `dumpsys notification --noredact` for that key.
//! - Linux side, with gdbus: `Notify` / `CloseNotification` on
//!   org.freedesktop.Notifications, and `gdbus monitor` for `ActionInvoked`.
//! - Actions: "default" opens the app (its Droidloom launcher's Exec);
//!   "answer" (calls) opens the app's call screen (Telegram: LaunchActivity
//!   with action "voip", what its full-screen intent opens).
//! - A call (category=call) gets the hint category=call.incoming and
//!   urgency critical: the shell rings and shows its call screen.
//!
//! Usage: nx769j-notif-bridge            (the daemon; a user service)
//!        nx769j-notif-bridge open PKG   (open an Android app, for tests)

use std::collections::HashMap;
use std::io::{BufRead, BufReader};
use std::process::{Command, Stdio};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

const DEFAULT_SERIAL: &str = "10.177.0.2:5555";

#[derive(Clone, Debug)]
struct Shown {
    pkg: String,
    call: bool,
}

#[derive(Default)]
struct State {
    by_key: HashMap<String, u32>, // "pkg|id|tag" -> freedesktop id
    by_id: HashMap<u32, Shown>,
}

type Shared = Arc<Mutex<State>>;

fn serial() -> String {
    std::env::var("NX769J_ADB").unwrap_or_else(|_| DEFAULT_SERIAL.to_string())
}

fn log(msg: &str) {
    eprintln!("nx769j-notif-bridge: {msg}");
}

fn now() -> f64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs_f64()).unwrap_or(0.0)
}

fn adb_shell(args: &[&str]) -> Option<String> {
    let s = serial();
    let mut cmd = Command::new("adb");
    cmd.args(["-s", &s, "shell"]).args(args);
    let out = cmd.stderr(Stdio::null()).output().ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

// ── the Android app's launcher (Droidloom writes one .desktop per app) ──

struct App {
    name: String,
    icon: String,
    entry: String,     // desktop file name without .desktop
    exec: Vec<String>, // Exec= split, field codes dropped
}

fn find_app(pkg: &str) -> Option<App> {
    let home = std::env::var("HOME").ok()?;
    let dir = format!("{home}/.local/share/applications");
    for e in std::fs::read_dir(&dir).ok()?.flatten() {
        let file = e.file_name().to_string_lossy().into_owned();
        if !file.starts_with("droidloom-") || !file.ends_with(".desktop") {
            continue;
        }
        let Ok(text) = std::fs::read_to_string(e.path()) else { continue };
        let get = |k: &str| {
            text.lines()
                .find_map(|l| l.strip_prefix(k))
                .map(|v| v.trim().to_string())
                .unwrap_or_default()
        };
        let exec = get("Exec=");
        let words: Vec<String> = exec.split_whitespace().map(str::to_string).collect();
        // droidloomctl launch <pkg> ...
        if words.iter().position(|w| w == "launch").and_then(|i| words.get(i + 1)).map(String::as_str) != Some(pkg) {
            continue;
        }
        return Some(App {
            name: get("Name="),
            icon: get("Icon="),
            entry: file.trim_end_matches(".desktop").to_string(),
            exec: words.into_iter().filter(|w| !w.starts_with('%')).collect(),
        });
    }
    None
}

fn open_app(pkg: &str) {
    match find_app(pkg) {
        Some(app) if !app.exec.is_empty() => {
            let _ = Command::new(&app.exec[0]).args(&app.exec[1..]).stdout(Stdio::null()).stderr(Stdio::null()).spawn();
        }
        _ => {
            let _ = Command::new("droidloomctl").args(["launch", pkg]).stdout(Stdio::null()).stderr(Stdio::null()).spawn();
        }
    }
}

fn answer_call(pkg: &str) {
    if pkg.starts_with("org.telegram.messenger") {
        // what Telegram's incoming call full-screen intent opens
        let comp = format!("{pkg}/org.telegram.ui.LaunchActivity");
        if adb_shell(&["am", "start", "-n", &comp, "-a", "voip"]).is_some() {
            // Droidloom resizes the new window right after it appears, Android
            // relaunches the activity for the new size and Telegram loses the
            // call screen it had just added (WindowLeaked). Once the window
            // has settled, the same intent reaches the running activity
            // (singleTask, onNewIntent) and the call screen stays.
            thread::sleep(Duration::from_millis(2500));
            let _ = adb_shell(&["am", "start", "-n", &comp, "-a", "voip"]);
            return;
        }
    }
    open_app(pkg);
}

// ── parsing the Android side ────────────────────────────────────────────

/// "pkg|id|tag" with the tag as dumpsys writes it ("null" for none).
fn norm_key(pkg: &str, id: &str, tag: &str) -> String {
    let tag = if tag == "NULL" { "null" } else { tag };
    format!("{pkg}|{id}|{tag}")
}

struct Enqueue {
    uid: String,
    pkg: String,
    id: String,
    tag: String,
    flags: String,
    category: String,
}

/// `notification_enqueue: [uid,pid,pkg,id,tag,userid,Notification(...),...]`
fn parse_enqueue(line: &str) -> Option<Enqueue> {
    let body = line.split_once("notification_enqueue: [")?.1;
    let (head, notif) = body.split_once(",Notification(")?;
    let f: Vec<&str> = head.split(',').collect();
    if f.len() < 6 {
        return None;
    }
    let field = |k: &str| {
        notif.split_whitespace()
            .find_map(|w| w.strip_prefix(k))
            .map(|v| v.trim_end_matches(')').to_string())
            .unwrap_or_default()
    };
    Some(Enqueue {
        uid: f[0].into(),
        pkg: f[2].into(),
        id: f[3].into(),
        tag: f[4].into(),
        flags: field("flags="),
        category: field("category="),
    })
}

/// `notification_canceled: [0|pkg|id|tag|...,uid,...]` -> "pkg|id|tag"
fn parse_canceled(line: &str) -> Option<String> {
    let body = line.split_once("notification_canceled: [")?.1;
    let first = body.split(',').next()?;
    let p: Vec<&str> = first.split('|').collect();
    (p.len() >= 4).then(|| norm_key(p[1], p[2], p[3]))
}

/// `notification_cancel_all: [uid,pid,pkg,...]` -> pkg
fn parse_cancel_all(line: &str) -> Option<String> {
    let body = line.split_once("notification_cancel_all: [")?.1;
    body.split(',').nth(2).map(str::to_string)
}

/// `android.title=String (Juan)` -> "Juan"; null -> ""
fn extra_value(v: &str) -> String {
    let v = v.trim();
    if v == "null" {
        return String::new();
    }
    for p in ["String (", "SpannableString (", "SpannedString ("] {
        if let Some(r) = v.strip_prefix(p) {
            return r.strip_suffix(')').unwrap_or(r).to_string();
        }
    }
    v.to_string()
}

/// Title and text of a posted notification, from dumpsys.
fn details(full_key: &str) -> Option<(String, String)> {
    let dump = adb_shell(&["dumpsys", "notification", "--noredact"])?;
    let mut lines = dump.lines().skip_while(|l| !(l.contains("NotificationRecord(") && l.contains(full_key)));
    lines.next()?;
    let (mut title, mut text, mut big) = (String::new(), String::new(), String::new());
    for l in lines {
        if l.contains("NotificationRecord(") {
            break; // the next record
        }
        let l = l.trim();
        if let Some(v) = l.strip_prefix("android.title=") {
            title = extra_value(v);
        } else if let Some(v) = l.strip_prefix("android.text=") {
            text = extra_value(v);
        } else if let Some(v) = l.strip_prefix("android.bigText=") {
            big = extra_value(v);
        }
    }
    Some((title, if big.is_empty() { text } else { big }))
}

// ── the Linux side (gdbus) ──────────────────────────────────────────────

/// A GVariant text string literal.
fn gv(s: &str) -> String {
    let mut o = String::from("\"");
    for c in s.chars() {
        match c {
            '\\' => o.push_str("\\\\"),
            '"' => o.push_str("\\\""),
            '\n' => o.push_str("\\n"),
            c if (c as u32) < 0x20 => {}
            c => o.push(c),
        }
    }
    o.push('"');
    o
}

fn gdbus_notify(replaces: u32, app: &str, icon: &str, summary: &str, body: &str,
                actions: &[(&str, &str)], hints: &[(&str, String)], urgency: u8) -> Option<u32> {
    let acts: Vec<String> = actions.iter().flat_map(|(k, t)| [gv(k), gv(t)]).collect();
    let mut h: Vec<String> = hints.iter().map(|(k, v)| format!("{}: <{}>", gv(k), gv(v))).collect();
    h.push(format!("\"urgency\": <byte {urgency}>"));
    let out = Command::new("gdbus")
        .args(["call", "--session", "--dest", "org.freedesktop.Notifications",
               "--object-path", "/org/freedesktop/Notifications",
               "--method", "org.freedesktop.Notifications.Notify"])
        .arg(gv(app))
        .arg(replaces.to_string())
        .arg(gv(icon))
        .arg(gv(summary))
        .arg(gv(body))
        .arg(format!("@as [{}]", acts.join(", ")))
        .arg(format!("@a{{sv}} {{{}}}", h.join(", ")))
        .arg("int32 -1")
        .stderr(Stdio::piped())
        .output()
        .ok()?;
    if !out.status.success() {
        log(&format!("Notify failed: {}", String::from_utf8_lossy(&out.stderr).trim()));
        return None;
    }
    // "(uint32 7,)"
    String::from_utf8_lossy(&out.stdout)
        .split(|c: char| !c.is_ascii_digit())
        .filter(|w| !w.is_empty())
        .nth(1) // the first number is the 32 of "uint32"
        .and_then(|n| n.parse().ok())
}

fn gdbus_close(id: u32) {
    let _ = Command::new("gdbus")
        .args(["call", "--session", "--dest", "org.freedesktop.Notifications",
               "--object-path", "/org/freedesktop/Notifications",
               "--method", "org.freedesktop.Notifications.CloseNotification", &id.to_string()])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

/// ActionInvoked / NotificationClosed from the shell.
fn watch_actions(state: Shared) {
    loop {
        let child = Command::new("gdbus")
            .args(["monitor", "--session", "--dest", "org.freedesktop.Notifications",
                   "--object-path", "/org/freedesktop/Notifications"])
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn();
        let Ok(mut child) = child else {
            thread::sleep(Duration::from_secs(5));
            continue;
        };
        let out = child.stdout.take().unwrap();
        for line in BufReader::new(out).lines().map_while(Result::ok) {
            // ...ActionInvoked (uint32 5, 'default')
            let Some(args) = line.split_once("(uint32 ").map(|x| x.1) else { continue };
            let id: u32 = args.split(|c: char| !c.is_ascii_digit()).next().and_then(|n| n.parse().ok()).unwrap_or(0);
            if line.contains(".ActionInvoked ") {
                let action = args.split('\'').nth(1).unwrap_or("");
                let shown = state.lock().unwrap().by_id.get(&id).cloned();
                if let Some(s) = shown {
                    log(&format!("action {action} on {} (call {})", s.pkg, s.call));
                    match action {
                        "answer" => answer_call(&s.pkg),
                        _ => open_app(&s.pkg),
                    }
                }
            } else if line.contains(".NotificationClosed ") {
                let mut st = state.lock().unwrap();
                st.by_id.remove(&id);
                st.by_key.retain(|_, v| *v != id);
            }
        }
        let _ = child.wait();
        thread::sleep(Duration::from_secs(2));
    }
}

// ── main loop ───────────────────────────────────────────────────────────

/// Not shown: services' ongoing notifications and group summaries (a call is
/// shown even though it is a foreground service's).
fn skip(e: &Enqueue) -> bool {
    if e.category == "call" {
        return false;
    }
    ["FOREGROUND_SERVICE", "ONGOING_EVENT", "GROUP_SUMMARY", "LOCAL_ONLY"]
        .iter()
        .any(|f| e.flags.contains(f))
        || ["android", "com.android.systemui", "com.android.droidloom.home"].contains(&e.pkg.as_str())
}

fn on_enqueue(state: &Shared, e: Enqueue) {
    if skip(&e) {
        return;
    }
    let key = norm_key(&e.pkg, &e.id, &e.tag);
    let full_key = format!("0|{key}|{}", e.uid);
    // posting happens just after the enqueue event
    let mut det = None;
    for _ in 0..4 {
        thread::sleep(Duration::from_millis(250));
        det = details(&full_key);
        if det.is_some() {
            break;
        }
    }
    let Some((title, text)) = det else {
        log(&format!("{full_key}: not in dumpsys"));
        return;
    };
    let app = find_app(&e.pkg);
    let name = app.as_ref().map(|a| a.name.clone()).filter(|n| !n.is_empty()).unwrap_or_else(|| e.pkg.clone());
    let icon = app.as_ref().map(|a| a.icon.clone()).unwrap_or_default();
    let call = e.category == "call";
    let mut hints = vec![("x-nx769j-android", key.clone())];
    if let Some(a) = &app {
        hints.push(("desktop-entry", a.entry.clone()));
    }
    if call {
        hints.push(("category", "call.incoming".to_string()));
    } else if !e.category.is_empty() && e.category != "null" {
        hints.push(("x-nx769j-android-category", e.category.clone()));
    }
    let actions: Vec<(&str, &str)> = if call {
        vec![("default", "Abrir"), ("answer", "Contestar")]
    } else {
        vec![("default", "Abrir")]
    };
    let replaces = state.lock().unwrap().by_key.get(&key).copied().unwrap_or(0);
    let summary = if title.is_empty() { name.clone() } else { title };
    if let Some(id) = gdbus_notify(replaces, &name, &icon, &summary, &text, &actions, &hints, if call { 2 } else { 1 }) {
        log(&format!("shown {key} as {id}{}", if call { " (call)" } else { "" }));
        let mut st = state.lock().unwrap();
        st.by_key.insert(key, id);
        st.by_id.insert(id, Shown { pkg: e.pkg, call });
    }
}

fn close_where(state: &Shared, pred: impl Fn(&str) -> bool) {
    let ids: Vec<u32> = {
        let mut st = state.lock().unwrap();
        let ids: Vec<u32> = st.by_key.iter().filter(|(k, _)| pred(k)).map(|(_, v)| *v).collect();
        st.by_key.retain(|k, _| !pred(k));
        for id in &ids {
            st.by_id.remove(id);
        }
        ids
    };
    for id in ids {
        gdbus_close(id);
    }
}

fn run() {
    let state: Shared = Arc::new(Mutex::new(State::default()));
    {
        let st = state.clone();
        thread::spawn(move || watch_actions(st));
    }
    let s = serial();
    loop {
        let start = now();
        let _ = Command::new("adb").args(["connect", &s]).stdout(Stdio::null()).stderr(Stdio::null()).status();
        let child = Command::new("adb")
            .args(["-s", &s, "logcat", "-b", "events", "-v", "epoch", "-T", "1"])
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn();
        let Ok(mut child) = child else {
            thread::sleep(Duration::from_secs(10));
            continue;
        };
        log("watching Android notifications");
        let out = child.stdout.take().unwrap();
        for line in BufReader::new(out).lines().map_while(Result::ok) {
            if !line.contains("notification_") {
                continue;
            }
            // skip what was already in the buffer
            let ts: f64 = line.split_whitespace().next().and_then(|t| t.parse().ok()).unwrap_or(0.0);
            if ts < start - 1.0 {
                continue;
            }
            if let Some(e) = parse_enqueue(&line) {
                let st = state.clone();
                thread::spawn(move || on_enqueue(&st, e));
            } else if let Some(key) = parse_canceled(&line) {
                close_where(&state, |k| k == key);
            } else if let Some(pkg) = parse_cancel_all(&line) {
                let prefix = format!("{pkg}|");
                close_where(&state, |k| k.starts_with(&prefix));
            }
        }
        let _ = child.wait();
        log("adb logcat ended; again in 10 s");
        thread::sleep(Duration::from_secs(10));
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        None => run(),
        Some("open") if args.len() == 2 => open_app(&args[1]),
        Some("answer") if args.len() == 2 => answer_call(&args[1]),
        _ => {
            eprintln!("usage: nx769j-notif-bridge [open PKG | answer PKG]");
            std::process::exit(2);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn enqueue_call() {
        let l = "1796806561.160   406   406 I notification_enqueue: [10105,6384,org.telegram.messenger.web,203,NULL,0,Notification(channel=incoming_calls40 shortcut=null contentView=null vibrate=[] sound=null defaults=0 flags=HIGH_PRIORITY color=0xff2ca5e0 category=call actions=2 vis=PRIVATE),0,1]";
        let e = parse_enqueue(l).unwrap();
        assert_eq!(e.pkg, "org.telegram.messenger.web");
        assert_eq!(e.id, "203");
        assert_eq!(e.category, "call");
        assert_eq!(e.flags, "HIGH_PRIORITY");
        assert_eq!(norm_key(&e.pkg, &e.id, &e.tag), "org.telegram.messenger.web|203|null");
    }

    #[test]
    fn canceled() {
        let l = "1796806594.149   406   406 I notification_canceled: [0|org.telegram.messenger.web|203|null|10105,8,32991,32991,0,-1,-1,NULL]";
        assert_eq!(parse_canceled(l).unwrap(), "org.telegram.messenger.web|203|null");
        let l = "1796805967.875   406   406 I notification_cancel_all: [1000,406,org.mozilla.firefox,0,0,0,20,NULL]";
        assert_eq!(parse_cancel_all(l).unwrap(), "org.mozilla.firefox");
    }

    #[test]
    fn extras() {
        assert_eq!(extra_value("String (Juan)"), "Juan");
        assert_eq!(extra_value("SpannableString (Hola (tú))"), "Hola (tú)");
        assert_eq!(extra_value("null"), "");
        assert_eq!(gv("a\"b\\c\nd"), "\"a\\\"b\\\\c\\nd\"");
    }
}
