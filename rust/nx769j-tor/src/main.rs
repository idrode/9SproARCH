//! Firefox for Android (Droidloom) through Tor, for the quick settings' button.
//!
//! `nx769j-tor run` is nx769j-tor.service: it starts tor, puts the firewall
//! rules and follows Droidloom's restarts and Firefox's reinstalls. What it
//! is doing goes to /run/nx769j-tor/state, read by the shell (Tor.qml).
//!
//! What goes through Tor: every TCP connection of Firefox, and the DNS of all
//! of Android (netd asks for every app, so it cannot be told apart). Firefox's
//! UDP and IPv6 are refused: Tor does not carry them.
//!
//! Two rule sets, both in a table `inet nx769j_tor`:
//!   - inside Droidloom's network namespace, where the app's user id is known,
//!     each packet gets a DSCP label: TOR or CLEAR;
//!   - on the host, TOR goes to tor and CLEAR goes out as always, its label
//!     taken off. Tor needs the redirection here: it asks the host's conntrack
//!     for the original destination.
//!
//! Nothing leaks when a piece is missing: a packet without a label does not
//! leave the host, so a Droidloom that has just started has no network until
//! its rules are there; and with tor dead, the redirection leads nowhere.

use std::ffi::CString;
use std::fmt::Write as _;
use std::fs::{self, File};
use std::io::{self, Read, Write};
use std::net::{Ipv4Addr, SocketAddr, ToSocketAddrs, UdpSocket};
use std::os::fd::{AsRawFd, RawFd};
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::os::unix::process::CommandExt;
use std::process::{Child, ChildStdout, Command, ExitCode, Stdio};
use std::time::{Duration, Instant};

const IFACE: &str = "dlh1000";
const NETNS_DIR: &str = "/run/netns";
const NETNS: &str = "/run/netns/droidloom-u1000";
const ANDROID_SYSTEM: &str = "/var/lib/droidloom/users/1000/data/data/system";
const FIREFOX: &str = "org.mozilla.firefox";
const RUN: &str = "/run/nx769j-tor";
const DATA: &str = "/var/lib/nx769j-tor";
const TRANS_PORT: u16 = 9040;
const DNS_PORT: u16 = 9053;
// DSCP values of the "local use" pool: nobody else gives them a meaning
const TOR: u8 = 47;
const CLEAR: u8 = 43;

type Res<T> = Result<T, String>;

// ── The rules ───────────────────────────────────────────────────────────

/// Replaces the whole table in one transaction: there is no moment without it.
const RESET: &str = "add table inet nx769j_tor\ndelete table inet nx769j_tor\n";

fn host_rules(addr: Option<Ipv4Addr>) -> String {
    let mut s = String::from(RESET);
    s += "table inet nx769j_tor {\n";
    if let Some(a) = addr {
        let _ = write!(
            s,
            "  chain from_cell {{
    type nat hook prerouting priority dstnat - 10; policy accept;
    iifname {IFACE} udp dport 53 dnat ip to {a}:{DNS_PORT}
    iifname {IFACE} tcp dport 53 dnat ip to {a}:{TRANS_PORT}
    iifname {IFACE} ip dscp {TOR} meta l4proto tcp dnat ip to {a}:{TRANS_PORT}
  }}
  chain to_tor {{
    type filter hook input priority filter - 10; policy accept;
    iifname != {IFACE} ip daddr {a} meta l4proto {{ tcp, udp }} th dport {{ {TRANS_PORT}, {DNS_PORT} }} drop
  }}
"
        );
    }
    // What was redirected does not pass here: Firefox's or DNS here is a leak
    // (a connection from before the button).
    let _ = write!(
        s,
        "  chain leaving {{
    type filter hook forward priority filter - 10; policy accept;
    iifname != {IFACE} accept
    ip dscp {TOR} meta l4proto tcp reject with tcp reset
    meta l4proto {{ tcp, udp }} th dport 53 drop
    ip dscp {CLEAR} ip dscp set 0 accept
    drop
  }}
}}
"
    );
    s
}

