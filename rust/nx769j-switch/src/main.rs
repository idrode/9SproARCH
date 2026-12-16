//! The side (game mode) switch of the RedMagic 9S Pro, for the shell.
//!
//! Prints `on` or `off` at start and each time the switch moves; started by
//! Silence.qml, which silences calls and notifications with it. The kernel
//! reports it as SW_PEN_INSERTED of `gpio-keys` (which also has the
//! volume-up key: other events are ignored).
//!
//! Moved while the phone is suspended: gpio-keys reports the switch again
//! on resume, and the position is read again from the kernel on every event,
//! never taken from the event itself, so none can be missed.
//!
//! Needs read access to the device: udev/94-nx769j-switch.rules.

use std::fs::{self, File};
use std::io::{self, Read, Write};
use std::os::fd::AsRawFd;
use std::process::ExitCode;

const DEVICE: &str = "gpio-keys";
const SW_PEN_INSERTED: usize = 0x0f;
const SW_BYTES: usize = 8;
const EVENT_SIZE: usize = size_of::<libc::input_event>(); // 24 on aarch64

/// EVIOCGSW(len): _IOC(_IOC_READ, 'E', 0x1b, len)
const fn eviocgsw(len: usize) -> u32 {
    (2 << 30) | ((len as u32) << 16) | ((b'E' as u32) << 8) | 0x1b
}

fn bit(bits: &[u8], n: usize) -> bool {
    bits.get(n / 8).is_some_and(|b| b & (1 << (n % 8)) != 0)
}

fn open_switch() -> Result<File, String> {
    for e in fs::read_dir("/sys/class/input").map_err(|e| e.to_string())?.flatten() {
        let event = e.file_name().to_string_lossy().into_owned();
        if !event.starts_with("event") {
            continue;
        }
        let name = fs::read_to_string(e.path().join("device/name")).unwrap_or_default();
        if name.trim() == DEVICE {
            let dev = format!("/dev/input/{event}");
            return File::open(&dev).map_err(|e| format!("{dev}: {e}"));
        }
    }
    Err(format!("no input device called {DEVICE}"))
}

fn position(f: &File) -> io::Result<bool> {
    let mut sw = [0u8; SW_BYTES];
    // SAFETY: the kernel writes at most SW_BYTES bytes, the size in the request.
    let r = unsafe { libc::ioctl(f.as_raw_fd(), eviocgsw(SW_BYTES) as _, sw.as_mut_ptr()) };
    if r < 0 { Err(io::Error::last_os_error()) } else { Ok(bit(&sw, SW_PEN_INSERTED)) }
}

fn run() -> Result<(), String> {
    let mut f = open_switch()?;
    let mut out = io::stdout();
    let mut last = None;
    let mut buf = [0u8; EVENT_SIZE * 16];
    loop {
        let now = position(&f).map_err(|e| format!("EVIOCGSW: {e}"))?;
        if last != Some(now) {
            last = Some(now);
            writeln!(out, "{}", if now { "on" } else { "off" })
                .and_then(|()| out.flush())
                .map_err(|e| e.to_string())?; // the shell is gone
        }
        match f.read(&mut buf) {
            Ok(0) => return Err("device closed".into()),
            Ok(_) => {}
            Err(e) if e.kind() == io::ErrorKind::Interrupted => {}
            Err(e) => return Err(format!("read: {e}")),
        }
    }
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("nx769j-switch: {e}");
            ExitCode::FAILURE
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn request_number() {
        assert_eq!(eviocgsw(8), 0x8008_451b); // EVIOCGSW(8) in linux/input.h
    }

    #[test]
    fn switch_bit() {
        // /proc/bus/input/devices shows "SW=8000" with it on
        let sw = 0x8000u64.to_le_bytes();
        assert!(bit(&sw, SW_PEN_INSERTED));
        assert!(!bit(&[0; 8], SW_PEN_INSERTED));
        assert!(!bit(&sw, 0));
    }
}
