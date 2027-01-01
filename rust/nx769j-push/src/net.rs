//! Tells when the way out to the Internet changes (Wi-Fi <-> mobile data):
//! the connection made over the other one is dead, and nothing else says so.
//! When the phone goes to sleep its Wi-Fi is turned off, so without this no
//! message could wake it.

use std::net::{IpAddr, UdpSocket};
use std::time::Duration;

/// Our address on the way out, or None without a network. Sends nothing.
fn way_out() -> Option<IpAddr> {
    let out = |here: &str, there: &str| {
        let s = UdpSocket::bind(here).ok()?;
        s.connect(there).ok()?;
        Some(s.local_addr().ok()?.ip())
    };
    out("0.0.0.0:0", "192.0.2.1:9").or_else(|| out("[::]:0", "[2001:db8::1]:9"))
}

/// Calls `changed` after each change, from its own thread, while it says true.
/// Sleeps until the kernel has something to tell.
pub fn watch(changed: impl Fn() -> bool + Send + 'static) -> std::io::Result<()> {
    let fd = unsafe { libc::socket(libc::AF_NETLINK, libc::SOCK_RAW | libc::SOCK_CLOEXEC, libc::NETLINK_ROUTE) };
    if fd < 0 { return Err(std::io::Error::last_os_error()) }
    let mut a: libc::sockaddr_nl = unsafe { std::mem::zeroed() };
    a.nl_family = libc::AF_NETLINK as u16;
    a.nl_groups = (libc::RTMGRP_IPV4_ROUTE | libc::RTMGRP_IPV4_IFADDR | libc::RTMGRP_IPV6_ROUTE) as u32;
    let ok = unsafe { libc::bind(fd, (&a as *const libc::sockaddr_nl).cast(), std::mem::size_of_val(&a) as u32) };
    if ok != 0 {
        let e = std::io::Error::last_os_error();
        unsafe { libc::close(fd) };
        return Err(e);
    }
    let mut last = way_out();
    std::thread::spawn(move || {
        let mut b = [0u8; 8192];
        loop {
            // what it says does not matter; with an error (messages lost), look anyway
            let n = unsafe { libc::recv(fd, b.as_mut_ptr().cast(), b.len(), 0) };
            if n == 0 { break }
            if n < 0 { std::thread::sleep(Duration::from_secs(1)); }
            // several come together
            std::thread::sleep(Duration::from_millis(300));
            while unsafe { libc::recv(fd, b.as_mut_ptr().cast(), b.len(), libc::MSG_DONTWAIT) } > 0 {}
            let now = way_out();
            if now.is_some() && now != last {
                last = now;
                if !changed() { break }
            }
        }
        unsafe { libc::close(fd) };
    });
    Ok(())
}

#[cfg(test)]
mod tests {
    /// In a network of its own: unshare -rn cargo test net -- --ignored
    #[test]
    #[ignore]
    fn the_change_of_network_is_told() {
        let ip = |a: &str| assert!(std::process::Command::new("ip").args(a.split(' ')).status().unwrap().success(), "{a}");
        let (tx, rx) = std::sync::mpsc::channel();
        super::watch(move || tx.send(()).is_ok()).unwrap();
        let wait = std::time::Duration::from_secs(2);
        for (n, m) in [(1, 300), (2, 1000)] {
            ip(&format!("link add d{n} type dummy"));
            ip(&format!("addr add 10.0.{n}.2/24 dev d{n}"));
            ip(&format!("link set d{n} up"));
            ip(&format!("route add default via 10.0.{n}.1 metric {m}"));
        }
        rx.recv_timeout(wait).expect("the first network");
        assert!(rx.recv_timeout(wait).is_err(), "a worse second one changes nothing");
        ip("link set d1 down");
        rx.recv_timeout(wait).expect("wifi off: over the other");
        ip("link set d1 up");
        ip("route add default via 10.0.1.1 metric 300");
        rx.recv_timeout(wait).expect("wifi back");
    }
}
