//! nx769j-fp-pam: a finger instead of the password for sudo. pam_exec runs it as root:
//!   -auth sufficient pam_exec.so quiet seteuid /usr/local/bin/nx769j-fp-pam
//! Exit 0 only when nx769j-fingerd says `match`; anything else and PAM goes on to the
//! password. Only for the phone's user, in a terminal of the phone itself (not ssh).
//!
//! The window (ask.qml, run as the user) shows the command and draws the light. It can say
//! `lit` and `cancel`, nothing more: the match goes from the service to this process.
//! Enter, Esc or Ctrl-C in the terminal also mean "the password".

use std::ffi::CString;
use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::fd::{AsRawFd, RawFd};
use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
use std::os::unix::net::{UnixListener, UnixStream};
use std::os::unix::process::CommandExt;
use std::process::{Child, Command, Stdio, exit};
use std::time::{Duration, Instant};

const SOCKET: &str = "/run/nx769j-fp/sock";
const WINDOW: &str = "/usr/local/share/nx769j-fp/ask.qml";
const UID: u32 = 1000;
/// Nobody puts a finger: the password.
const PATIENCE: Duration = Duration::from_secs(30);

/// Parent and name of a process.
fn parent(pid: u32) -> Option<(u32, String)> {
    let s = fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    let (open, close) = (s.find('(')?, s.rfind(')')?);
    let ppid = s[close + 1..].split_whitespace().nth(1)?.parse().ok()?;
    Some((ppid, s[open + 1..close].to_string()))
}

/// Started over ssh: whoever asks is not looking at the phone.
fn remote(mut pid: u32) -> bool {
    while pid > 1 {
        match parent(pid) {
            Some((_, name)) if name.starts_with("sshd") => return true,
            Some((up, _)) => pid = up,
            None => return true, // cannot tell
        }
    }
    false
}

/// What sudo was asked to run, on one line and without anything odd to show.
fn command(pid: u32) -> String {
    let raw = fs::read(format!("/proc/{pid}/cmdline")).unwrap_or_default();
    let words: Vec<String> = raw.split(|&b| b == 0).filter(|w| !w.is_empty())
        .map(|w| String::from_utf8_lossy(w).into_owned()).collect();
    tidy(&words.join(" "))
}

fn tidy(s: &str) -> String {
    // Also the marks that turn the text's direction around.
    let odd = |c: char| c.is_control() || matches!(c, '\u{200b}'..='\u{200f}' | '\u{2028}'..='\u{202e}' | '\u{2060}'..='\u{2069}' | '\u{feff}');
    let clean: String = s.chars().map(|c| if odd(c) { '\u{fffd}' } else { c }).collect();
    if clean.chars().count() <= 200 {
        return clean;
    }
    clean.chars().take(200).chain(['…']).collect()
}

/// The terminal without echo, so that a password typed by habit is not shown.
struct Tty {
    f: File,
    old: libc::termios,
}

impl Tty {
    fn open(path: &str) -> io::Result<Tty> {
        let f = OpenOptions::new().read(true).write(true).custom_flags(libc::O_NOCTTY | libc::O_NONBLOCK).open(path)?;
        let mut old: libc::termios = unsafe { std::mem::zeroed() };
        if unsafe { libc::tcgetattr(f.as_raw_fd(), &mut old) } != 0 {
            return Err(io::Error::last_os_error());
        }
        let mut raw = old;
        raw.c_lflag &= !(libc::ECHO | libc::ICANON | libc::ISIG);
        unsafe { libc::tcsetattr(f.as_raw_fd(), libc::TCSANOW, &raw) };
        Ok(Tty { f, old })
    }

    fn say(&self, text: &str) {
        let _ = (&self.f).write_all(text.as_bytes());
    }
}

impl Drop for Tty {
    fn drop(&mut self) {
        unsafe { libc::tcsetattr(self.f.as_raw_fd(), libc::TCSAFLUSH, &self.old) };
    }
}

/// The window's process and its socket. Dropping it closes the window.
struct Window {
    child: Child,
    path: String,
    l: UnixListener,
}

