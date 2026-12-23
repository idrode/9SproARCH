//! What Goodix's HAL (libgf_hal.so) asks its trusted app, command by command.
//! The layouts and the order come from fingerprint/README.md and fingerprint/tools/gfctl.c.

use crate::tee::App;
use std::fs::{self, File, OpenOptions};
use std::io::{self, Write};
use std::os::fd::AsRawFd;
use std::path::Path;
use std::time::Duration;

const CORE: u32 = 1000;
const ALGO: u32 = 1001;
const SENSOR: u32 = 1002;
const SYNC: u32 = 1012;

pub const NOT_MATCH: u32 = 1008;
const NEED_RESET: u32 = 0x458;

const FP_RESET: libc::c_ulong = 0x6702;
const FP_POWER_ON: libc::c_ulong = 0x6707;

/// Factory test mode: with this file the app takes an enrolment without a token from
/// Android's Gatekeeper, which we do not have. It only exists while enrolling.
const ENABLE_TEST: &str = "/var/lib/nx769j-fp/persist/goodix/enable_test";
const HBM: &str = "/sys/class/backlight/ae94000.dsi.0/device/fp_hbm";

struct Cmd(Vec<u8>);

impl Cmd {
    fn new(len: usize) -> Self {
        Cmd(vec![0; len])
    }
    fn p8(mut self, at: usize, v: u8) -> Self {
        self.0[at] = v;
        self
    }
    fn p16(mut self, at: usize, v: u16) -> Self {
        self.0[at..at + 2].copy_from_slice(&v.to_le_bytes());
        self
    }
    fn p32(mut self, at: usize, v: u32) -> Self {
        self.0[at..at + 4].copy_from_slice(&v.to_le_bytes());
        self
    }
    fn p64(mut self, at: usize, v: u64) -> Self {
        self.0[at..at + 8].copy_from_slice(&v.to_le_bytes());
        self
    }
    fn g16(&self, at: usize) -> u16 {
        u16::from_le_bytes(self.0[at..at + 2].try_into().unwrap())
    }
    fn g32(&self, at: usize) -> u32 {
        u32::from_le_bytes(self.0[at..at + 4].try_into().unwrap())
    }
}

/// The panel at the brightness the sensor was calibrated for. Back to normal when dropped.
pub struct Light;

impl Light {
    pub fn on() -> Light {
        if let Err(e) = fs::write(HBM, "1\n") {
            eprintln!("{HBM}: {e}");
        }
        std::thread::sleep(Duration::from_millis(50)); // a few frames
        Light
    }
}

impl Drop for Light {
    fn drop(&mut self) {
        let _ = fs::write(HBM, "0\n");
    }
}

#[derive(Debug, PartialEq)]
pub enum Auth {
    Match(u32),
    NoMatch,
    /// Not a usable image (dirty, too light a touch...): the app's code.
    Bad(u32),
}

#[derive(Debug, PartialEq)]
pub enum Enroll {
    Left(u32),
    Saved(u32),
    Bad(u32),
}

pub struct Goodix {
    app: App,
    dev: File,
    presses: u32,
    /// From the sensor's configuration (reply of sensorInit).
    samples: u16,
    retries: u32,
    aec: bool,
    c172: u8,
    c176: u8,
}

impl Goodix {
    pub fn start(image: &str) -> io::Result<Goodix> {
        let _ = fs::remove_file(ENABLE_TEST);
        let dev = OpenOptions::new().read(true).write(true).open("/dev/tee_fp")
            .map_err(|e| io::Error::other(format!("/dev/tee_fp: {e}")))?;
        if unsafe { libc::ioctl(dev.as_raw_fd(), FP_POWER_ON, 0) } < 0 {
            return Err(io::Error::last_os_error());
        }
        let app = App::load(image)?;
        let mut g = Goodix { app, dev, presses: 0, samples: 0, retries: 0, aec: false, c172: 0, c176: 0 };
        g.init()?;
        Ok(g)
    }

    /// Sends a command: Ok(result the app gives), Err if it cannot be reached.
    fn run(&mut self, target: u32, id: u32, c: &mut Cmd) -> io::Result<u32> {
        c.0[4..8].copy_from_slice(&target.to_le_bytes());
        c.0[8..12].copy_from_slice(&id.to_le_bytes());
        let status = self.app.send(&mut c.0)?;
        if c.0[0] != 0 {
            unsafe { libc::ioctl(self.dev.as_raw_fd(), FP_RESET, 0) };
        }
        Ok(if status != 0 { status } else { c.g32(12) })
    }

    fn must(&mut self, target: u32, id: u32, c: Cmd) -> io::Result<Cmd> {
        let mut c = c;
        match self.run(target, id, &mut c)? {
            0 => Ok(c),
            n => Err(io::Error::other(format!("command {target}/{id}: {n}"))),
        }
    }

