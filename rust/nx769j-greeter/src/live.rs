//! A moving wallpaper: ~/Pictures/wallpapers/.live/<wallpaper's file name>.mp4,
//! made by the Fondos app, whose still picture is the wallpaper itself.
//!
//! ffmpeg decodes it in a process of its own (a bad file cannot take the
//! lock screen down) and writes the frames, already of the screen's size but
//! still as brightness and colour (yuv420p), to a pipe. `convert` makes them
//! pixels here, shade included: far cheaper than ffmpeg's own conversion and
//! a translucent layer over the whole screen. Each frame drawn asks for the next one: with the screen off, when
//! nothing is drawn, or with the keypad open, the pipe fills up and ffmpeg
//! waits without using the processor. If anything fails, the last picture
//! stays: the still one, or the last frame.

use gtk::prelude::*;
use gtk::{cairo, glib};
use std::cell::{Cell, RefCell};
use std::io::Read;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::rc::Rc;
use std::sync::mpsc::{Receiver, TryRecvError, sync_channel};
use std::time::{Duration, Instant};

/// What to play: found with the wallpaper, in the worker thread.
pub struct Spec {
    pub file: PathBuf,
    /// The part to show (x, y, width, height), in fractions of the picture.
    pub part: (f64, f64, f64, f64),
    /// The screen, in pixels.
    pub size: (i32, i32),
    pub fps: f64,
    /// The shade over it: grey level (0 to 1) and opacity.
    pub shade: (f64, f64),
}

/// Fixed point of `convert`.
const ONE: f64 = 65536.0;

/// A yuv420p frame (BT.709, limited range, as Fondos makes them) of `w` x `h`
/// to cairo's pixels, with the shade on it. False if `yuv` is too short.
fn convert(yuv: &[u8], out: &mut [u8], (w, h): (usize, usize), (grey, opacity): (f64, f64)) -> bool {
    let (cw, ch) = (w.div_ceil(2), h.div_ceil(2));
    if w == 0 || yuv.len() < w * h + 2 * cw * ch {
        return false;
    }
    let (ys, rest) = yuv.split_at(w * h);
    let (us, vs) = rest.split_at(cw * ch);
    let k = |v: f64| (v * (1.0 - opacity) * ONE) as i32;
    let (cy, rv, gu, gv, bu) = (k(1.1644), k(1.7927), k(-0.2132), k(-0.5329), k(2.1124));
    let base = (grey * 255.0 * opacity * ONE) as i32 + 32768 - 16 * cy;
    // a row's colour, once for its two rows of pixels
    let mut tint = vec![[0i32; 3]; w + 1];
    for (row, (y, out)) in ys.chunks_exact(w).zip(out.chunks_exact_mut(w * 4)).enumerate() {
        if row % 2 == 0 {
            let at = row / 2 * cw;
            for ((two, u), v) in tint.chunks_exact_mut(2).zip(&us[at..at + cw]).zip(&vs[at..at + cw]) {
                let (u, v) = (*u as i32 - 128, *v as i32 - 128);
                two.fill([base + bu * u, base + gu * u + gv * v, base + rv * v]);
            }
        }
        for ((px, y), t) in out.chunks_exact_mut(4).zip(y).zip(&tint) {
            let y = *y as i32 * cy;
            let c = |t: i32| ((y + t) >> 16).clamp(0, 255) as u32;
            let v = 0xff00_0000 | c(t[2]) << 16 | c(t[1]) << 8 | c(t[0]);
            px.copy_from_slice(&v.to_ne_bytes());
        }
    }
    true
}

/// Frames a second of a video, within what the lock draws in time.
pub fn fps(file: &std::path::Path) -> f64 {
    let out = tool("ffprobe").args(["-v", "error", "-select_streams", "v:0", "-show_entries", "stream=avg_frame_rate", "-of", "csv=p=0"])
        .arg(file).output().map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string()).unwrap_or_default();
    let rate = match out.split_once('/') {
        Some((a, b)) => a.parse::<f64>().unwrap_or(0.0) / b.parse::<f64>().unwrap_or(0.0),
        None => out.parse().unwrap_or(0.0),
    };
    if rate.is_finite() && rate >= 1.0 { rate.min(30.0) } else { 24.0 }
}

/// Without the lock's LD_PRELOAD (nx769j-lock).
fn tool(name: &str) -> Command {
    let mut c = Command::new(name);
    c.env_remove("LD_PRELOAD").stdin(Stdio::null()).stderr(Stdio::null());
    c
}

pub struct Live {
    area: gtk::DrawingArea,
    shade: gtk::Box,
    size: (i32, i32),
    step: f64,
    frames: Receiver<Vec<u8>>,
    child: RefCell<Child>,
    now: RefCell<Option<cairo::ImageSurface>>,
    start: Instant,
    /// When the next frame is wanted, in seconds from the start.
    due: Cell<f64>,
    /// A new frame waits to be drawn.
    fresh: Cell<bool>,
    held: Cell<bool>,
    /// Stopped by `hold`: nothing will ask for the next frame.
    idle: Cell<bool>,
}

