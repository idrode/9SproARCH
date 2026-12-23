//! Is there a finger on the sensor? The optical sensor cannot tell: the touchscreen does.

use std::fs::{self, File};
use std::io::{self, Read};
use std::os::fd::{AsRawFd, RawFd};
use std::os::unix::fs::OpenOptionsExt;

const NAME: &str = "Goodix Berlin Capacitive TouchScreen";
/// The touchscreen counts 16 per panel pixel.
const SCALE: i32 = 16;
/// Centre of the sensor in panel pixels (measured, and ZTE's own value).
pub const CENTRE: (i32, i32) = (558, 1858);
/// The reported point is the middle of the contact, often well off the middle of the sensor.
const REACH: i32 = 200;
/// A finger that moves more than this (3 mm) is swiping, not pressing.
const STILL: i32 = 48;
/// Contact size (panel pixels) of a finger that has settled.
const SETTLED: i32 = 12;

const EV_SYN: u16 = 0;
const EV_ABS: u16 = 3;
const SLOT: u16 = 0x2f;
const MAJOR: u16 = 0x30;
const X: u16 = 0x35;
const Y: u16 = 0x36;
const TRACKING: u16 = 0x39;
const EVENT: usize = 24;

#[derive(Clone, Copy, Default)]
struct Contact {
    down: bool,
    x: i32,
    y: i32,
    major: i32,
    /// Where it landed, once the first report is whole.
    from: Option<(i32, i32)>,
}

#[derive(Default)]
struct Slots {
    slot: usize,
    c: [Contact; 10],
}

impl Slots {
    fn event(&mut self, kind: u16, code: u16, v: i32) {
        if kind == EV_SYN && code == 0 {
            for c in self.c.iter_mut().filter(|c| c.down && c.from.is_none()) {
                c.from = Some((c.x, c.y));
            }
        }
        if kind != EV_ABS {
            return;
        }
        if code == SLOT {
            self.slot = v.max(0) as usize;
            return;
        }
        let Some(c) = self.c.get_mut(self.slot) else { return };
        match code {
            TRACKING => {
                c.down = v != -1;
                c.from = None;
            }
            X => c.x = v / SCALE,
            Y => c.y = v / SCALE,
            MAJOR => c.major = v / SCALE,
            _ => {}
        }
    }

    /// The finger that landed on the sensor and is still there.
    fn on_sensor(&self) -> Option<Contact> {
        let near = |a: (i32, i32), b: (i32, i32), d: i32| (a.0 - b.0).pow(2) + (a.1 - b.1).pow(2) <= d * d;
        self.c.iter().copied()
            .find(|c| c.down && c.from.is_some_and(|from| near(from, CENTRE, REACH) && near(from, (c.x, c.y), STILL)))
    }
}

/// _IOR('E', nr, len)
fn evioc(nr: u32, len: usize) -> libc::c_ulong {
    libc::c_ulong::from(2u32 << 30 | (len as u32) << 16 | 0x45 << 8 | nr)
}

pub struct Touch {
    f: File,
    slots: Slots,
}

impl Touch {
    pub fn open() -> io::Result<Touch> {
        for e in fs::read_dir("/sys/class/input")?.flatten() {
            let n = e.file_name().to_string_lossy().into_owned();
            let name = fs::read_to_string(e.path().join("device/name")).unwrap_or_default();
            if n.starts_with("event") && name.trim() == NAME {
                let f = fs::OpenOptions::new().read(true).custom_flags(libc::O_NONBLOCK | libc::O_CLOEXEC)
                    .open(format!("/dev/input/{n}"))?;
                let mut t = Touch { f, slots: Slots::default() };
                t.now()?;
                return Ok(t);
            }
        }
        Err(io::Error::other(format!("{NAME}: not found")))
    }

