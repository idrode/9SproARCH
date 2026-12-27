//! The lock screen's side of nx769j-fingerd: asks it to verify a finger and draws the
//! light for the sensor, a white disc with black around it.

use gtk::prelude::*;
use gtk::glib;
use std::cell::{Cell, RefCell};
use std::io::{self, Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::net::UnixStream;
use std::rc::Rc;

const SOCKET: &str = "/run/nx769j-fp/sock";

#[derive(Debug, PartialEq)]
pub enum Event {
    /// Waiting for a finger: centre and radius of the sensor, panel pixels.
    Ready(i32, i32, i32),
    Down,
    Dark,
    Match,
    NoMatch,
    /// No usable image.
    Bad,
    /// Too many wrong fingers.
    Locked,
    /// The service went away without a word: it is stopped while the phone sleeps.
    Closed,
    /// Over: busy, no finger enrolled or an error.
    Gone,
}

fn parse(line: &str) -> Event {
    let w: Vec<&str> = line.split(' ').collect();
    match w[..] {
        ["ready", x, y, r] => match (x.parse(), y.parse(), r.parse()) {
            (Ok(x), Ok(y), Ok(r)) => Event::Ready(x, y, r),
            _ => Event::Gone,
        },
        ["down"] => Event::Down,
        ["dark"] => Event::Dark,
        ["match", id] if id.parse::<u32>().is_ok() => Event::Match,
        ["nomatch", ..] => Event::NoMatch,
        ["bad", ..] => Event::Bad,
        ["locked"] => Event::Locked,
        _ => Event::Gone,
    }
}

/// A verification under way. Dropping it ends it.
pub struct Link {
    s: UnixStream,
    watch: RefCell<Option<glib::SourceId>>,
}

impl Link {
    /// `on` gets every event, on the UI thread.
    pub fn new(on: impl Fn(Event) + 'static) -> io::Result<Rc<Link>> {
        let mut s = UnixStream::connect(SOCKET)?;
        s.write_all(b"verify\n")?;
        s.set_nonblocking(true)?;
        let link = Rc::new(Link { s, watch: RefCell::new(None) });
        let (w, buf) = (Rc::downgrade(&link), RefCell::new(Vec::new()));
        let id = glib_unix::unix_fd_add_local(link.s.as_raw_fd(), glib::IOCondition::IN | glib::IOCondition::HUP, move |_, _| {
            let Some(l) = w.upgrade() else { return glib::ControlFlow::Break };
            let mut b = [0u8; 256];
            let n = match (&l.s).read(&mut b) {
                Ok(n) => n,
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => return glib::ControlFlow::Continue,
                Err(_) => 0,
            };
            if n == 0 {
                l.watch.take(); // this source ends by returning Break
                on(Event::Closed);
                return glib::ControlFlow::Break;
            }
            buf.borrow_mut().extend_from_slice(&b[..n]);
            loop {
                let line: Vec<u8> = {
                    let mut buf = buf.borrow_mut();
                    let Some(end) = buf.iter().position(|&c| c == b'\n') else { break };
                    buf.drain(..=end).collect()
                };
                on(parse(String::from_utf8_lossy(&line).trim_end()));
            }
            glib::ControlFlow::Continue
        });
        *link.watch.borrow_mut() = Some(id);
        Ok(link)
    }

    /// The disc is on the screen.
    pub fn lit(&self) {
        let _ = (&self.s).write_all(b"lit\n");
    }
}

impl Drop for Link {
    fn drop(&mut self) {
        let _ = self.s.shutdown(std::net::Shutdown::Both);
        if let Some(id) = self.watch.take() {
            id.remove();
        }
    }
}

/// The PIN or the password were right: fingers count again.
pub fn reset() {
    if let Ok(mut s) = UnixStream::connect(SOCKET) {
        let _ = s.write_all(b"reset\n");
    }
}

/// What is drawn: the mark on the sensor and, with a finger on it, the light.
pub struct Mark {
    pub light: gtk::DrawingArea,
    pub icon: gtk::Label,
    disc: Rc<Cell<(f64, f64, f64)>>,
}

impl Mark {
    pub fn new() -> Mark {
        let light = gtk::DrawingArea::builder().hexpand(true).vexpand(true).can_target(false).visible(false).build();
        let icon = gtk::Label::builder().label("fingerprint").css_classes(["finger"]).can_target(false)
            .halign(gtk::Align::Start).valign(gtk::Align::Start).visible(false).build();
        let disc = Rc::new(Cell::new((0.0, 0.0, 0.0)));
        let d = disc.clone();
        light.set_draw_func(move |_, cr, _, _| {
            let (x, y, r) = d.get();
            cr.set_source_rgb(0.0, 0.0, 0.0);
            let _ = cr.paint();
            cr.set_source_rgb(1.0, 1.0, 1.0);
            cr.arc(x, y, r, 0.0, std::f64::consts::TAU);
            let _ = cr.fill();
        });
        Mark { light, icon, disc }
    }

    pub fn place(&self, x: i32, y: i32, r: i32) {
        let k = f64::from(self.icon.scale_factor().max(1));
        let (x, y, r) = (f64::from(x) / k, f64::from(y) / k, f64::from(r) / k);
        self.disc.set((x, y, r));
        self.icon.set_size_request((2.0 * r) as i32, (2.0 * r) as i32);
        self.icon.set_margin_start((x - r) as i32);
        self.icon.set_margin_top((y - r) as i32);
        self.icon.set_visible(true);
    }

    /// Lights the sensor; `then` runs once it is really on the screen.
    pub fn shine(&self, then: impl Fn() + 'static) {
        self.light.set_visible(true);
        self.light.queue_draw();
        let frames = Cell::new(0);
        self.light.add_tick_callback(move |_, _| {
            frames.set(frames.get() + 1);
            if frames.get() < 3 {
                return glib::ControlFlow::Continue;
            }
            then();
            glib::ControlFlow::Break
        });
    }

    pub fn dark(&self) {
        self.light.set_visible(false);
    }

    pub fn hide(&self) {
        self.dark();
        self.icon.set_visible(false);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_whole_match_opens() {
        assert_eq!(parse("match 1234567890"), Event::Match);
        for l in ["match", "match x", "match 1 2", "nomatch 4", "ok match", "error busy", ""] {
            assert_ne!(parse(l), Event::Match, "{l}");
        }
        assert_eq!(parse("ready 558 1858 94"), Event::Ready(558, 1858, 94));
        assert_eq!(parse("ready a b c"), Event::Gone);
    }
}
