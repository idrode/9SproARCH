//! What nx769j-pin and nx769j-greeter share: the PAM check and the lock
//! screen PIN (scrypt hash in ~/.local/state/nx769j/pin, failure counter
//! in pin-fails, length in pin-len).

pub mod pam;

use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::PathBuf;

/// PAM service of the lock screen and of nx769j-pin.
pub const PAM_SERVICE: &str = "nx769j-lock";
/// Wrong PINs before only the password works.
pub const PIN_MAX_FAILS: u32 = 5;

const LOG_N: u8 = 14; // N = 2^14, r = 8, p = 1, 32 bytes (hashlib.scrypt as before)
const R: u32 = 8;
const P: u32 = 1;

#[derive(Clone)]
pub struct PinStore {
    pub dir: PathBuf,
}

impl PinStore {
    /// ~/.local/state/nx769j of the user running this.
    pub fn new() -> Self {
        let home = std::env::var_os("HOME").unwrap_or_default();
        PinStore { dir: PathBuf::from(home).join(".local/state/nx769j") }
    }

    pub fn pin_file(&self) -> PathBuf {
        self.dir.join("pin")
    }

    fn fails_file(&self) -> PathBuf {
        self.dir.join("pin-fails")
    }

    pub fn fails(&self) -> u32 {
        fs::read_to_string(self.fails_file()).ok()
            .and_then(|s| s.trim().parse().ok()).unwrap_or(0)
    }

    pub fn set_fails(&self, n: u32) {
        let _ = if n == 0 {
            remove_if_there(&self.fails_file())
        } else {
            fs::DirBuilder::new().recursive(true).mode(0o700).create(&self.dir)
                .and_then(|_| fs::write(self.fails_file(), format!("{n}\n")))
        };
    }

    /// A PIN is set and not blocked by too many failures.
    pub fn usable(&self) -> bool {
        self.pin_file().is_file() && self.fails() < PIN_MAX_FAILS
    }

    /// Ok when the PIN matches, else the text to show. Counts failures.
    pub fn check(&self, pin: &str) -> Result<(), String> {
        match fs::read_to_string(self.pin_file()).ok().and_then(|s| verify(s.trim(), pin)) {
            None => Err("PIN no disponible: usa la contraseña".into()),
            Some(true) => {
                self.set_fails(0);
                let _ = self.save_len(pin);
                Ok(())
            }
            Some(false) => {
                let fails = self.fails() + 1;
                self.set_fails(fails);
                let left = PIN_MAX_FAILS.saturating_sub(fails);
                if left == 0 {
                    Err("Demasiados intentos: usa la contraseña".into())
                } else {
                    Err(format!("PIN incorrecto (quedan {left} intentos)"))
                }
            }
        }
    }

    /// Saves a new PIN (0600, atomically) and clears the failures.
    pub fn save(&self, pin: &str) -> io::Result<()> {
        fs::DirBuilder::new().recursive(true).mode(0o700).create(&self.dir)?;
        let tmp = self.dir.join("pin.new");
        let mut f = OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&tmp)?;
        writeln!(f, "{}", hash(pin)?)?;
        f.sync_all()?;
        fs::rename(&tmp, self.pin_file())?;
        self.save_len(pin)?;
        self.set_fails(0);
        Ok(())
    }

    fn len_file(&self) -> PathBuf {
        self.dir.join("pin-len")
    }

    /// The salt of the PIN in use: tells one PIN from the next.
    fn salt(&self) -> Option<String> {
        fs::read_to_string(self.pin_file()).ok()?.trim().split('$').nth(4).map(String::from)
    }

    /// How long the PIN is, so the lock screen can check it without an OK
    /// key. Not in the PIN file: learnt each time a PIN is right, and void
    /// once the PIN changes (the salt no longer matches).
    pub fn pin_len(&self) -> Option<usize> {
        let text = fs::read_to_string(self.len_file()).ok()?;
        let (len, salt) = text.trim().split_once('$')?;
        (Some(salt) == self.salt().as_deref()).then(|| len.parse().ok())?
    }

    fn save_len(&self, pin: &str) -> io::Result<()> {
        let n = pin.chars().count();
        if self.pin_len() == Some(n) {
            return Ok(());
        }
        let salt = self.salt().ok_or(io::ErrorKind::NotFound)?;
        let mut f = OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(self.len_file())?;
        writeln!(f, "{n}${salt}")
    }

    /// Back to the password only.
    pub fn remove(&self) -> io::Result<()> {
        remove_if_there(&self.len_file())?;
        remove_if_there(&self.pin_file())?;
        remove_if_there(&self.fails_file())
    }
}