/// 0 and 1051 (AID_DNS): netd, which asks the DNS for every app. Encrypted (TLS,
/// 853, or HTTPS, 443) it would reach Google or Cloudflare, who know no .onion:
/// refused at once, it asks on port 53, which is tor's.
fn cell_rules(firefox: u32) -> String {
    format!(
        "{RESET}table inet nx769j_tor {{
  chain label {{
    type filter hook output priority mangle; policy accept;
    oifname lo accept
    udp dport 53 ip dscp set {CLEAR} accept
    meta skuid {{ 0, 1051 }} tcp dport {{ 443, 853 }} reject with tcp reset
    meta skuid {{ 0, 1051, {firefox} }} meta nfproto ipv4 meta l4proto tcp ip dscp set {TOR} accept
    meta skuid {firefox} reject
    meta skuid {{ 0, 1051 }} meta l4proto udp reject
    meta nfproto ipv4 ip dscp set {CLEAR}
  }}
}}
"
    )
}

fn nft(in_cell: bool, rules: &str) -> Res<()> {
    let mut cmd = if in_cell {
        let mut c = Command::new("nsenter");
        c.arg(format!("--net={NETNS}")).arg("nft");
        c
    } else {
        Command::new("nft")
    };
    let mut child = cmd
        .args(["-f", "-"])
        .stdin(Stdio::piped())
        .spawn()
        .map_err(|e| format!("nft: {e}"))?;
    // dropped at the end of the statement, so nft sees the end of its input
    let sent = child.stdin.take().unwrap().write_all(rules.as_bytes());
    let status = child.wait().map_err(|e| format!("nft: {e}"))?;
    if sent.is_err() || !status.success() {
        return Err(format!("nft failed ({})", if in_cell { "Droidloom" } else { "host" }));
    }
    Ok(())
}

// ── Droidloom's own firewall ────────────────────────────────────────────

/// Droidloom drops whatever Android sends to the host itself, and tor is there.
/// An accept in our table does not undo a drop in another one, so the pass goes
/// in its chain, only for what our redirection sent to tor.
const PASS: &str = "nx769j-tor";

#[derive(Debug, PartialEq)]
struct Wall {
    table: String,
    chain: String,
    /// handle of our pass, if it is there
    pass: Option<u32>,
}

/// The input chains that drop what comes from Droidloom, in `nft -a list ruleset`.
fn walls_in(ruleset: &str) -> Vec<Wall> {
    let mut found = Vec::new();
    let (mut table, mut chain) = (String::new(), String::new());
    let (mut input, mut drops, mut pass) = (false, false, None);
    for line in ruleset.lines().map(str::trim) {
        let mut w = line.split_whitespace();
        match w.next() {
            Some("table") => table = w.take(2).collect::<Vec<_>>().join(" "),
            Some("chain") => {
                chain = w.next().unwrap_or("").into();
                (input, drops, pass) = (false, false, None);
            }
            Some("}") => {
                if input && drops && !table.ends_with(" nx769j_tor") {
                    found.push(Wall { table: table.clone(), chain: chain.clone(), pass });
                }
                input = false;
            }
            _ if line.contains(" hook input ") => input = true,
            _ => {
                let (rule, handle) = line.rsplit_once(" # handle ").unwrap_or((line, ""));
                if rule.contains(&format!("comment \"{PASS}\"")) {
                    pass = handle.parse().ok();
                } else if rule.starts_with(&format!("iifname \"{IFACE}\"")) && rule.ends_with(" drop") {
                    drops = true;
                }
            }
        }
    }
    found
}

fn walls() -> Res<Vec<Wall>> {
    let out = Command::new("nft").args(["-a", "list", "ruleset"]).output().map_err(|e| format!("nft: {e}"))?;
    if !out.status.success() {
        return Err("nft failed (list)".into());
    }
    Ok(walls_in(&String::from_utf8_lossy(&out.stdout)))
}

fn open_walls(a: Ipv4Addr) -> Res<()> {
    let mut s = String::new();
    for w in walls()?.iter().filter(|w| w.pass.is_none()) {
        let _ = writeln!(
            s,
            "insert rule {} {} iifname \"{IFACE}\" ct status dnat ip daddr {a} meta l4proto {{ tcp, udp }} th dport {{ {TRANS_PORT}, {DNS_PORT} }} accept comment \"{PASS}\"",
            w.table, w.chain
        );
    }
    if s.is_empty() { Ok(()) } else { nft(false, &s) }
}

