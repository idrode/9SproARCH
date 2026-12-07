//! Set or remove the short PIN of the lock screen (nx769j-greeter --lock).
//!
//!     nx769j-pin          set or change the PIN (asks the password first)
//!     nx769j-pin --remove go back to unlocking with the password only
//!
//! The PIN only unlocks the screen of a session that is already open: login
//! after boot and sudo keep using the password. After 5 wrong PINs the lock
//! screen asks for the password. The PIN is stored hashed (scrypt) in
//! ~/.local/state/nx769j/pin, readable by the user only (nx769j-auth).

use nx769j_auth::{PAM_SERVICE, PinStore, pam};
use std::io::{self, IsTerminal};
use std::process::ExitCode;

fn ask(prompt: &str) -> Result<String, String> {
    rpassword::prompt_password(prompt).map_err(|e| e.to_string())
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
    let store = PinStore::new();

    let pw = ask(&format!("Contraseña de {user}: "))?;
    if !pam::authenticate(PAM_SERVICE, &user, &pw) {
        return Err("Contraseña incorrecta".into());
    }

    if remove {
        store.remove().map_err(|e| format!("nx769j-pin: {e}"))?;
        println!("PIN quitado: el bloqueo pedirá la contraseña.");
        return Ok(());
    }

    let pin = ask("PIN nuevo (4-8 cifras): ")?;
    if !(4..=8).contains(&pin.len()) || !pin.bytes().all(|b| b.is_ascii_digit()) {
        return Err("El PIN tiene que tener de 4 a 8 cifras".into());
    }
    if ask("Repite el PIN: ")? != pin {
        return Err("Los PIN no coinciden".into());
    }
    store.save(&pin).map_err(|e| format!("nx769j-pin: {e}"))?;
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