impl Default for PinStore {
    fn default() -> Self {
        Self::new()
    }
}

fn remove_if_there(p: &PathBuf) -> io::Result<()> {
    match fs::remove_file(p) {
        Err(e) if e.kind() != io::ErrorKind::NotFound => Err(e),
        _ => Ok(()),
    }
}

pub fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

fn unhex(s: &str) -> Option<Vec<u8>> {
    if s.len() % 2 != 0 {
        return None;
    }
    (0..s.len()).step_by(2).map(|i| u8::from_str_radix(s.get(i..i + 2)?, 16).ok()).collect()
}

/// `scrypt$N$r$p$salt_hex$hash_hex` with a new random salt.
pub fn hash(pin: &str) -> io::Result<String> {
    let mut salt = [0u8; 16];
    File::open("/dev/urandom")?.read_exact(&mut salt)?;
    let params = scrypt::Params::new(LOG_N, R, P, 32).map_err(|e| io::Error::other(e.to_string()))?;
    let mut h = [0u8; 32];
    scrypt::scrypt(pin.as_bytes(), &salt, &params, &mut h).map_err(|e| io::Error::other(e.to_string()))?;
    Ok(format!("scrypt${}${R}${P}${}${}", 1u32 << LOG_N, hex(&salt), hex(&h)))
}

/// Does `pin` match a stored hash? None when the hash cannot be read.
pub fn verify(stored: &str, pin: &str) -> Option<bool> {
    let f: Vec<&str> = stored.split('$').collect();
    let [kind, n, r, p, salt, want] = f.as_slice() else { return None };
    if *kind != "scrypt" {
        return None;
    }
    let n: u64 = n.parse().ok()?;
    if !n.is_power_of_two() || n < 2 {
        return None;
    }
    let (salt, want) = (unhex(salt)?, unhex(want)?);
    let params = scrypt::Params::new(n.trailing_zeros() as u8, r.parse().ok()?, p.parse().ok()?, want.len()).ok()?;
    let mut got = vec![0u8; want.len()];
    scrypt::scrypt(pin.as_bytes(), &salt, &params, &mut got).ok()?;
    // Constant time, like hmac.compare_digest.
    Some(got.iter().zip(&want).fold(0u8, |acc, (a, b)| acc | (a ^ b)) == 0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn same_as_python_hashlib() {
        // python3 -c 'import hashlib; print(hashlib.scrypt(b"1234",
        //   salt=bytes(16), n=2**14, r=8, p=1, dklen=32).hex())'
        let want = include_str!("../tests/scrypt-1234.hex").trim();
        let stored = format!("scrypt$16384$8$1${}${want}", hex(&[0u8; 16]));
        assert_eq!(verify(&stored, "1234"), Some(true));
        assert_eq!(verify(&stored, "1235"), Some(false));
        assert_eq!(verify("garbage", "1234"), None);
    }

    #[test]
    fn length_follows_the_pin() {
        let dir = std::env::temp_dir().join(format!("nx769j-auth-test-{}", std::process::id()));
        let store = PinStore { dir: dir.clone() };
        store.save("123456").unwrap();
        assert_eq!(store.pin_len(), Some(6));
        // a PIN changed by a program that knows nothing of pin-len
        fs::write(store.pin_file(), hash("4321").unwrap()).unwrap();
        assert_eq!(store.pin_len(), None);
        assert!(store.check("1234").is_err());
        assert_eq!(store.pin_len(), None);
        assert!(store.check("4321").is_ok());
        assert_eq!(store.pin_len(), Some(4));
        store.remove().unwrap();
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn round_trip() {
        let h = hash("0000").unwrap();
        assert_eq!(verify(&h, "0000"), Some(true));
        assert_eq!(verify(&h, "1111"), Some(false));
    }
}