    /// For the steps whose result changes nothing.
    fn just(&mut self, target: u32, id: u32, c: Cmd) -> io::Result<()> {
        let mut c = c;
        let r = self.run(target, id, &mut c)?;
        if r != 0 {
            eprintln!("command {target}/{id}: {r}");
        }
        Ok(())
    }

    fn init(&mut self) -> io::Result<()> {
        let mut key = Cmd::new(0x120);
        match self.app.hmac {
            Some(k) => key.0[0x20..].copy_from_slice(&k),
            None => {
                // The key only signs tokens, and nobody here checks them.
                key = key.p32(0x24, 12).p32(0x28, 32);
                let r = unsafe { libc::getrandom(key.0[0x2c..].as_mut_ptr().cast(), 32, 0) };
                if r != 32 {
                    return Err(io::Error::last_os_error());
                }
            }
        }
        self.must(CORE, 10, key)?;
        self.wakeup()?;
        let secs = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
        for left in (0..4).rev() {
            let mut c = Cmd::new(0x28).p64(0x20, secs);
            match self.run(SENSOR, 0, &mut c)? {
                0 => break,
                NEED_RESET if left > 0 => unsafe {
                    libc::ioctl(self.dev.as_raw_fd(), FP_RESET, 0);
                },
                n => return Err(io::Error::other(format!("the sensor does not answer: {n}"))),
            }
        }
        self.must(SENSOR, 1, Cmd::new(0x30))?;
        let sync = self.must(SYNC, 0, Cmd::new(0x37b8))?;
        if sync.g32(0x20) != 0 {
            eprintln!("the app asks for {} data files: not supported", sync.g32(0x20));
        }
        let si = self.must(SENSOR, 2, Cmd::new(0x290).p8(646, 1))?; // 646: bootloader unlocked
        let cfg = 0x20;
        self.samples = si.g32(cfg + 8) as u16;
        self.retries = si.g32(cfg + 32).min(3);
        self.c172 = si.0[cfg + 172];
        self.c176 = si.0[cfg + 176];
        self.aec = si.g32(cfg + 456) > 0;
        self.must(ALGO, 0, Cmd::new(0x28))?;
        let mut group = Cmd::new(0x124);
        let dir = b"/data/vendor/goodix/";
        group.0[0x24..0x24 + dir.len()].copy_from_slice(dir);
        self.must(CORE, 0, group)?;
        self.must(CORE, 13, Cmd::new(0x20))?;
        self.sleep()
    }

    fn wakeup(&mut self) -> io::Result<()> {
        self.just(SENSOR, 9, Cmd::new(0x24).p8(0x21, 0xff))
    }

    fn sleep(&mut self) -> io::Result<()> {
        self.just(SENSOR, 8, Cmd::new(0x20))
    }

    /// Ids of the enrolled fingers.
    pub fn list(&mut self) -> io::Result<Vec<u32>> {
        let c = self.must(CORE, 7, Cmd::new(0x74))?;
        Ok((0..c.g32(0x20).min(10) as usize).map(|i| c.g32(0x4c + 4 * i)).collect())
    }

    pub fn remove(&mut self, finger: u32) -> io::Result<()> {
        self.must(CORE, 6, Cmd::new(0x7c).p32(0x24, finger)).map(drop)
    }

    /// op 1 = enrol, 2 = authenticate. The light must be on already.
    fn capture(&mut self, op: u32, retry: u32) -> io::Result<u32> {
        let mut c = Cmd::new(0x60).p32(0x20, retry).p32(0x24, op).p64(0x30, 1).p32(0x44, 1);
        if op == 1 {
            c = c.p32(0x3c, u32::from(self.c172 >> 1 & 1)).p32(0x4c, self.presses + 1);
        } else if retry > 0 {
            c = c.p32(0x3c, u32::from(self.c172 & 1));
        }
        match self.run(SENSOR, 3, &mut c)? {
            0 => self.run(SENSOR, 101, &mut Cmd::new(0x58).p64(0x20, 1).p8(0x28, u8::from(self.c176 >= 1))),
            r => Ok(r),
        }
    }

    fn before_press(&mut self) -> io::Result<()> {
        self.wakeup()?;
        if self.aec {
            self.just(SENSOR, 107, Cmd::new(0x24))?;
        }
        Ok(())
    }

    pub fn auth_start(&mut self) -> io::Result<()> {
        self.must(CORE, 1, Cmd::new(0x38)).map(drop)
    }