fn close_walls() -> Res<()> {
    let mut s = String::new();
    for w in walls()? {
        if let Some(h) = w.pass {
            let _ = writeln!(s, "delete rule {} {} handle {h}", w.table, w.chain);
        }
    }
    if s.is_empty() { Ok(()) } else { nft(false, &s) }
}

// ── What the system looks like now ──────────────────────────────────────

/// "org.mozilla.firefox 10104 0 /data/..." in Android's packages.list
fn uid_in(list: &str) -> Option<u32> {
    list.lines().find_map(|l| {
        let mut w = l.split(' ');
        (w.next() == Some(FIREFOX)).then(|| w.next()?.parse().ok())?
    })
}

fn firefox_uid() -> Option<u32> {
    uid_in(&fs::read_to_string(format!("{ANDROID_SYSTEM}/packages.list")).ok()?)
}

/// The host's address on Droidloom's link.
fn host_addr() -> Option<Ipv4Addr> {
    let mut found = None;
    unsafe {
        let mut list = std::ptr::null_mut();
        if libc::getifaddrs(&mut list) != 0 {
            return None;
        }
        let mut p = list;
        while !p.is_null() {
            let i = &*p;
            if !i.ifa_addr.is_null()
                && i32::from((*i.ifa_addr).sa_family) == libc::AF_INET
                && std::ffi::CStr::from_ptr(i.ifa_name).to_bytes() == IFACE.as_bytes()
            {
                let a = &*(i.ifa_addr as *const libc::sockaddr_in);
                found = Some(Ipv4Addr::from(u32::from_be(a.sin_addr.s_addr)));
            }
            p = i.ifa_next;
        }
        libc::freeifaddrs(list);
    }
    found
}

type NetnsId = (u64, i64, i64);

/// Which namespace is mounted there: another one after a restart (its number
/// can come back, the time of the folder does not). The empty
/// file it is mounted on is not one yet.
fn netns_id() -> Option<NetnsId> {
    let m = fs::metadata(NETNS).ok()?;
    let dir = fs::metadata(NETNS_DIR).ok()?;
    (m.dev() != dir.dev()).then(|| (m.ino(), dir.mtime(), dir.mtime_nsec()))
}

// ── tor ─────────────────────────────────────────────────────────────────

struct Tor {
    child: Child,
    out: ChildStdout,
    partial: Vec<u8>,
}

fn torrc(addr: Ipv4Addr) -> String {
    format!(
        "User tor
DataDirectory {DATA}
SocksPort 0
TransPort {addr}:{TRANS_PORT}
DNSPort {addr}:{DNS_PORT}
AutomapHostsOnResolve 1
VirtualAddrNetworkIPv4 10.192.0.0/10
DormantCanceledByStartup 1
ReducedConnectionPadding 1
AvoidDiskWrites 1
Log notice stdout
"
    )
}

fn tor_ids() -> Res<(u32, u32)> {
    let passwd = fs::read_to_string("/etc/passwd").map_err(|e| e.to_string())?;
    passwd
        .lines()
        .find_map(|l| {
            let f: Vec<_> = l.split(':').collect();
            (f.first() == Some(&"tor")).then(|| Some((f.get(2)?.parse().ok()?, f.get(3)?.parse().ok()?)))?
        })
        .ok_or_else(|| "no user tor: is the package installed?".into())
}

fn start_tor(addr: Ipv4Addr) -> Res<Tor> {
    let (uid, gid) = tor_ids()?;
    let err = |e: io::Error| format!("tor: {e}");
    fs::create_dir_all(DATA).map_err(err)?;
    fs::set_permissions(DATA, fs::Permissions::from_mode(0o700)).map_err(err)?;
    std::os::unix::fs::chown(DATA, Some(uid), Some(gid)).map_err(err)?;
    let conf = format!("{RUN}/torrc");
    fs::write(&conf, torrc(addr)).map_err(err)?;
    // --defaults-torrc: without the package's own settings
    let mut child = Command::new("tor")
        .args(["--defaults-torrc", "/dev/null", "-f", &conf])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .spawn()
        .map_err(err)?;
    let out = child.stdout.take().unwrap();
    Ok(Tor { child, out, partial: Vec::new() })
}