impl Window {
    fn open(cmd: &str) -> io::Result<Window> {
        let run = format!("/run/user/{UID}");
        let display = fs::read_dir(&run)?.flatten().map(|e| e.file_name().to_string_lossy().into_owned())
            .find(|n| n.starts_with("wayland-") && !n.ends_with(".lock"))
            .ok_or_else(|| io::Error::other("no session"))?;
        let user = nx769j_auth::pam::user_name(UID).ok_or_else(|| io::Error::other("no user"))?;
        let name = CString::new(user.as_str())?;
        // Root's directory: nobody else can put something else in this place.
        let path = format!("/run/nx769j-fp/ask-{}", std::process::id());
        let _ = fs::remove_file(&path);
        let l = UnixListener::bind(&path)?;
        l.set_nonblocking(true)?;
        std::os::unix::fs::chown(&path, Some(UID), Some(UID))?;
        fs::set_permissions(&path, fs::Permissions::from_mode(0o600))?;
        let mut c = Command::new("/usr/bin/qs");
        c.args(["-p", WINDOW]).env_clear()
            .env("PATH", "/usr/local/bin:/usr/bin").env("HOME", format!("/home/{user}")).env("USER", &user)
            .env("LANG", "es_ES.UTF-8").env("XDG_RUNTIME_DIR", &run).env("WAYLAND_DISPLAY", display)
            .env("NX769J_ASK_SOCKET", &path).env("NX769J_ASK_COMMAND", cmd)
            .current_dir("/").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
        unsafe {
            c.pre_exec(move || {
                if libc::initgroups(name.as_ptr(), UID) != 0 || libc::setresgid(UID, UID, UID) != 0
                    || libc::setresuid(UID, UID, UID) != 0 || libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL) != 0 {
                    return Err(io::Error::last_os_error());
                }
                Ok(())
            });
        }
        let child = c.spawn().inspect_err(|_| { let _ = fs::remove_file(&path); })?;
        Ok(Window { child, path, l })
    }
}

impl Drop for Window {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
        let _ = fs::remove_file(&self.path);
    }
}

/// A socket's lines, read when there is something.
#[derive(Default)]
struct Lines(Vec<u8>);

impl Lines {
    /// Reads once. None: the other side is gone.
    fn read(&mut self, mut s: &UnixStream) -> Option<Vec<String>> {
        let mut b = [0u8; 512];
        match s.read(&mut b) {
            Ok(0) => return None,
            Ok(n) => self.0.extend_from_slice(&b[..n]),
            Err(e) if matches!(e.kind(), io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted) => {}
            Err(_) => return None,
        }
        if self.0.len() > 4096 {
            return None;
        }
        let mut out = Vec::new();
        while let Some(end) = self.0.iter().position(|&c| c == b'\n') {
            let l: Vec<u8> = self.0.drain(..=end).collect();
            out.push(String::from_utf8_lossy(&l[..end]).into_owned());
        }
        Some(out)
    }
}

#[derive(Debug, PartialEq)]
enum Said {
    Match,
    /// Over, without a match.
    No,
    /// For the window.
    Show,
}

/// A line from the service. Only a whole `match ID` opens.
fn said(line: &str) -> Said {
    match line.split(' ').collect::<Vec<_>>()[..] {
        ["match", id] if id.parse::<u32>().is_ok() => Said::Match,
        ["ready" | "down" | "dark" | "nomatch" | "bad", ..] => Said::Show,
        _ => Said::No,
    }
}

