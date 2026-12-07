//! Off-mode charging for the RedMagic 9S Pro (nx769j-charger.target).
//!
//! The bootloader starts a powered-off phone with androidboot.mode=charger
//! when a cable is plugged in; the initramfs then boots only this target.
//! This program:
//!   - turns the screen off and lets the logo LED show the charge state
//!     (kernel trigger: orange while charging, green when full);
//!   - powers the phone off when no charger has been present for a few
//!     seconds;
//!   - boots Arch normally on a long press of the power key.
//!
//! It grabs the power key so that systemd-logind does not power off.

use std::fs::{self, File, OpenOptions};
use std::io::Read;
use std::os::fd::AsRawFd;
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

const LED: &str = "/sys/class/leds/rgb:logo";
const LED_TRIGGER: &str = "qcom-battmgr-bat-charging-orange-full-green";
const SUPPLIES: [&str; 2] = ["qcom-battmgr-usb", "qcom-battmgr-wls"];
const POWER_KEY_NAME: &str = "pmic_pwrkey";

const UNPLUG: Duration = Duration::from_secs(4); // no charger this long: power off
const LONG_PRESS: Duration = Duration::from_secs(2); // power key held: normal boot
const POLL: Duration = Duration::from_secs(1);
const POLL_PRESSED: Duration = Duration::from_millis(100);

const EV_KEY: u16 = 1;
const KEY_POWER: u16 = 116;
const EVIOCGRAB: libc::c_ulong = 0x4004_4590;
const EVENT_SIZE: usize = size_of::<libc::input_event>(); // 24 on aarch64

fn log(msg: &str) {
    println!("{msg}");
}

fn write(path: impl AsRef<Path>, value: &str) {
    let path = path.as_ref();
    if let Err(e) = fs::write(path, value) {
        log(&format!("cannot write {value:?} to {}: {e}", path.display()));
    }
}

/// Paths matching `dir/<prefix>*`, plus `tail` (like glob("dir/prefix*/tail")).
fn entries(dir: &str, prefix: &str, tail: &str) -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = fs::read_dir(dir).into_iter().flatten().flatten()
        .filter(|e| e.file_name().to_string_lossy().starts_with(prefix))
        .map(|e| e.path().join(tail))
        .filter(|p| p.exists()) // like glob(): only what is there (fbcon has no blank)
        .collect();
    v.sort();
    v
}

fn charger_present() -> bool {
    SUPPLIES.iter().any(|name| {
        fs::read_to_string(format!("/sys/class/power_supply/{name}/online"))
            .is_ok_and(|s| s.trim() == "1")
    })
}

fn open_power_key() -> Option<File> {
    for name_file in entries("/sys/class/input", "event", "device/name") {
        if fs::read_to_string(&name_file).map(|s| s.trim() != POWER_KEY_NAME).unwrap_or(true) {
            continue;
        }
        let event = name_file.iter().nth(4)?.to_string_lossy().into_owned();
        let dev = format!("/dev/input/{event}");
        let f = match OpenOptions::new().read(true).custom_flags(libc::O_NONBLOCK).open(&dev) {
            Ok(f) => f,
            Err(e) => {
                log(&format!("cannot open {dev}: {e}"));
                return None;
            }
        };
        if unsafe { libc::ioctl(f.as_raw_fd(), EVIOCGRAB as _, 1 as libc::c_int) } < 0 {
            log(&format!("cannot grab {dev}: {}", std::io::Error::last_os_error()));
        }
        return Some(f);
    }
    log("power key not found");
    None
}

struct Screen {
    saved: Vec<(PathBuf, String)>,
}

impl Screen {
    fn off() -> Self {
        let mut saved = Vec::new();
        for bl in entries("/sys/class/backlight", "", "") {
            if let Ok(v) = fs::read_to_string(bl.join("brightness")) {
                saved.push((bl.clone(), v.trim().to_string()));
            }
            write(bl.join("brightness"), "0");
            write(bl.join("bl_power"), "4");
        }
        for fb in entries("/sys/class/graphics", "fb", "blank") {
            write(fb, "1");
        }
        Screen { saved }
    }

    /// systemd-backlight saves the brightness on shutdown and restores it
    /// on the next boot: leaving it at 0 would make the next normal boot
    /// start at its 1% minimum.
    ///
    /// In the reverse order of off(): the framebuffer first. With fb0 blanked
    /// for a while the DSI encoder is disabled and the panel refuses
    /// bl_power / brightness (EINVAL).
    fn restore(&self) {
        for fb in entries("/sys/class/graphics", "fb", "blank") {
            write(fb, "0");
        }
        for (bl, value) in &self.saved {
            write(bl.join("bl_power"), "0");
            write(bl.join("brightness"), value);
        }
    }
}

fn systemctl(screen: &Screen, verb: &str) -> ExitCode {
    write(format!("{LED}/trigger"), "none");
    screen.restore();
    log(&format!("systemctl {verb}"));
    let _ = Command::new("systemctl").arg(verb).status();
    ExitCode::SUCCESS
}

/// Waits up to `timeout` for the key; true if it has something to read.
/// A signal (SIGTERM) cuts the wait short.
fn wait_readable(f: &File, timeout: Duration) -> bool {
    let mut p = libc::pollfd { fd: f.as_raw_fd(), events: libc::POLLIN, revents: 0 };
    let n = unsafe { libc::poll(&mut p, 1, timeout.as_millis() as libc::c_int) };
    n > 0 && p.revents & libc::POLLIN != 0
}

fn main() -> ExitCode {
    let term = Arc::new(AtomicBool::new(false));
    if let Err(e) = signal_hook::flag::register(signal_hook::consts::SIGTERM, Arc::clone(&term)) {
        log(&format!("cannot catch SIGTERM: {e}"));
    }

    let screen = Screen::off();
    write(format!("{LED}/trigger"), LED_TRIGGER);
    let mut key = open_power_key();

    let mut pressed_at: Option<Instant> = None;
    let mut unplugged_at: Option<Instant> = None;
    let mut buf = [0u8; EVENT_SIZE * 64];
    loop {
        if term.load(Ordering::Relaxed) {
            screen.restore();
            return ExitCode::SUCCESS;
        }
        let timeout = if pressed_at.is_some() { POLL_PRESSED } else { POLL };
        match key.as_mut() {
            None => std::thread::sleep(timeout),
            Some(f) => {
                if wait_readable(f, timeout) {
                    let n = f.read(&mut buf).unwrap_or(0);
                    for ev in buf[..n].chunks_exact(EVENT_SIZE) {
                        // struct input_event: timeval, u16 type, u16 code, s32 value
                        let t = u16::from_ne_bytes([ev[16], ev[17]]);
                        let code = u16::from_ne_bytes([ev[18], ev[19]]);
                        let value = i32::from_ne_bytes(ev[20..24].try_into().unwrap());
                        if t != EV_KEY || code != KEY_POWER {
                            continue;
                        }
                        match value {
                            1 => pressed_at = Some(Instant::now()),
                            0 => pressed_at = None,
                            _ => {} // 2 = autorepeat: still held
                        }
                    }
                }
            }
        }

        let now = Instant::now();
        if pressed_at.is_some_and(|t| now - t >= LONG_PRESS) {
            return systemctl(&screen, "reboot");
        }

        if charger_present() {
            unplugged_at = None;
        } else if let Some(t) = unplugged_at {
            if now - t >= UNPLUG {
                return systemctl(&screen, "poweroff");
            }
        } else {
            unplugged_at = Some(now);
            log("charger removed");
        }
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn event_layout() {
        assert_eq!(super::EVENT_SIZE, 24);
    }
}