/// "... [notice] Bootstrapped 45% (requesting_descriptors): ..." -> 45
fn bootstrapped(line: &str) -> Option<u8> {
    line.split_once("Bootstrapped ")?.1.split_once('%')?.0.parse().ok()
}

// ── The service ─────────────────────────────────────────────────────────

/// "waiting", "connecting <percent>", "on" or "error <why>"
fn publish(last: &mut String, state: String) {
    if *last == state {
        return;
    }
    println!("{state}");
    let tmp = format!("{RUN}/state.new");
    let done = fs::write(&tmp, format!("{state}\n"))
        .and_then(|()| fs::set_permissions(&tmp, fs::Permissions::from_mode(0o644)))
        .and_then(|()| fs::rename(&tmp, format!("{RUN}/state")));
    if let Err(e) = done {
        eprintln!("state: {e}");
    }
    *last = state;
}

fn watch(fd: RawFd, dir: &str) -> bool {
    let path = CString::new(dir).unwrap();
    let mask = libc::IN_CREATE | libc::IN_DELETE | libc::IN_MOVED_TO | libc::IN_CLOSE_WRITE;
    unsafe { libc::inotify_add_watch(fd, path.as_ptr(), mask) >= 0 }
}

fn run() -> Res<()> {
    fs::create_dir_all(RUN).map_err(|e| e.to_string())?;
    let ino = unsafe { libc::inotify_init1(libc::IN_NONBLOCK | libc::IN_CLOEXEC) };
    if ino < 0 {
        return Err(format!("inotify: {}", io::Error::last_os_error()));
    }
    let mut last = String::new();
    let mut tor: Option<Tor> = None;
    let mut percent = 0u8;
    let mut uid = None;
    // what the rules in place were made for
    let mut host_done: Option<Option<Ipv4Addr>> = None;
    let mut cell_done: Option<(NetnsId, u32)> = None;
    // Droidloom makes its firewall again when it restarts, before or after its
    // namespace: look for a while after each change
    let mut walled = false;
    let mut settled: Option<(Option<NetnsId>, Instant)> = None;

    loop {
        // a watch on something already watched changes nothing
        let watching = watch(ino, NETNS_DIR) & watch(ino, ANDROID_SYSTEM);
        // gone for a moment while it is reinstalled: the old one still counts
        uid = firefox_uid().or(uid);
        let addr = host_addr();
        let ns = netns_id();
        let mut retry = !watching;
        let mut problem = None;

        if uid.is_none() {
            let list = fs::metadata(format!("{ANDROID_SYSTEM}/packages.list"));
            problem = Some(match list {
                Ok(_) => "Firefox no está instalado".to_string(),
                Err(e) => format!("no se puede leer la lista de apps de Android: {e}"),
            });
        } else {
            // the host first: from here on, what has no label does not leave
            if host_done != Some(addr) && (addr.is_some() || host_done.is_none()) {
                match nft(false, &host_rules(addr)) {
                    Ok(()) => host_done = Some(addr),
                    Err(e) => problem = Some(e),
                }
            }
            if let (Some(n), Some(u), true) = (ns, uid, host_done.is_some())
                && cell_done != Some((n, u))
            {
                match nft(true, &cell_rules(u)) {
                    Ok(()) => cell_done = Some((n, u)),
                    Err(e) => problem = Some(e),
                }
            }
            if settled.is_none_or(|(n, _)| n != ns) {
                settled = Some((ns, Instant::now()));
            }
            if let (Some(a), Some((_, since))) = (addr, settled)
                && (since.elapsed() < Duration::from_secs(15) || !walled)
            {
                match open_walls(a) {
                    Ok(()) => walled = true,
                    Err(e) => {
                        walled = false;
                        problem = Some(e);
                    }
                }
                retry |= since.elapsed() < Duration::from_secs(15);
            }
            if let (Some(a), None) = (addr, &tor) {
                percent = 0;
                match start_tor(a) {
                    Ok(t) => tor = Some(t),
                    Err(e) => problem = Some(e),
                }
            }
            // Droidloom is on its way up: the address comes after the namespace
            retry |= ns.is_some() && addr.is_none();
            retry |= ns.is_none() && addr.is_some();
        }
        let ready = addr.is_some() && ns.is_some() && cell_done.map(|c| c.0) == ns;
        retry |= problem.is_some();
        publish(
            &mut last,
            match problem {
                Some(p) => format!("error {p}"),
                None if !ready => "waiting".into(),
                None if percent < 100 => format!("connecting {percent}"),
                None => "on".into(),
            },
        );

        let mut fds = [
            libc::pollfd { fd: ino, events: libc::POLLIN, revents: 0 },
            libc::pollfd {
                fd: tor.as_ref().map_or(-1, |t| t.out.as_raw_fd()),
                events: libc::POLLIN,
                revents: 0,
            },
        ];
        unsafe { libc::poll(fds.as_mut_ptr(), 2, if retry { 500 } else { -1 }) };
        if fds[0].revents != 0 {
            let mut buf = [0u8; 4096];
            while unsafe { libc::read(ino, buf.as_mut_ptr().cast(), buf.len()) } > 0 {}
        }
        if fds[1].revents != 0
            && let Some(t) = &mut tor
        {
            let mut buf = [0u8; 4096];
            let n = t.out.read(&mut buf).unwrap_or(0);
            t.partial.extend_from_slice(&buf[..n]);
            while let Some(end) = t.partial.iter().position(|b| *b == b'\n') {
                let line: Vec<u8> = t.partial.drain(..=end).collect();
                let line = String::from_utf8_lossy(&line);
                eprint!("tor: {line}");
                if let Some(p) = bootstrapped(&line) {
                    percent = p;
                }
            }
            if n == 0 {
                // tor is gone; Firefox stays without network until the next one
                let status = t.child.wait();
                eprintln!("tor ended: {status:?}");
                tor = None;
                percent = 0;
                publish(&mut last, "connecting 0".into());
                std::thread::sleep(Duration::from_secs(2));
            }
        }
    }
}