fn ask(tty: &Tty, sudo: u32) -> io::Result<bool> {
    let service = UnixStream::connect(SOCKET)?;
    (&service).write_all(b"verify\n")?;
    let mut from_service = Lines::default();
    // Before opening anything: no finger enrolled, too many failures, or busy (locked phone).
    service.set_read_timeout(Some(Duration::from_secs(3)))?;
    let first = from_service.read(&service).unwrap_or_default();
    if first.is_empty() || first.iter().any(|l| said(l) != Said::Show) {
        if first.iter().any(|l| l == "locked") {
            tty.say("Huella bloqueada por fallos: usa la contraseña\r\n");
        }
        return Ok(false);
    }
    service.set_nonblocking(true)?;
    let mut window = Window::open(&command(sudo))?;
    tty.say("Apoya el dedo en el lector, o Intro para la contraseña\r\n");

    let mut ui: Option<(UnixStream, Lines)> = None;
    let mut last = first; // what the window has not seen yet
    let end = Instant::now() + PATIENCE;
    loop {
        let left = end.saturating_duration_since(Instant::now());
        if left.is_zero() || !matches!(window.child.try_wait(), Ok(None)) {
            return Ok(false);
        }
        let fd: RawFd = ui.as_ref().map_or(window.l.as_raw_fd(), |(s, _)| s.as_raw_fd());
        let mut p = [service.as_raw_fd(), tty.f.as_raw_fd(), fd]
            .map(|fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 });
        unsafe { libc::poll(p.as_mut_ptr(), 3, left.as_millis().min(1000) as i32) };
        if p[0].revents != 0 {
            let Some(lines) = from_service.read(&service) else { return Ok(false) };
            for l in lines {
                match said(&l) {
                    Said::Match => return Ok(true),
                    Said::No => {
                        if l == "locked" {
                            tty.say("Demasiados intentos: usa la contraseña\r\n");
                        }
                        return Ok(false);
                    }
                    Said::Show => match &ui {
                        Some((s, _)) => { let _ = (&*s).write_all(format!("{l}\n").as_bytes()); }
                        None => last.push(l),
                    },
                }
            }
        }
        if p[1].revents != 0 {
            let mut b = [0u8; 64];
            match (&tty.f).read(&mut b) {
                Ok(0) => return Ok(false),
                Ok(n) if b[..n].iter().any(|c| matches!(c, b'\r' | b'\n' | 3 | 27)) => return Ok(false),
                Ok(_) => {}
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => {}
                Err(_) => return Ok(false), // the terminal is gone
            }
        }
        if p[2].revents != 0 {
            match &mut ui {
                None => if let Ok((s, _)) = window.l.accept() {
                    s.set_nonblocking(true)?;
                    for l in last.drain(..) {
                        let _ = (&s).write_all(format!("{l}\n").as_bytes());
                    }
                    ui = Some((s, Lines::default()));
                },
                Some((s, lines)) => {
                    let Some(lines) = lines.read(s) else { return Ok(false) };
                    for l in lines {
                        match l.as_str() {
                            "lit" => (&service).write_all(b"lit\n")?,
                            "cancel" => return Ok(false),
                            _ => {}
                        }
                    }
                }
            }
        }
    }
}

fn main() {
    let env = |k: &str| std::env::var(k).unwrap_or_default();
    let sudo = std::os::unix::process::parent_id();
    // sudo killed (its terminal closed): nothing to wait for.
    unsafe { libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM) };
    let ours = env("PAM_TYPE") == "auth" && unsafe { libc::geteuid() } == 0
        && nx769j_auth::pam::user_name(UID).is_some_and(|u| u == env("PAM_USER") && u == env("PAM_RUSER"));
    let path = env("PAM_TTY");
    if !ours || !path.starts_with("/dev/pts/") || remote(sudo) {
        exit(1);
    }
    let ok = Tty::open(&path).and_then(|tty| ask(&tty, sudo));
    if let Err(e) = &ok {
        eprintln!("nx769j-fp-pam: {e}");
    }
    exit(i32::from(!ok.unwrap_or(false)));
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_whole_match_opens() {
        assert_eq!(said("match 1234567890"), Said::Match);
        for l in ["match", "match x", "match 1 2", "nomatch 4", "ok match", "locked", "error busy", ""] {
            assert_ne!(said(l), Said::Match, "{l}");
        }
        assert_eq!(said("ready 558 1858 94"), Said::Show);
        assert_eq!(said("locked"), Said::No);
    }

    #[test]
    fn the_command_cannot_play_tricks() {
        assert_eq!(tidy("sudo pacman -Syu"), "sudo pacman -Syu");
        assert_eq!(tidy("a\nb\u{202e}c\x1b"), "a\u{fffd}b\u{fffd}c\u{fffd}");
        assert_eq!(tidy(&"x".repeat(500)).chars().count(), 201);
    }

    #[test]
    fn finds_its_parents() {
        let me = std::process::id();
        assert_eq!(parent(me).unwrap().0, std::os::unix::process::parent_id());
    }
}