    /// One press, with the finger on the lit sensor. `still_down` allows a second try.
    pub fn auth_press(&mut self, mut still_down: impl FnMut() -> bool) -> io::Result<Auth> {
        self.before_press()?;
        let (mut r, mut finger, mut retry) = (0, 0, 0);
        for n in 0..=self.retries {
            retry = n;
            self.just(ALGO, 22, Cmd::new(0x38))?;
            r = self.capture(2, retry)?;
            if r != 0 {
                break;
            }
            let mut c = Cmd::new(0xf0).p32(0x20, retry).p32(0x28, 1).p8(0x5c, 2)
                .p64(0x90, 1).p8(0x98, 1).p32(0x9c, 30);
            r = self.run(ALGO, 2, &mut c)?;
            finger = c.g32(0x34);
            self.just(ALGO, 22, Cmd::new(0x38).p64(0x28, 1).p64(0x30, 1))?;
            if r != NOT_MATCH || !still_down() {
                break;
            }
        }
        self.just(CORE, 17, Cmd::new(0x38).p32(0x20, r).p32(0x24, finger).p32(0x28, retry))?;
        self.sleep()?;
        self.just(ALGO, 26, Cmd::new(0x20))?;
        Ok(auth_result(r, finger))
    }

    pub fn auth_end(&mut self) -> io::Result<()> {
        self.just(CORE, 8, Cmd::new(0x20))
    }

    pub fn enroll_start(&mut self) -> io::Result<()> {
        if let Some(dir) = Path::new(ENABLE_TEST).parent() {
            fs::create_dir_all(dir)?;
        }
        File::create(ENABLE_TEST)?.flush()?;
        self.presses = 0;
        self.must(CORE, 2, Cmd::new(0x28))?;
        self.must(CORE, 3, Cmd::new(0x70)).map(drop)
    }

    pub fn enroll_press(&mut self) -> io::Result<Enroll> {
        self.just(ALGO, 22, Cmd::new(0x38))?;
        self.before_press()?;
        let r = self.enroll_image();
        self.sleep()?;
        r
    }

    fn enroll_image(&mut self) -> io::Result<Enroll> {
        let r = self.capture(1, 0)?;
        if r != 0 {
            return Ok(Enroll::Bad(r));
        }
        self.presses += 1;
        let mut c = Cmd::new(0xb8).p16(0x2c, self.samples).p64(0x30, 1).p8(0x38, 1).p32(0x3c, 30);
        let r = self.run(ALGO, 1, &mut c)?;
        if r != 0 {
            return Ok(Enroll::Bad(r));
        }
        let (group, finger, mut left) = (c.g32(0x20), c.g32(0x24), c.g16(0x2c));
        if self.presses > 1 && c.0[0x88] >= 1 {
            let mut f = Cmd::new(0x2c).p32(0x20, group).p32(0x24, finger).p16(0x28, left);
            if self.run(ALGO, 24, &mut f)? == 0 {
                left = 0;
            }
        }
        if left == 0 {
            self.must(CORE, 9, Cmd::new(0x28).p32(0x20, group).p32(0x24, finger))?;
        } else if c.0[0xac] != 0 {
            // The app asks for the same request again, over the same image.
            self.run(ALGO, 1, &mut c)?;
        }
        self.just(ALGO, 29, Cmd::new(0x2c).p32(0x20, group).p32(0x24, finger).p16(0x28, 30).p16(0x2a, left))?;
        Ok(if left == 0 { Enroll::Saved(finger) } else { Enroll::Left(left.into()) })
    }

    pub fn enroll_end(&mut self) -> io::Result<()> {
        let _ = fs::remove_file(ENABLE_TEST);
        self.just(CORE, 8, Cmd::new(0x20))?;
        self.just(CORE, 4, Cmd::new(0x20))
    }
}

/// Only an explicit success, with a finger, counts as a match.
fn auth_result(r: u32, finger: u32) -> Auth {
    match (r, finger) {
        (0, 0) => Auth::Bad(0),
        (0, f) => Auth::Match(f),
        (NOT_MATCH, _) => Auth::NoMatch,
        (r, _) => Auth::Bad(r),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn match_needs_success_and_a_finger() {
        assert_eq!(auth_result(0, 7), Auth::Match(7));
        assert_eq!(auth_result(0, 0), Auth::Bad(0));
        assert_eq!(auth_result(NOT_MATCH, 7), Auth::NoMatch);
        assert_eq!(auth_result(1014, 7), Auth::Bad(1014));
    }

    #[test]
    fn fields_land_where_the_hal_puts_them() {
        let c = Cmd::new(0x30).p16(0x2c, 0x1234).p32(0x24, 0xdead_beef).p64(0x18, 1).p8(0x20, 9);
        assert_eq!((c.g16(0x2c), c.g32(0x24), c.0[0x18], c.0[0x20]), (0x1234, 0xdead_beef, 1, 9));
    }
}