/// ExecStopPost: the rules go only when it was turned off, not when it failed.
fn cleanup() -> Res<()> {
    if std::env::var("SERVICE_RESULT").is_ok_and(|r| r != "success") {
        eprintln!("it failed: the rules stay, Firefox has no network");
        return Ok(());
    }
    // Droidloom's first: until the host's go, what has no label does not leave
    let cell = if netns_id().is_some() { nft(true, RESET) } else { Ok(()) };
    let host = nft(false, RESET);
    close_walls().and(host).and(cell)
}

// ── `check`, for the installer: does it do what it says? ────────────────

fn is_tor(ip: SocketAddr, uid: u32) -> Res<bool> {
    let host = "check.torproject.org";
    let out = Command::new("curl")
        .args(["-sS", "-m", "60", "--noproxy", "*", "--resolve", &format!("{host}:443:{}", ip.ip())])
        .arg(format!("https://{host}/api/ip"))
        .uid(uid)
        .gid(uid)
        .output()
        .map_err(|e| format!("curl: {e}"))?;
    let text = String::from_utf8_lossy(&out.stdout);
    if text.contains("\"IsTor\":true") {
        Ok(true)
    } else if text.contains("\"IsTor\":false") {
        Ok(false)
    } else {
        Err(String::from_utf8_lossy(&out.stderr).trim().to_string())
    }
}

/// Asks 1.1.1.1 for a .onion name: only tor has an answer, one of its own
/// made-up addresses (10.192.0.0/10).
fn dns_is_tor() -> io::Result<bool> {
    let name = "duckduckgogg42xjoc72x3sjasowoarfbgcmvfimaftt6twagswzczad.onion";
    let mut q = vec![0x4e, 0x58, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0];
    for part in name.split('.') {
        q.push(part.len() as u8);
        q.extend_from_slice(part.as_bytes());
    }
    q.extend_from_slice(&[0, 0, 1, 0, 1]);
    let s = UdpSocket::bind("0.0.0.0:0")?;
    s.set_read_timeout(Some(Duration::from_secs(20)))?;
    s.send_to(&q, "1.1.1.1:53")?;
    let mut buf = [0u8; 512];
    let n = s.recv(&mut buf)?;
    // the address is the last thing in the answer
    Ok(n >= q.len() + 16 && buf[7] == 1 && buf[n - 4] == 10 && buf[n - 3] >= 192)
}

