//! nx769j-fp: enrol, check, list and delete fingers from a terminal (see nx769j-fingerd).

use std::io::{self, BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};

const SOCKET: &str = "/run/nx769j-fp/sock";
const LIGHT: &str = "/usr/local/share/nx769j-fp/light.qml";

/// The disc over the sensor: a small Quickshell window that follows two files.
struct Light {
    window: Child,
    dir: PathBuf,
}

impl Light {
    fn new(x: &str, y: &str, r: &str) -> io::Result<Light> {
        let dir = PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").ok_or_else(|| io::Error::other("no XDG_RUNTIME_DIR"))?)
            .join("nx769j-fp");
        std::fs::create_dir_all(&dir)?;
        std::fs::write(dir.join("disc"), format!("{x} {y} {r}\n"))?;
        std::fs::write(dir.join("text"), "\n\n\n")?;
        let window = Command::new("qs").args(["-p", LIGHT])
            .env("GF_DISC_FILE", dir.join("disc")).env("GF_STATUS_FILE", dir.join("text"))
            .stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn()?;
        Ok(Light { window, dir })
    }

    fn text(&self, big: &str, small: &str) {
        let tmp = self.dir.join("text.new");
        if std::fs::write(&tmp, format!("{big}\n{small}\n\n")).is_ok() {
            let _ = std::fs::rename(tmp, self.dir.join("text"));
        }
    }
}

impl Drop for Light {
    fn drop(&mut self) {
        let _ = self.window.kill();
        let _ = self.window.wait();
    }
}

fn talk(request: &str) -> io::Result<bool> {
    let mut s = UnixStream::connect(SOCKET).map_err(|e| io::Error::other(format!("{SOCKET}: {e}")))?;
    writeln!(s, "{request}")?;
    let mut light: Option<Light> = None;
    let show = |l: &Option<Light>, big: &str, small: &str| {
        println!("{big} {small}");
        if let Some(l) = l {
            l.text(big, small);
        }
    };
    for line in BufReader::new(s.try_clone()?).lines() {
        let line = line?;
        let w: Vec<&str> = line.split(' ').collect();
        match w[..] {
            ["ready", x, y, r] => {
                light = Some(Light::new(x, y, r)?);
                show(&light, "Apoya el dedo", "en el círculo");
            }
            ["down"] => writeln!(s, "lit")?, // the disc is always there
            ["dark"] => {}
            ["step", n] => show(&light, &format!("Quedan {n}"), "Levanta y mueve un poco el dedo"),
            ["bad", code] => show(&light, "Otra vez", &format!("Apoya la yema entera y firme ({code})")),
            ["nomatch", n] => show(&light, "No es tu dedo", &format!("Quedan {n} intentos")),
            ["match", id] => {
                println!("Reconocido (huella {id})");
                return Ok(true);
            }
            ["enrolled", id] => {
                println!("Huella guardada ({id})");
                return Ok(true);
            }
            ["locked"] => {
                println!("Demasiados fallos: nx769j-fp reset");
                return Ok(false);
            }
            ["ok", ..] => {
                println!("{}", line.strip_prefix("ok").unwrap_or_default().trim());
                return Ok(true);
            }
            _ => {
                eprintln!("{line}");
                return Ok(false);
            }
        }
    }
    Err(io::Error::other("the service went away"))
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let request = match args.iter().map(String::as_str).collect::<Vec<_>>()[..] {
        ["enroll"] if unsafe { libc::getuid() } != 0 => match rpassword::prompt_password("Contraseña: ") {
            Ok(p) => format!("enroll {p}"),
            Err(e) => {
                eprintln!("{e}");
                std::process::exit(1);
            }
        },
        ["delete", id] => format!("delete {id}"),
        [w @ ("enroll" | "verify" | "list" | "status" | "reset")] => w.to_string(),
        _ => {
            eprintln!("nx769j-fp enroll | verify | list | delete ID | status | reset");
            std::process::exit(2);
        }
    };
    match talk(&request) {
        Ok(ok) => std::process::exit(i32::from(!ok)),
        Err(e) => {
            eprintln!("{e}");
            std::process::exit(1);
        }
    }
}
