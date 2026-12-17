//! nx769j-call-bridge: tells the phone shell about modem calls.
//!
//! GNOME Calls sends no notification for an incoming call (it expects Phosh
//! to show it), so with the screen off or locked nothing appeared. This
//! follows ModemManager's calls and:
//! - while one rings, keeps a notification with category=call.incoming: the
//!   shell (Notifs.qml) turns the screen on, rings and shows the call, also
//!   on the lock screen; its "answer" accepts the call in the modem;
//! - while any call exists, holds a sleep/idle inhibitor: hypridle would
//!   lock, turn the screen off and suspend in the middle of a conversation.
//!
//! Numbers are never logged. Usage: nx769j-call-bridge (a user service)

use std::io::{BufRead, BufReader};
use std::process::{Child, Command, Stdio};
use std::sync::mpsc::{channel, RecvTimeoutError, Sender};
use std::thread;
use std::time::Duration;

enum Event {
    Modem,
    Answer(u32),
}

#[derive(Debug, PartialEq, Clone)]
struct Call {
    id: String,
    state: String,
    number: String,
}

fn log(msg: &str) {
    eprintln!("nx769j-call-bridge: {msg}");
}

fn run(cmd: &str, args: &[&str]) -> Option<String> {
    let out = Command::new(cmd).args(args).stderr(Stdio::null()).output().ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

/// Call ids in `mmcli --voice-list-calls` (".../Call/3 incoming (...)").
fn call_ids(text: &str) -> Vec<String> {
    text.split("/Call/")
        .skip(1)
        .map(|r| r.chars().take_while(char::is_ascii_digit).collect::<String>())
        .filter(|s| !s.is_empty())
        .collect()
}

/// One key of mmcli's key-value output ("call.properties.state : active").
fn field(text: &str, key: &str) -> String {
    text.lines()
        .filter_map(|l| l.split_once(':'))
        .find(|(k, _)| k.trim() == key)
        .map(|(_, v)| v.trim().to_string())
        .filter(|v| v != "--")
        .unwrap_or_default()
}

fn calls() -> Vec<Call> {
    let Some(list) = run("mmcli", &["-m", "any", "--voice-list-calls"]) else { return Vec::new() };
    call_ids(&list)
        .into_iter()
        .filter_map(|id| {
            let t = run("mmcli", &["-o", &id, "-K"])?;
            Some(Call {
                state: field(&t, "call.properties.state"),
                number: field(&t, "call.properties.number"),
                id,
            })
        })
        .filter(|c| c.state != "terminated")
        .collect()
}

/// A GVariant string literal.
fn quote(s: &str) -> String {
    let clean: String = s.chars().filter(|c| !c.is_control()).collect();
    format!("'{}'", clean.replace('\\', "\\\\").replace('\'', "\\'"))
}

/// The first number after "uint32" ("(uint32 12,)" or "(uint32 12, 'answer')").
fn uint32(text: &str) -> Option<u32> {
    let rest = text.split("uint32 ").nth(1)?;
    rest.chars().take_while(char::is_ascii_digit).collect::<String>().parse().ok()
}

fn notifications(method: &str, args: &[&str]) -> Option<String> {
    let method = format!("org.freedesktop.Notifications.{method}");
    let mut all = vec!["call", "--session", "--dest", "org.freedesktop.Notifications",
        "--object-path", "/org/freedesktop/Notifications", "--method", &method];
    all.extend(args);
    run("gdbus", &all)
}

fn notify(call: &Call) -> Option<u32> {
    let who = if call.number.is_empty() { "Número oculto" } else { &call.number };
    uint32(&notifications("Notify", &[
        &quote("Teléfono"), "0", &quote("org.gnome.Calls"), &quote(who), &quote("Llamada entrante"),
        "['default', 'Abrir', 'answer', 'Contestar']",
        "{'category': <'call.incoming'>, 'urgency': <byte 2>, 'desktop-entry': <'org.gnome.Calls'>}",
        "int32 0",
    ])?)
}

fn inhibit() -> Option<Child> {
    Command::new("systemd-inhibit")
        .args(["--what=sleep:idle", "--who=Teléfono", "--why=Llamada en curso", "--mode=block", "sleep", "infinity"])
        .spawn()
        .ok()
}

fn release(child: &mut Option<Child>) {
    if let Some(mut c) = child.take() {
        // systemd-inhibit passes SIGTERM on to its command
        let _ = run("kill", &[&c.id().to_string()]);
        let _ = c.wait();
    }
}

/// Follows a bus with `gdbus monitor`, again if it ends.
fn monitor(args: &'static [&'static str], tx: Sender<Event>, parse: fn(&str) -> Option<Event>) {
    thread::spawn(move || loop {
        if let Ok(mut c) = Command::new("gdbus").arg("monitor").args(args).stdout(Stdio::piped()).stderr(Stdio::null()).spawn() {
            if let Some(out) = c.stdout.take() {
                for line in BufReader::new(out).lines().map_while(Result::ok) {
                    if let Some(e) = parse(&line) {
                        if tx.send(e).is_err() {
                            return;
                        }
                    }
                }
            }
            let _ = c.wait();
        }
        thread::sleep(Duration::from_secs(3));
    });
}

