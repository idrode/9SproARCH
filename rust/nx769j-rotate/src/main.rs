//! Screen rotation for the RedMagic 9S Pro Hyprland session.
//!
//! Follows the accelerometer through iio-sensor-proxy (monitor-sensor) and
//! writes the wl_output transform to $XDG_RUNTIME_DIR/nx769j-rotation, which
//! nx769j.lua reads for the monitor and the touchscreen; then reloads the
//! Hyprland config.
//!
//!   normal (upright) ......... 0
//!   left side up (camera right) 1
//!   upside down .............. 2
//!   right side up (camera left) 3
//!
//! Locked session: always portrait (nx769j-lock turns it back before showing
//! the lock screen and sends SIGUSR1 when it is gone, to catch up).
//! Rotation lock: while ~/.local/state/nx769j-rotation-locked exists, stays
//! portrait (SIGUSR1 after toggling it).
//! Screen off: monitor-sensor is stopped, so iio-sensor-proxy drops the
//! claim and stops polling the accelerometer; nx769j-screen sends SIGUSR2
//! after turning the screen off or on, and it is started again when on.

use signal_hook::consts::{SIGUSR1, SIGUSR2};
use signal_hook::iterator::Signals;
use std::env;
use std::fs;
use std::io::{BufRead, BufReader};
use std::path::PathBuf;
use std::process::{Child, Command, ExitCode, Stdio};
use std::sync::mpsc;
use std::thread;

enum Event {
    Line(u64, String),
    Usr1,
    Screen,
    SensorGone(u64),
}

struct Paths {
    state: PathBuf,
    lock_file: PathBuf,
}

impl Paths {
    fn new() -> Self {
        let runtime = env::var_os("XDG_RUNTIME_DIR").unwrap_or_else(|| "/tmp".into());
        let state_home = env::var_os("XDG_STATE_HOME").map(PathBuf::from).unwrap_or_else(|| {
            PathBuf::from(env::var_os("HOME").unwrap_or_default()).join(".local/state")
        });
        Paths {
            state: PathBuf::from(runtime).join("nx769j-rotation"),
            lock_file: state_home.join("nx769j-rotation-locked"),
        }
    }
}

fn transform(orientation: &str) -> Option<u8> {
    match orientation {
        "normal" => Some(0),
        "left-up" => Some(1),
        "bottom-up" => Some(2),
        "right-up" => Some(3),
        _ => None, // undefined (flat)
    }
}

fn current(p: &Paths) -> u8 {
    fs::read_to_string(&p.state).ok().and_then(|s| s.trim().parse().ok()).unwrap_or(0)
}

fn session_locked() -> bool {
    Command::new("pgrep").args(["-f", "nx769j-greeter --lock"])
        .stdout(Stdio::null()).status().is_ok_and(|s| s.success())
}

fn apply(p: &Paths, orientation: &str) {
    let want = if session_locked() || p.lock_file.exists() {
        0
    } else {
        match transform(orientation) {
            Some(t) => t,
            None => return, // flat: keep what we have
        }
    };
    if want == current(p) {
        return;
    }
    let tmp = p.state.with_extension("tmp");
    if let Err(e) = fs::write(&tmp, format!("{want}\n")).and_then(|_| fs::rename(&tmp, &p.state)) {
        eprintln!("nx769j-rotate: {}: {e}", p.state.display());
        return;
    }
    let _ = Command::new("hyprctl").arg("reload").stdout(Stdio::null()).status();
    println!("rotation {want} ({orientation})");
}

fn screen_on() -> bool {
    Command::new("hyprctl").args(["-j", "monitors"]).output()
        .map(|o| {
            let s = String::from_utf8_lossy(&o.stdout).replace(' ', "");
            s.contains("\"dpmsStatus\":true")
        })
        .unwrap_or(true) // no answer: keep rotating
}

/// Starts monitor-sensor; its lines (and its end) come tagged with `run`, so
/// a stopped one cannot be mistaken for the current one.
fn start_sensor(tx: &mpsc::Sender<Event>, run: u64) -> Option<Child> {
    let mut mon = match Command::new("monitor-sensor").arg("--accel")
        .stdout(Stdio::piped()).spawn()
    {
        Ok(c) => c,
        Err(e) => {
            eprintln!("nx769j-rotate: monitor-sensor: {e}");
            return None;
        }
    };
    let out = mon.stdout.take().unwrap();
    let tx = tx.clone();
    thread::spawn(move || {
        for line in BufReader::new(out).lines() {
            match line {
                Ok(l) => { let _ = tx.send(Event::Line(run, l)); }
                Err(_) => break,
            }
        }
        let _ = tx.send(Event::SensorGone(run));
    });
    Some(mon)
}

fn stop_sensor(mon: &mut Option<Child>) {
    if let Some(mut c) = mon.take() {
        let _ = c.kill();
        let _ = c.wait();
    }
}

/// The orientation a monitor-sensor line reports, if any:
///   "=== Has accelerometer (orientation: normal, tilt: ...)"
///   "    Accelerometer orientation changed: left-up"
fn parse(line: &str) -> Option<String> {
    if line.contains("orientation changed:") {
        line.rsplit_once(':').map(|(_, o)| o.trim().to_string())
    } else if let Some((_, rest)) = line.split_once("orientation:") {
        Some(rest.split(',').next().unwrap_or("").trim().to_string())
    } else {
        None
    }
}

fn main() -> ExitCode {
    let paths = Paths::new();
    let (tx, rx) = mpsc::channel();

    let mut signals = match Signals::new([SIGUSR1, SIGUSR2]) {
        Ok(s) => s,
        Err(e) => {
            eprintln!("nx769j-rotate: signals: {e}");
            return ExitCode::FAILURE;
        }
    };
    let tx_sig = tx.clone();
    thread::spawn(move || {
        for sig in signals.forever() {
            let ev = if sig == SIGUSR2 { Event::Screen } else { Event::Usr1 };
            let _ = tx_sig.send(ev);
        }
    });

    let mut run = 0;
    let mut mon = start_sensor(&tx, run);
    if mon.is_none() {
        return ExitCode::FAILURE;
    }

    let mut orientation = String::from("normal");
    for ev in rx {
        match ev {
            Event::Usr1 => apply(&paths, &orientation),
            Event::Screen => {
                if screen_on() {
                    if mon.is_none() {
                        run += 1;
                        mon = start_sensor(&tx, run);
                        if mon.is_none() {
                            break;
                        }
                    }
                } else {
                    stop_sensor(&mut mon);
                }
            }
            Event::Line(g, l) if g == run => {
                if let Some(o) = parse(&l) {
                    orientation = o;
                    apply(&paths, &orientation);
                }
            }
            Event::Line(..) => {}
            Event::SensorGone(g) if g == run && mon.is_some() => break,
            Event::SensorGone(_) => {}
        }
    }
    stop_sensor(&mut mon);
    eprintln!("monitor-sensor exited");
    ExitCode::FAILURE
}

#[cfg(test)]
mod tests {
    use super::parse;

    #[test]
    fn lines() {
        assert_eq!(parse("=== Has accelerometer (orientation: normal, tilt: vertical)").as_deref(), Some("normal"));
        assert_eq!(parse("    Accelerometer orientation changed: left-up").as_deref(), Some("left-up"));
        assert_eq!(parse("    Tilt changed: tilted-up"), None);
    }
}
