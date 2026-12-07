//! Set or remove the short PIN of the lock screen (nx769j-greeter --lock).
//!
//!     nx769j-pin          set or change the PIN (asks the password first)
//!     nx769j-pin --remove go back to unlocking with the password only
//!
//! The PIN only unlocks the screen of a session that is already open: login
//! after boot and sudo keep using the password. After 5 wrong PINs the lock
//! screen asks for the password. The PIN is stored hashed (scrypt) in
//! ~/.local/state/nx769j/pin, readable by the user only, as
//! `scrypt$N$r$p$salt_hex$hash_hex` (what nx769j-greeter checks).

mod pam;

use std::fs::{self, File, OpenOptions};
use std::io::{self, IsTerminal, Read, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::PathBuf;
use std::process::ExitCode;

const PAM_SERVICE: &str = "nx769j-lock";
const LOG_N: u8 = 14; // N = 2^14, r = 8, p = 1, 32 bytes: as the Python tool
const R: u32 = 8;
const P: u32 = 1;

fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

fn hash_pin(pin: &str) -> io::Result<String> {
    let mut salt = [0u8; 16];
    File::open("/dev/urandom")?.read_exact(&mut salt)?;
    let params = scrypt::Params::new(LOG_N, R, P, 32).map_err(|e| io::Error::other(e.to_string()))?;
    let mut h = [0u8; 32];
    scrypt::scrypt(pin.as_bytes(), &salt, &params, &mut h).map_err(|e| io::Error::other(e.to_string()))?;
    Ok(format!("scrypt${}${R}${P}${}${}", 1u32 << LOG_N, hex(&salt), hex(&h)))
}

fn remove_if_there(p: &PathBuf) -> io::Result<()> {
    match fs::remove_file(p) {
        Err(e) if e.kind() != io::ErrorKind::NotFound => Err(e),
        _ => Ok(()),
    }
}

fn ask(prompt: &str) -> io::Result<String> {
    rpassword::prompt_password(prompt)
}

fn run() -> Result<(), String> {
    if unsafe { libc::geteuid() } == 0 {
        return Err("nx769j-pin: run it as your user, not as root:\n  su - <user> -c nx769j-pin".into());
    }
    let remove = std::env::args().skip(1).any(|a| a == "--remove");
    if !io::stdin().is_terminal() {
        return Err("nx769j-pin: run it in a terminal".into());
    }
    let user = pam::current_user().ok_or("nx769j-pin: who am I?")?;
    let home = std::env::var_os("HOME").ok_or("nx769j-pin: no HOME")?;
    let state = PathBuf::from(home).join(".local/state/nx769j");
    let pin_file = state.join("pin");
    let fails_file = state.join("pin-fails");

    let pw = ask(&format!("Contraseña de {user}: ")).map_err(|e| e.to_string())?;
    if !pam::authenticate(PAM_SERVICE, &user, &pw) {
        return Err("Contraseña incorrecta".into());
    }

    if remove {
        for f in [&pin_file, &fails_file] {
            remove_if_there(f).map_err(|e| format!("{}: {e}", f.display()))?;
        }
        println!("PIN quitado: el bloqueo pedirá la contraseña.");
        return Ok(());
    }

    let pin = ask("PIN nuevo (4-8 cifras): ").map_err(|e| e.to_string())?;
    if !(4..=8).contains(&pin.len()) || !pin.bytes().all(|b| b.is_ascii_digit()) {
        return Err("El PIN tiene que tener de 4 a 8 cifras".into());
    }
    if ask("Repite el PIN: ").map_err(|e| e.to_string())? != pin {
        return Err("Los PIN no coinciden".into());
    }

    let save = || -> io::Result<()> {
        fs::DirBuilder::new().recursive(true).mode(0o700).create(&state)?;
        let tmp = state.join("pin.new");
        let mut f = OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&tmp)?;
        writeln!(f, "{}", hash_pin(&pin)?)?;
        f.sync_all()?;
        fs::rename(&tmp, &pin_file)?;
        remove_if_there(&fails_file)
    };
    save().map_err(|e| format!("nx769j-pin: {e}"))?;
    println!("PIN guardado. Desbloquea con él; la contraseña sigue para iniciar sesión y sudo.");
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("{e}");
            ExitCode::FAILURE
        }
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn same_as_python_hashlib() {
        // python3 -c 'import hashlib; print(hashlib.scrypt(b"1234",
        //   salt=bytes(16), n=2**14, r=8, p=1, dklen=32).hex())'
        let params = scrypt::Params::new(14, 8, 1, 32).unwrap();
        let mut h = [0u8; 32];
        scrypt::scrypt(b"1234", &[0u8; 16], &params, &mut h).unwrap();
        assert_eq!(super::hex(&h), include_str!("../tests/scrypt-1234.hex").trim());
    }
}