impl Live {
    /// Plays it in `area`, over what `area` shows, from the first frame ready;
    /// `shade` goes then: the frames have it.
    pub fn play(spec: Spec, area: &gtk::DrawingArea, shade: &gtk::Box) -> Option<Rc<Live>> {
        let ((w, h), (x, y, pw, ph)) = (spec.size, spec.part);
        let (uw, uh) = (usize::try_from(w).ok()?, usize::try_from(h).ok()?);
        let tint = spec.shade;
        let filter = format!("crop=iw*{pw:.5}:ih*{ph:.5}:iw*{x:.5}:ih*{y:.5},scale={w}:{h}:flags=fast_bilinear,setsar=1,fps={:.3}", spec.fps);
        let mut child = tool("ffmpeg").args(["-hide_banner", "-loglevel", "quiet", "-nostdin", "-threads", "2", "-stream_loop", "-1", "-i"])
            .arg(&spec.file).args(["-an", "-sn", "-vf", &filter, "-pix_fmt", "yuv420p", "-f", "rawvideo", "pipe:1"])
            .stdout(Stdio::piped()).spawn().ok()?;
        let mut pipe = child.stdout.take()?;
        let (send, frames) = sync_channel(1);
        std::thread::spawn(move || {
            let mut yuv = vec![0u8; uw * uh + 2 * uw.div_ceil(2) * uh.div_ceil(2)];
            loop {
                let mut frame = vec![0u8; uw * uh * 4];
                if pipe.read_exact(&mut yuv).is_err() || !convert(&yuv, &mut frame, (uw, uh), tint) || send.send(frame).is_err() {
                    break;
                }
            }
        });
        let live = Rc::new(Live {
            area: area.clone(), shade: shade.clone(), size: (w, h), step: 1.0 / spec.fps.max(1.0), frames, child: RefCell::new(child),
            now: RefCell::default(), start: Instant::now(), due: Cell::new(0.0), fresh: Cell::new(false),
            held: Cell::new(false), idle: Cell::new(false),
        });
        live.next();
        Some(live)
    }

    /// With the keypad over it: no more frames until it goes.
    pub fn hold(self: &Rc<Self>, held: bool) {
        self.held.set(held);
        if !held && self.idle.replace(false) {
            self.next();
        }
    }

    fn after(self: &Rc<Self>, seconds: f64) {
        let w = Rc::downgrade(self);
        glib::timeout_add_local_once(Duration::from_secs_f64(seconds.clamp(0.001, 2.0)), move || {
            if let Some(l) = w.upgrade() {
                l.next();
            }
        });
    }

    fn next(self: &Rc<Self>) {
        if self.held.get() {
            self.idle.set(true);
            return;
        }
        let bytes = match self.frames.try_recv() {
            Ok(b) => b,
            Err(TryRecvError::Empty) => return self.after(0.006),
            Err(TryRecvError::Disconnected) => return,
        };
        let (w, h) = self.size;
        let Ok(surface) = cairo::ImageSurface::create_for_data(bytes, cairo::Format::Rgb24, w, h, w * 4) else { return };
        let first = self.now.replace(Some(surface)).is_none();
        self.fresh.set(true);
        if first {
            self.shade.set_visible(false);
            let w = Rc::downgrade(self);
            self.area.set_draw_func(move |area, cr, w_, h_| {
                let Some(l) = w.upgrade() else { return };
                if let Some(s) = l.now.borrow().as_ref() {
                    crate::paint_cover(s, l.size, area, cr, (w_, h_));
                }
                if l.fresh.replace(false) {
                    // from when this one was wanted: a late one delays no other
                    let t = l.start.elapsed().as_secs_f64();
                    let due = l.due.get() + l.step;
                    let due = if t - due > l.step { t + l.step } else { due };
                    l.due.set(due);
                    l.after(due - t);
                }
            });
        }
        self.area.queue_draw();
    }
}

impl Drop for Live {
    fn drop(&mut self) {
        let mut c = self.child.borrow_mut();
        let _ = c.kill();
        let _ = c.wait();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn colours() {
        // BT.709: white, black, red, and the same under half a black shade
        for (yuv, want, shade) in [([235, 128, 128], [255, 255, 255], 0.0), ([16, 128, 128], [0, 0, 0], 0.0),
                                   ([63, 102, 240], [0, 0, 255], 0.0), ([235, 128, 128], [127, 127, 127], 0.5)] {
            let mut f = vec![yuv[0]; 9];
            f.extend([yuv[1]; 4]);
            f.extend([yuv[2]; 4]);
            let mut out = vec![0; 36];
            assert!(convert(&f, &mut out, (3, 3), (0.0, shade)));
            for p in out.chunks(4) {
                assert!(p[..3].iter().zip(want).all(|(a, b): (&u8, i32)| (*a as i32 - b).abs() <= 2), "{p:?} {want:?}");
            }
        }
        assert!(!convert(&[0; 10], &mut [0; 36], (3, 3), (0.0, 0.0)));
    }

    #[test]
    fn quick() {
        let (w, h) = (1116, 2480);
        let (yuv, mut out) = (vec![100u8; w * h * 3 / 2], vec![0u8; w * h * 4]);
        let t = Instant::now();
        (0..30).for_each(|_| assert!(convert(&yuv, &mut out, (w, h), (0.0, 0.22))));
        println!("{:.2} ms a frame", t.elapsed().as_secs_f64() * 1000.0 / 30.0);
    }
}