fn check() -> Res<()> {
    let uid = firefox_uid().ok_or("Firefox no está instalado")?;
    let ip = "check.torproject.org:443"
        .to_socket_addrs()
        .map_err(|e| format!("DNS: {e}"))?
        .find(SocketAddr::is_ipv4)
        .ok_or("DNS: no IPv4")?;
    let ns = File::open(NETNS).map_err(|e| format!("Droidloom: {e}"))?;
    if unsafe { libc::setns(ns.as_raw_fd(), libc::CLONE_NEWNET) } != 0 {
        return Err(format!("setns: {}", io::Error::last_os_error()));
    }
    let mut ok = true;
    let mut say = |what: &str, good: bool, detail: String| {
        println!("{} {what}{detail}", if good { "OK   " } else { "FALLO" });
        ok &= good;
    };
    let show = |r: &Res<bool>| r.as_ref().err().map_or(String::new(), |e| format!(": {e}"));
    let r = is_tor(ip, uid);
    say("Firefox sale por Tor", r == Ok(true), show(&r));
    // a user id no app has
    let r = is_tor(ip, 19999);
    say("las demás apps salen por la red normal", r == Ok(false), show(&r));
    let r = dns_is_tor().map_err(|e| e.to_string());
    say("el DNS de Android va por Tor", r == Ok(true), show(&r));
    if ok { Ok(()) } else { Err("alguna prueba ha fallado".into()) }
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let done = match args[..] {
        ["run"] => run(),
        ["cleanup"] => cleanup(),
        ["check"] => check(),
        // to look at them, and for test.sh
        ["walls", "open", addr] => addr.parse().map_err(|_| "address?".into()).and_then(open_walls),
        ["walls", "close"] => close_walls(),
        ["rules", "host", addr] => {
            print!("{}", host_rules(addr.parse().ok()));
            Ok(())
        }
        ["rules", "cell", uid] => uid.parse().map(|u| print!("{}", cell_rules(u))).map_err(|_| "uid?".into()),
        ["torrc", addr] => addr.parse().map(|a| print!("{}", torrc(a))).map_err(|_| "address?".into()),
        _ => Err("usage: nx769j-tor run | cleanup | check | walls open ADDR | walls close | rules host ADDR | rules cell UID | torrc ADDR".into()),
    };
    match done {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("nx769j-tor: {e}");
            ExitCode::FAILURE
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_firefox() {
        let list = "org.mozilla.firefox_beta 10200 0 /data/x\norg.mozilla.firefox 10104 0 /data/y default:targetSdkVersion=36\n";
        assert_eq!(uid_in(list), Some(10104));
        assert_eq!(uid_in("org.torproject.torbrowser 10106 0 /data/z\n"), None);
    }

    #[test]
    fn finds_the_wall() {
        let rules = "table inet droidloom_u1000 { # handle 4
	chain input { # handle 1
		type filter hook input priority filter; policy accept;
		iifname \"dlh1000\" ip saddr 10.177.0.2 tcp sport 5555 ct state established accept # handle 3
		iifname \"dlh1000\" drop # handle 5
	}

	chain forward { # handle 2
		type filter hook forward priority filter; policy accept;
		iifname \"dlh1000\" ip saddr != 10.177.0.2 drop # handle 6
	}
}
";
        let wall = |pass| vec![Wall { table: "inet droidloom_u1000".into(), chain: "input".into(), pass }];
        assert_eq!(walls_in(rules), wall(None));
        let open = rules.replace("policy accept;\n\t\tiifname \"dlh1000\" ip saddr 10", "policy accept;\n\t\tiifname \"dlh1000\" ct status dnat accept comment \"nx769j-tor\" # handle 9\n\t\tiifname \"dlh1000\" ip saddr 10");
        assert_eq!(walls_in(&open), wall(Some(9)));
        assert_eq!(walls_in(&rules.replace("droidloom_u1000", "nx769j_tor")), []);
    }

    #[test]
    fn reads_progress() {
        assert_eq!(bootstrapped("Dec 30 05:00:00.000 [notice] Bootstrapped 45% (x): Asking"), Some(45));
        assert_eq!(bootstrapped("Dec 30 05:00:00.000 [notice] Opening"), None);
    }
}