fn modem_line(l: &str) -> Option<Event> {
    (l.contains("ModemManager1.Modem.Voice.Call") || l.contains("ModemManager1.Call.StateChanged")
        || l.contains("The name org.freedesktop.ModemManager1"))
        .then_some(Event::Modem)
}

fn action_line(l: &str) -> Option<Event> {
    (l.contains("Notifications.ActionInvoked") && (l.contains("'answer'") || l.contains("'default'")))
        .then(|| uint32(l).map(Event::Answer))
        .flatten()
}

fn main() {
    let (tx, rx) = channel();
    monitor(&["--system", "--dest", "org.freedesktop.ModemManager1"], tx.clone(), modem_line);
    monitor(&["--session", "--dest", "org.freedesktop.Notifications"], tx.clone(), action_line);
    let _ = tx.send(Event::Modem); // a call may already be there

    let mut shown: Option<(String, u32)> = None; // call id, notification id
    let mut awake: Option<Child> = None;
    loop {
        // With a call, also look every 5 s: a lost signal must not leave the
        // phone ringing or awake forever. Without one, only signals wake this.
        let event = if awake.is_some() {
            match rx.recv_timeout(Duration::from_secs(5)) {
                Ok(e) => e,
                Err(RecvTimeoutError::Timeout) => Event::Modem,
                Err(RecvTimeoutError::Disconnected) => return,
            }
        } else {
            match rx.recv() {
                Ok(e) => e,
                Err(_) => return,
            }
        };
        if let Event::Answer(n) = event {
            match &shown {
                Some((id, nid)) if *nid == n => {
                    let ok = run("mmcli", &["-o", id, "--accept"]).is_some();
                    log(if ok { "answered" } else { "could not answer" });
                }
                _ => continue, // someone else's notification
            }
        }
        let calls = calls();
        if calls.is_empty() {
            if awake.is_some() {
                log("no calls");
            }
            release(&mut awake);
        } else if awake.is_none() {
            log("call");
            awake = inhibit();
        }
        let ringing = calls.iter().find(|c| c.state == "ringing-in");
        if shown.as_ref().map(|s| &s.0) != ringing.map(|c| &c.id) {
            if let Some((_, nid)) = shown.take() {
                let _ = notifications("CloseNotification", &[&nid.to_string()]);
            }
            if let Some(c) = ringing {
                shown = notify(c).map(|n| (c.id.clone(), n));
                log(if shown.is_some() { "ringing" } else { "ringing, but no notification server" });
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_mmcli() {
        assert_eq!(call_ids("    /org/freedesktop/ModemManager1/Call/12 incoming (ringing-in)\n"), ["12"]);
        assert!(call_ids("No calls were found\n").is_empty());
        let t = "call.dbus-path                  : /org/freedesktop/ModemManager1/Call/1\ncall.properties.number          : +34600\ncall.properties.state           : ringing-in\ncall.properties.state-reason    : --\n";
        assert_eq!(field(t, "call.properties.state"), "ringing-in");
        assert_eq!(field(t, "call.properties.number"), "+34600");
        assert_eq!(field(t, "call.properties.state-reason"), "");
    }

    #[test]
    fn parses_gdbus() {
        assert_eq!(uint32("(uint32 12,)"), Some(12));
        let l = "/org/freedesktop/Notifications: org.freedesktop.Notifications.ActionInvoked (uint32 7, 'answer')";
        assert!(matches!(action_line(l), Some(Event::Answer(7))));
        assert!(action_line("...Notifications.ActionInvoked (uint32 7, 'mute')").is_none());
        assert!(modem_line("/org/freedesktop/ModemManager1/Call/1: org.freedesktop.ModemManager1.Call.StateChanged (0, 3, 1)").is_some());
        assert!(modem_line("/x: org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.ModemManager1.Modem.Signal', ...)").is_none());
        assert_eq!(quote("O'Neil\n"), "'O\\'Neil'");
    }
}
