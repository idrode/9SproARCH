//! Wifi and mobile network state for the status bar (RedMagic 9S Pro).
//!
//! Prints one JSON line every few seconds, read by the Quickshell bar:
//!   {"wifi": {"ssid": "...", "dbm": -55} | null,
//!    "cell": {"state": "connected", "tech": "5G", "quality": 60,
//!             "operator": "Operator", "roaming": false} | null}
//!
//! wifi comes from `iw dev wlan0 link` (iwd has no simple read-only query);
//! cell from `mmcli -m any -J` (ModemManager, readable without root).
//! Only a changed line is printed.

use serde_json::{Value, json};
use std::io::{self, Write};
use std::process::{Command, Stdio};
use std::thread::sleep;
use std::time::{Duration, Instant};

const INTERVAL: Duration = Duration::from_secs(5);
const TIMEOUT: Duration = Duration::from_secs(4);

/// stdout of a command, "" if it fails or takes longer than TIMEOUT.
fn run(cmd: &[&str]) -> String {
    let Ok(mut child) = Command::new(cmd[0]).args(&cmd[1..])
        .stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn()
    else {
        return String::new();
    };
    let start = Instant::now();
    loop {
        match child.try_wait() {
            Ok(Some(_)) => break,
            Ok(None) if start.elapsed() < TIMEOUT => sleep(Duration::from_millis(20)),
            _ => {
                let _ = child.kill();
                let _ = child.wait();
                return String::new();
            }
        }
    }
    // Small outputs (< pipe buffer), so reading after the exit is fine.
    child.wait_with_output().map(|o| String::from_utf8_lossy(&o.stdout).into_owned())
        .unwrap_or_default()
}

fn wifi() -> Value {
    let out = run(&["iw", "dev", "wlan0", "link"]);
    if !out.starts_with("Connected") {
        return Value::Null;
    }
    let mut ssid = String::new();
    let mut dbm = -100i64;
    for line in out.lines().map(str::trim_start) {
        if let Some(s) = line.strip_prefix("SSID: ") {
            ssid = s.trim().to_string();
        } else if let Some(s) = line.strip_prefix("signal: ") {
            if let Some(n) = s.strip_suffix(" dBm").and_then(|n| n.trim().parse().ok()) {
                dbm = n;
            }
        }
    }
    json!({"ssid": ssid, "dbm": dbm})
}

/// The highest generation the modem is using right now.
fn tech_label(techs: &[Value]) -> &'static str {
    let has = |names: &[&str]| techs.iter().any(|t| names.iter().any(|n| t == n));
    if has(&["5gnr"]) {
        "5G"
    } else if has(&["lte"]) {
        "4G"
    } else if has(&["hspa-plus", "hspa", "hsdpa", "hsupa", "umts"]) {
        "3G"
    } else if has(&["edge", "gprs", "gsm"]) {
        "2G"
    } else {
        ""
    }
}

fn cell() -> Value {
    let Ok(v) = serde_json::from_str::<Value>(&run(&["mmcli", "-m", "any", "-J"])) else {
        return Value::Null;
    };
    let Some(m) = v.get("modem") else { return Value::Null };
    let g = &m["generic"];
    let gpp = &m["3gpp"];
    let quality: i64 = g["signal-quality"]["value"].as_str().unwrap_or("0").parse().unwrap_or(0);
    let techs = g["access-technologies"].as_array().map(Vec::as_slice).unwrap_or(&[]);
    json!({
        "state": g["state"].as_str().unwrap_or(""),
        "tech": tech_label(techs),
        "quality": quality,
        "operator": gpp["operator-name"].as_str().unwrap_or(""),
        "roaming": gpp["registration-state"] == "roaming",
    })
}

fn main() {
    let mut last = String::new();
    let mut out = io::stdout().lock();
    loop {
        let line = json!({"wifi": wifi(), "cell": cell()}).to_string();
        if line != last {
            // The reader is gone (bar restarted): quit quietly.
            if writeln!(out, "{line}").and_then(|_| out.flush()).is_err() {
                return;
            }
            last = line;
        }
        sleep(INTERVAL);
    }
}
