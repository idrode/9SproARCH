//! Google's push channel, as Chromium on Linux uses it for web push: no Google
//! account and no Play services. `checkin` gives this phone a number, `subscribe`
//! an address for one sender, and the messages come over one TLS connection
//! (protocol "MCS") to mtalk.google.com.

use crate::state::{App, Res};
use crate::wire::{Out, fields, read_varint, varint};
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD as B64;
use p256::ecdsa::signature::Signer;
use rustls::pki_types::ServerName;
use std::io::{ErrorKind, Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::os::fd::{AsRawFd, RawFd};
use std::sync::Arc;
use std::time::Duration;

const HOST: &str = "mtalk.google.com";
const WAIT: Duration = Duration::from_secs(20);

fn http() -> ureq::Agent {
    ureq::Agent::config_builder().timeout_global(Some(Duration::from_secs(30))).http_status_as_error(false).build().into()
}

fn random<const N: usize>() -> Res<[u8; N]> {
    let mut b = [0u8; N];
    std::fs::File::open("/dev/urandom")?.read_exact(&mut b)?;
    Ok(b)
}

/// This phone's number and its secret; (0, 0) asks for new ones.
pub fn checkin(id: u64, secret: u64) -> Res<(u64, u64)> {
    let build = Out::default().int(1, 3).bytes(2, "140.0.0.0").int(3, 1).0; // Linux, stable
    let inner = Out::default().int(12, 3).bytes(13, build).0;
    let mut ask = Out::default();
    if id != 0 { ask = ask.int(2, id); }
    ask = ask.bytes(4, inner);
    if secret != 0 { ask = ask.fixed(13, secret); }
    let ask = ask.int(14, 3).int(22, 0).0;
    let mut r = http().post("https://android.clients.google.com/checkin")
        .header("Content-Type", "application/x-protobuf").send(&ask[..])?;
    if r.status() != 200 { return Err(format!("checkin: {}", r.status()).into()) }
    let body = r.body_mut().read_to_vec()?;
    let (mut id, mut secret) = (0, 0);
    for (n, v) in fields(&body) {
        match n { 7 => id = v.int(), 8 => secret = v.int(), _ => {} }
    }
    if id == 0 || secret == 0 { return Err("checkin: sin número".into()) }
    Ok((id, secret))
}

/// An address where the sender with that public key (VAPID, base64url) can push.
pub fn subscribe(id: u64, secret: u64, name: &str, key: &str) -> Res<App> {
    let own = loop {
        if let Ok(k) = p256::SecretKey::from_slice(&random::<32>()?) { break k }
    };
    let u = random::<16>()?.iter().map(|b| format!("{b:02X}")).collect::<String>();
    let subtype = format!("wp:https://{name}.nx769j/#{}-{}-{}-{}-{}", &u[..8], &u[8..12], &u[12..16], &u[16..20], &u[20..]);
    let device = id.to_string();
    let mut r = http().post("https://android.clients.google.com/c2dm/register3")
        .header("Authorization", format!("AidLogin {id}:{secret}"))
        .send_form([("app", "org.chromium.linux"), ("X-subtype", &subtype), ("device", &device), ("sender", key), ("X-scope", "GCM")])?;
    let (status, text) = (r.status(), r.body_mut().read_to_string()?);
    let Some(token) = text.trim().strip_prefix("token=") else {
        let why: String = text.chars().take(80).collect();
        return Err(format!("registro: {status} {why}").into());
    };
    Ok(App {
        key: key.into(), subtype, endpoint: format!("https://fcm.googleapis.com/fcm/send/{token}"),
        public: B64.encode(own.public_key().to_sec1_bytes()),
        private: B64.encode(own.to_bytes()), auth: B64.encode(random::<16>()?),
    })
}

/// For the test: a sender of our own. Its key, and a push without text from it.
pub struct Sender(p256::ecdsa::SigningKey);
impl Sender {
    pub fn new() -> Res<Sender> {
        loop {
            if let Ok(k) = p256::ecdsa::SigningKey::from_slice(&random::<32>()?) { return Ok(Sender(k)) }
        }
    }
    pub fn key(&self) -> String {
        B64.encode(self.0.verifying_key().to_encoded_point(false).as_bytes())
    }
    pub fn push(&self, endpoint: &str) -> Res<()> {
        let until = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_secs() + 3600;
        let head = B64.encode(r#"{"typ":"JWT","alg":"ES256"}"#);
        let body = B64.encode(format!(r#"{{"aud":"https://fcm.googleapis.com","exp":{until},"sub":"mailto:push@example.invalid"}}"#));
        let sign: p256::ecdsa::Signature = self.0.sign(format!("{head}.{body}").as_bytes());
        let mut r = http().post(endpoint).header("TTL", "60").header("Urgency", "high")
            .header("Authorization", format!("vapid t={head}.{body}.{}, k={}", B64.encode(sign.to_bytes()), self.key()))
            .send_empty()?;
        if r.status().is_success() { return Ok(()) }
        let why: String = r.body_mut().read_to_string()?.chars().take(200).collect();
        Err(format!("envío: {} {why}", r.status()).into())
    }
}

pub enum Got {
    /// the login was accepted
    Open,
    /// the answer to our ping
    Alive,
    Push { subtype: String, id: String, bytes: usize },
    Other,
}

pub struct Line {
    tls: rustls::ClientConnection,
    tcp: TcpStream,
    buf: Vec<u8>,
    greeted: bool,
    /// packets received, and how many of them the server knows we have
    count: u64,
    told: u64,
}

impl Line {
    pub fn open(id: u64, secret: u64, got: &[String]) -> Res<Line> {
        let mut last: Box<dyn std::error::Error + Send + Sync> = "sin dirección".into();
        // 443 for networks that only let the web out
        for port in [5228u16, 443] {
            let all = match (HOST, port).to_socket_addrs() { Ok(a) => a, Err(e) => { last = e.into(); continue } };
            for a in all {
                match TcpStream::connect_timeout(&a, Duration::from_secs(8)) {
                    Ok(tcp) => return Line::greet(tcp, id, secret, got),
                    Err(e) => last = e.into(),
                }
            }
        }
        Err(last)
    }
    fn greet(tcp: TcpStream, id: u64, secret: u64, got: &[String]) -> Res<Line> {
        tcp.set_read_timeout(Some(WAIT))?;
        tcp.set_write_timeout(Some(WAIT))?;
        tcp.set_nodelay(true)?;
        let roots = rustls::RootCertStore { roots: webpki_roots::TLS_SERVER_ROOTS.to_vec() };
        let conf = rustls::ClientConfig::builder_with_provider(Arc::new(provider()))
            .with_safe_default_protocol_versions()?.with_root_certificates(roots).with_no_client_auth();
        let mut l = Line {
            tls: rustls::ClientConnection::new(Arc::new(conf), ServerName::try_from(HOST)?)?,
            tcp, buf: Vec::new(), greeted: false, count: 0, told: 0,
        };
        let who = id.to_string();
        let mut m = Out::default().bytes(1, "chrome-140.0.0.0").bytes(2, "mcs.android.com").bytes(3, &who).bytes(4, &who)
            .bytes(5, secret.to_string()).bytes(6, format!("android-{id:x}"))
            .bytes(8, Out::default().bytes(1, "new_vc").bytes(2, "1").0);
        for g in got { m = m.bytes(10, g); }
        let m = m.int(12, 0).int(14, 1).int(16, 2).int(17, 1).0;
        let mut first = vec![41u8, 2];
        varint(&mut first, m.len() as u64);
        first.extend(m);
        l.write(&first)?;
        l.tcp.set_nonblocking(true)?;
        Ok(l)
    }
    pub fn fd(&self) -> RawFd {
        self.tcp.as_raw_fd()
    }
    fn write(&mut self, b: &[u8]) -> Res<()> {
        self.tcp.set_nonblocking(false)?;
        let r = rustls::Stream::new(&mut self.tls, &mut self.tcp).write_all(b);
        self.tcp.set_nonblocking(true)?;
        Ok(r?)
    }
    fn send(&mut self, tag: u8, m: Out) -> Res<()> {
        let mut b = vec![tag];
        varint(&mut b, m.0.len() as u64);
        b.extend(m.0);
        self.told = self.count;
        self.write(&b)
    }
    /// Also tells the server what we have.
    pub fn ping(&mut self) -> Res<()> {
        self.send(0, Out::default().int(2, self.count))
    }
    /// Everything that is there now, without waiting.
    pub fn take(&mut self) -> Res<Vec<Got>> {
        let mut closed = false;
        loop {
            match self.tls.read_tls(&mut self.tcp) {
                Ok(0) => { closed = true; break }
                Ok(_) => {
                    self.tls.process_new_packets()?;
                    let mut part = [0u8; 4096];
                    loop {
                        match self.tls.reader().read(&mut part) {
                            Ok(0) => { closed = true; break }
                            Ok(n) => self.buf.extend(&part[..n]),
                            Err(e) if e.kind() == ErrorKind::WouldBlock => break,
                            Err(e) => return Err(e.into()),
                        }
                    }
                }
                Err(e) if e.kind() == ErrorKind::WouldBlock => break,
                Err(e) if e.kind() == ErrorKind::Interrupted => {}
                Err(e) => return Err(e.into()),
            }
            if closed { break }
        }
        let mut all = Vec::new();
        if !self.greeted && !self.buf.is_empty() {
            self.buf.remove(0); // the version
            self.greeted = true;
        }
        while let Some((size, n)) = self.buf.get(1..).and_then(read_varint) {
            let size = usize::try_from(size)?;
            if size > 1 << 20 { return Err("mensaje demasiado grande".into()) }
            if self.buf.len() < 1 + n + size { break }
            let tag = self.buf[0];
            let body: Vec<u8> = self.buf.drain(..1 + n + size).skip(1 + n).collect();
            self.count += 1;
            all.push(self.packet(tag, &body)?);
        }
        if self.count - self.told >= 5 {
            // a stream ack: an IQ with the extension 13, empty
            let c = self.count;
            self.send(7, Out::default().int(2, 1).bytes(3, "").bytes(7, Out::default().int(1, 13).bytes(2, "").0).int(10, c))?;
        }
        if closed && all.is_empty() { return Err("el servidor ha cerrado".into()) }
        Ok(all)
    }
    fn packet(&mut self, tag: u8, body: &[u8]) -> Res<Got> {
        Ok(match tag {
            0 => { let c = self.count; self.send(1, Out::default().int(2, c))?; Got::Other }
            1 => Got::Alive,
            3 => {
                for (n, v) in fields(body) {
                    if n == 3 && !v.text().is_empty() { return Err("el servidor rechaza la entrada".into()) }
                }
                Got::Open
            }
            4 => return Err("el servidor se despide".into()),
            8 => {
                let (mut subtype, mut id, mut bytes) = (String::new(), String::new(), 0);
                for (n, v) in fields(body) {
                    match (n, &v) {
                        (7, crate::wire::Val::Bytes(b)) => {
                            let f = fields(b);
                            if f.iter().any(|(n, v)| *n == 1 && v.text() == "subtype") {
                                subtype = f.iter().find(|(n, _)| *n == 2).map(|(_, v)| v.text()).unwrap_or_default();
                            }
                        }
                        (9, v) => id = v.text(),
                        (21, crate::wire::Val::Bytes(b)) => bytes = b.len(),
                        _ => {}
                    }
                }
                Got::Push { subtype, id, bytes }
            }
            10 => return Err("error del canal".into()),
            _ => Got::Other,
        })
    }
}

/// ring: aws-lc would need a C build of its own.
#[allow(deprecated)]
fn provider() -> rustls::crypto::CryptoProvider {
    rustls::crypto::ring::default_provider()
}
