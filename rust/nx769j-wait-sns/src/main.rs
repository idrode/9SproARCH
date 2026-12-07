//! Wait (up to 60 s) until the ADSP sensor hub offers its QMI service
//! (SNS, service 400) on QRTR: hexagonrpcd starts the sensors PD, and
//! iio-sensor-proxy only finds the sensors once the service is there.

use std::io;
use std::mem::size_of;
use std::process::ExitCode;
use std::thread::sleep;
use std::time::{Duration, Instant};

const AF_QIPCRTR: libc::c_int = 42;
const QRTR_PORT_CTRL: u32 = 0xffff_fffe;
const NEW_SERVER: u32 = 4;
const NEW_LOOKUP: u32 = 10;
const SNS: u32 = 400;

#[repr(C)]
#[derive(Default)]
struct SockaddrQrtr {
    sq_family: libc::sa_family_t,
    sq_node: u32,
    sq_port: u32,
}

/// One QRTR socket, closed on drop.
struct Sock(libc::c_int);

impl Drop for Sock {
    fn drop(&mut self) {
        unsafe { libc::close(self.0) };
    }
}

fn check(r: libc::c_int) -> io::Result<libc::c_int> {
    if r < 0 { Err(io::Error::last_os_error()) } else { Ok(r) }
}

fn sns_present() -> io::Result<bool> {
    let s = Sock(check(unsafe { libc::socket(AF_QIPCRTR, libc::SOCK_DGRAM, 0) })?);

    let tv = libc::timeval { tv_sec: 1, tv_usec: 0 };
    check(unsafe {
        libc::setsockopt(s.0, libc::SOL_SOCKET, libc::SO_RCVTIMEO,
                         (&raw const tv).cast(), size_of::<libc::timeval>() as _)
    })?;

    // Our own node: the control port to ask lives there.
    let mut me = SockaddrQrtr::default();
    let mut len = size_of::<SockaddrQrtr>() as libc::socklen_t;
    check(unsafe { libc::getsockname(s.0, (&raw mut me).cast(), &mut len) })?;

    let ctrl = SockaddrQrtr { sq_family: AF_QIPCRTR as _, sq_node: me.sq_node, sq_port: QRTR_PORT_CTRL };
    let mut pkt = [0u8; 20];
    pkt[0..4].copy_from_slice(&NEW_LOOKUP.to_le_bytes());
    pkt[4..8].copy_from_slice(&SNS.to_le_bytes());
    check(unsafe {
        libc::sendto(s.0, pkt.as_ptr().cast(), pkt.len(), 0,
                     (&raw const ctrl).cast(), size_of::<SockaddrQrtr>() as _)
    } as libc::c_int)?;

    // The answers: one NEW_SERVER per match, then an all-zero one.
    let mut buf = [0u8; 64];
    loop {
        let n = unsafe { libc::recv(s.0, buf.as_mut_ptr().cast(), buf.len(), 0) };
        if n < 0 {
            let e = io::Error::last_os_error();
            return match e.kind() {
                io::ErrorKind::WouldBlock | io::ErrorKind::TimedOut => Ok(false),
                _ => Err(e),
            };
        }
        if n < 20 {
            return Ok(false);
        }
        let word = |i: usize| u32::from_le_bytes(buf[i * 4..i * 4 + 4].try_into().unwrap());
        let (kind, svc, node) = (word(0), word(1), word(3));
        if kind != NEW_SERVER || (svc == 0 && node == 0) {
            return Ok(false);
        }
        if svc == SNS {
            return Ok(true);
        }
    }
}

fn main() -> ExitCode {
    let deadline = Instant::now() + Duration::from_secs(60);
    while Instant::now() < deadline {
        match sns_present() {
            Ok(true) => return ExitCode::SUCCESS,
            Ok(false) => {}
            Err(e) => eprintln!("qrtr: {e}"),
        }
        sleep(Duration::from_secs(1));
    }
    eprintln!("no SNS service on QRTR after 60 s");
    ExitCode::FAILURE
}