    /// The state right now: later the kernel only reports what changes, so a new finger
    /// with, say, the size of the last one comes without its size.
    fn now(&mut self) -> io::Result<()> {
        const N: usize = 10;
        let len = size_of::<[i32; N + 1]>();
        for code in [TRACKING, X, Y, MAJOR] {
            let mut b = [0i32; N + 1];
            b[0] = code.into();
            if unsafe { libc::ioctl(self.fd(), evioc(0x0a, len), b.as_mut_ptr()) } < 0 {
                return Err(io::Error::last_os_error());
            }
            for (slot, v) in b[1..].iter().enumerate() {
                self.slots.slot = slot;
                self.slots.event(EV_ABS, code, *v);
            }
        }
        let mut info = [0i32; 6]; // struct input_absinfo, the value first
        if unsafe { libc::ioctl(self.fd(), evioc(0x40 + u32::from(SLOT), size_of_val(&info)), info.as_mut_ptr()) } < 0 {
            return Err(io::Error::last_os_error());
        }
        self.slots.slot = info[0].max(0) as usize;
        self.slots.event(EV_SYN, 0, 0);
        Ok(())
    }

    pub fn fd(&self) -> RawFd {
        self.f.as_raw_fd()
    }

    /// Takes in what the touchscreen has said since the last call.
    pub fn update(&mut self) -> io::Result<()> {
        let mut b = [0u8; EVENT * 64];
        loop {
            match self.f.read(&mut b) {
                Ok(0) => return Err(io::ErrorKind::UnexpectedEof.into()),
                Ok(n) => {
                    for e in b[..n].chunks_exact(EVENT) {
                        self.slots.event(
                            u16::from_ne_bytes([e[16], e[17]]),
                            u16::from_ne_bytes([e[18], e[19]]),
                            i32::from_ne_bytes([e[20], e[21], e[22], e[23]]),
                        );
                    }
                }
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => return Ok(()),
                Err(e) if e.kind() == io::ErrorKind::Interrupted => {}
                Err(e) => return Err(e),
            }
        }
    }

    pub fn down(&self) -> bool {
        self.slots.on_sensor().is_some()
    }

    pub fn settled(&self) -> bool {
        self.slots.on_sensor().is_some_and(|c| c.major >= SETTLED)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn press(s: &mut Slots, slot: i32, x: i32, y: i32) {
        for (code, v) in [(SLOT, slot), (TRACKING, 5), (X, x * SCALE), (Y, y * SCALE), (MAJOR, 15 * SCALE)] {
            s.event(EV_ABS, code, v);
        }
        s.event(EV_SYN, 0, 0);
    }

    #[test]
    fn a_swipe_is_not_a_press() {
        let mut s = Slots::default();
        press(&mut s, 0, 558, 1900);
        assert!(s.on_sensor().is_some());
        s.event(EV_ABS, Y, 1800 * SCALE); // starts on the sensor and goes up
        assert!(s.on_sensor().is_none());
        s.event(EV_ABS, TRACKING, -1);
        press(&mut s, 0, 558, 2400); // comes from the edge and crosses it
        s.event(EV_ABS, Y, 1858 * SCALE);
        assert!(s.on_sensor().is_none());
    }

    #[test]
    fn ioctl_numbers() {
        assert_eq!(evioc(0x40 + 0x2f, 24), 0x8018_456f); // EVIOCGABS(ABS_MT_SLOT)
    }

    #[test]
    fn only_a_finger_on_the_sensor_counts() {
        let mut s = Slots::default();
        press(&mut s, 0, 100, 300);
        assert!(s.on_sensor().is_none());
        press(&mut s, 1, 640, 1905); // where the thumb really lands
        assert_eq!(s.on_sensor().unwrap().major, 15);
        s.event(EV_ABS, TRACKING, -1);
        assert!(s.on_sensor().is_none());
        // the same finger again: the kernel keeps quiet about what has not changed
        s.event(EV_ABS, TRACKING, 6);
        s.event(EV_SYN, 0, 0);
        assert_eq!(s.on_sensor().unwrap().major, 15);
        s.event(EV_ABS, TRACKING, -1);
        press(&mut s, 42, 558, 1858); // more slots than we follow
        assert!(s.on_sensor().is_none());
    }
}
