//! Depth: the wallpaper's subject in front of the clock, as on other
//! phones. The subject comes from a mask made beforehand (white = subject),
//! ~/Pictures/wallpapers/.depth/<wallpaper's file name>.png, by
//! scripts/nx769j-depth. No mask, or no good place for the clock: the
//! ordinary screen.
//!
//! The subject is drawn by the clock itself, over its digits only, so it
//! can never cover a call, an alarm or the keypad.

use crate::clock;
use gtk::gdk_pixbuf::{InterpType, Pixbuf};
use gtk::cairo;

/// Rows of the clock's area above and below its digits.
const PAD: i32 = 20;
/// How much of one digit, and of the whole time, may be hidden: it must
/// still be read at a glance.
const MAX_DIGIT: f64 = 0.32;
const MAX_TIME: f64 = 0.18;
/// Less than this hidden is not worth moving the clock.
const MIN_TIME: f64 = 0.03;

/// The subject's pixels behind the clock (premultiplied BGRA, already with
/// the screen's shade), found in a worker thread.
pub struct Cut {
    bytes: Vec<u8>,
    width: i32,
    height: i32,
    /// Where they are on the screen, in its pixels.
    x: i32,
    y: i32,
    scale: i32,
    /// Top of the clock's area, in logical pixels.
    pub top: i32,
}

/// `sharp`: the wallpaper scaled to cover a screen of `w` x `h` pixels
/// (centred). `shade`: grey level and opacity of the shade over it.
/// The clock goes between `min_top` and `max_top`.
pub fn cut(path: &std::path::Path, sharp: &Pixbuf, (w, h, scale): (i32, i32, i32), shade: (f64, f64),
           (min_top, max_top): (i32, i32)) -> Option<Cut> {
    if !path.exists() {
        return None;
    }
    let mask = Pixbuf::from_file(path).ok()?;
    let mask = if (mask.width(), mask.height()) == (sharp.width(), sharp.height()) { mask }
        else { mask.scale_simple(sharp.width(), sharp.height(), InterpType::Bilinear)? };
    let (ox, oy) = ((sharp.width() - w) / 2, (sharp.height() - h) / 2);
    let (mpx, mstride, mn) = (mask.read_pixel_bytes(), mask.rowstride() as usize, mask.n_channels() as usize);
    // x, y: pixels of the screen
    let at = |x: i32, y: i32| mpx[(y + oy) as usize * mstride + (x + ox) as usize * mn];

    let covered = |x0: f64, x1: f64, y0: i32, y1: i32| {
        let (mut sum, mut n) = (0u64, 0u64);
        for y in (y0 * scale..(y1 * scale).min(h)).step_by(4) {
            for x in ((x0 * scale as f64) as i32..(x1 * scale as f64) as i32).step_by(4) {
                if (0..w).contains(&x) {
                    sum += at(x, y) as u64;
                    n += 1;
                }
            }
        }
        sum as f64 / (n.max(1) * 255) as f64
    };
    // the lowest place, going down, where the time still reads
    let left = (w / scale - clock::WIDTH) / 2;
    let mut top = None;
    for t in (min_top..=max_top).step_by(4) {
        let digits: Vec<f64> = clock::digit_cells().iter()
            .map(|(a, b)| covered(left as f64 + a, left as f64 + b, t + PAD, t + clock::HEIGHT - PAD)).collect();
        let all = digits.iter().sum::<f64>() / digits.len() as f64;
        if all > MAX_TIME || digits.iter().any(|d| *d > MAX_DIGIT) {
            break;
        }
        if all >= MIN_TIME {
            top = Some(t);
        }
    }
    let top = top?;

    // the clock's columns, from the screen's top to its lowest place
    let (x, y) = (left * scale, 0);
    let (width, height) = (clock::WIDTH * scale, ((top + clock::HEIGHT) * scale).min(h));
    if x < 0 {
        return None;
    }
    let bytes = pixels(&mask, sharp, (x + ox, y + oy, width, height), shade);
    Some(Cut { bytes, width, height, x, y, scale, top })
}

/// The subject over the whole screen, for a layout of the user's own.
/// `mask` and `sharp`: as large as the screen.
pub fn whole(mask: &Pixbuf, sharp: &Pixbuf, scale: i32, shade: (f64, f64)) -> Cut {
    let (width, height) = (sharp.width().min(mask.width()), sharp.height().min(mask.height()));
    Cut { bytes: pixels(mask, sharp, (0, 0, width, height), shade), width, height, x: 0, y: 0, scale, top: 0 }
}

/// A part (x, y, width, height) of the picture where the mask lets it show.
fn pixels(mask: &Pixbuf, sharp: &Pixbuf, (x, y, width, height): (i32, i32, i32, i32), (grey, opacity): (f64, f64)) -> Vec<u8> {
    let (mpx, mstride, mn) = (mask.read_pixel_bytes(), mask.rowstride() as usize, mask.n_channels() as usize);
    let (spx, sstride, sn) = (sharp.read_pixel_bytes(), sharp.rowstride() as usize, sharp.n_channels() as usize);
    let mut bytes = vec![0u8; (width * height * 4) as usize];
    for row in 0..height {
        for col in 0..width {
            let (px, py) = ((x + col) as usize, (y + row) as usize);
            let a = mpx[py * mstride + px * mn] as f64 / 255.0;
            if a < 0.02 {
                continue;
            }
            let s = py * sstride + px * sn;
            let d = ((row * width + col) * 4) as usize;
            let c = |v: u8| ((v as f64 * (1.0 - opacity) + grey * 255.0 * opacity) * a).round() as u8;
            let px = [c(spx[s + 2]), c(spx[s + 1]), c(spx[s]), (a * 255.0).round() as u8];
            bytes[d..d + 4].copy_from_slice(&px);
        }
    }
    bytes
}

/// The same, ready to draw (UI thread).
pub struct Layer {
    surface: cairo::ImageSurface,
    x: f64,
    y: f64,
    scale: f64,
}

impl Layer {
    pub fn new(cut: Cut) -> Option<Layer> {
        let surface = cairo::ImageSurface::create_for_data(
            cut.bytes, cairo::Format::ARgb32, cut.width, cut.height, cut.width * 4).ok()?;
        Some(Layer { surface, x: cut.x as f64, y: cut.y as f64, scale: cut.scale as f64 })
    }

    /// Draws it in a widget whose corner is at (`x`, `y`) of the screen.
    pub fn draw(&self, cr: &cairo::Context, x: f64, y: f64, alpha: f64) {
        let _ = cr.save();
        cr.scale(1.0 / self.scale, 1.0 / self.scale);
        if cr.set_source_surface(&self.surface, self.x - x * self.scale, self.y - y * self.scale).is_ok() {
            cr.source().set_filter(cairo::Filter::Nearest);
            let _ = cr.paint_with_alpha(alpha);
        }
        let _ = cr.restore();
    }
}
