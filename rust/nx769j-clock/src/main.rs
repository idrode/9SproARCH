//! The right time from the first screen after switching on, without network.
//!
//! The PMIC's clock (rtc-pm8xxx) keeps counting with the phone off, but it
//! cannot be set: it counts from 1970. Left alone, systemd starts from the
//! last time it wrote down, so the PIN screen shows when the phone went off.
//!
//! `save`: once the network has given the time, notes the difference between
//! the real time and the PMIC's. `restore`: early at boot, adds it back.
//!
//! The clock only ever goes forwards: if the PMIC lost its count (no battery
//! at all), the sum falls before the last known time and is not used.

use std::error::Error;
use std::fs::{self, File};
use std::io::{self, Write};
use std::path::Path;
use std::process::ExitCode;
use std::time::{SystemTime, UNIX_EPOCH};

const RTC: &str = "/sys/class/rtc/rtc0/since_epoch";
const SYNCED: &str = "/run/systemd/timesync/synchronized";
const DIR: &str = "/var/lib/nx769j-clock";
/// Differences up to this many seconds are not worth a write.
const SLACK: i64 = 1;

type Result<T> = std::result::Result<T, Box<dyn Error>>;

fn number(path: &str) -> Result<i64> {
    let text = fs::read_to_string(path).map_err(|e| format!("{path}: {e}"))?;
    Ok(text.trim().parse().map_err(|e| format!("{path}: {e}"))?)
}

fn now() -> Result<i64> {
    Ok(SystemTime::now().duration_since(UNIX_EPOCH)?.as_secs() as i64)
}

/// The time to set, if it is later than the one the system has.
fn target(rtc: i64, offset: i64, now: i64) -> Option<i64> {
    rtc.checked_add(offset).filter(|t| *t > now)
}

fn save() -> Result<()> {
    if !Path::new(SYNCED).exists() {
        println!("no time from the network yet, nothing saved");
        return Ok(());
    }
    let file = format!("{DIR}/offset");
    let offset = now()? - number(RTC)?;
    if number(&file).is_ok_and(|old| (old - offset).abs() <= SLACK) {
        return Ok(());
    }
    fs::create_dir_all(DIR)?;
    let new = format!("{file}.new");
    let mut f = File::create(&new)?;
    writeln!(f, "{offset}")?;
    f.sync_all()?;
    fs::rename(&new, &file)?;
    println!("offset saved: {offset} s");
    Ok(())
}

fn restore() -> Result<()> {
    let file = format!("{DIR}/offset");
    if !Path::new(&file).exists() {
        println!("no offset saved yet");
        return Ok(());
    }
    let (rtc, offset, now) = (number(RTC)?, number(&file)?, now()?);
    let Some(time) = target(rtc, offset, now) else {
        println!("not used: {} s behind the system's time", now - rtc - offset);
        return Ok(());
    };
    let ts = libc::timespec { tv_sec: time, tv_nsec: 0 };
    // SAFETY: ts is a valid timespec for the length of the call.
    if unsafe { libc::clock_settime(libc::CLOCK_REALTIME, &ts) } != 0 {
        return Err(io::Error::last_os_error().into());
    }
    println!("clock moved forward {} s", time - now);
    Ok(())
}

fn main() -> ExitCode {
    let done = match std::env::args().nth(1).as_deref() {
        Some("save") => save(),
        Some("restore") => restore(),
        _ => Err("usage: nx769j-clock save | restore".into()),
    };
    match done {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("nx769j-clock: {e}");
            ExitCode::FAILURE
        }
    }
}

#[cfg(test)]
mod tests {
    use super::target;

    #[test]
    fn off_for_hours() {
        // 2026-12-30: the screen showed 11:06:07 and it was 15:24
        assert_eq!(target(1_583_715, 1_797_056_969, 1_798_625_167), Some(1_798_640_684));
    }

    #[test]
    fn pmic_lost_its_count() {
        assert_eq!(target(40, 1_797_056_969, 1_798_625_167), None);
    }
}
