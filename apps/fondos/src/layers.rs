//! A picture and its layers. Those "in front" make the mask the lock screen
//! reads (white = over the clock), with the finger's strokes on top of all.

use std::path::Path;
use std::sync::Arc;

use image::{imageops, DynamicImage, GrayImage, ImageDecoder, ImageReader, RgbImage, Rgba, RgbaImage};

/// The screen, in pixels, and its scale.
pub const W: u32 = 1116;
pub const H: u32 = 2480;
const SCALE: i32 = 2;

/// A picture as it is seen (the camera's rotation applied), and whether it
/// had to be rotated.
pub fn open(path: &Path) -> Result<(RgbImage, bool), String> {
    let e = |e: image::ImageError| format!("No se pudo abrir la foto: {e}");
    let mut dec = ImageReader::open(path).and_then(|r| r.with_guessed_format())
        .map_err(|e| format!("No se pudo abrir la foto: {e}"))?.into_decoder().map_err(e)?;
    let o = dec.orientation().unwrap_or(image::metadata::Orientation::NoTransforms);
    let mut img = DynamicImage::from_decoder(dec).map_err(e)?;
    img.apply_orientation(o);
    Ok((img.to_rgb8(), o != image::metadata::Orientation::NoTransforms))
}

/// Scaled to just cover the screen.
pub fn cover(img: &RgbImage) -> RgbImage {
    let (w, h) = (img.width() as f64, img.height() as f64);
    let s = (W as f64 / w).max(H as f64 / h);
    let size = (((w * s).ceil() as u32).max(W), ((h * s).ceil() as u32).max(H));
    if size == img.dimensions() { img.clone() } else { imageops::resize(img, size.0, size.1, imageops::FilterType::CatmullRom) }
}

type Mask = Arc<Vec<u8>>;

#[derive(Clone)]
struct State {
    layers: Vec<(Mask, bool)>,
    add: Mask,
    erase: Mask,
}

pub struct Doc {
    pub img: RgbImage,
    now: State,
    past: Vec<State>,
}

/// Where the lock screen will put the clock (its top, in logical pixels).
pub enum Place {
    At(i32),
    /// The layers cover too much of the time.
    Hidden,
    /// They do not reach it.
    Below,
}

impl Doc {
    /// `img`: covering the screen (`cover`).
    pub fn new(img: RgbImage) -> Doc {
        let empty = Arc::new(vec![0u8; (img.width() * img.height()) as usize]);
        Doc { now: State { layers: vec![], add: empty.clone(), erase: empty }, past: vec![], img }
    }

    fn size(&self) -> (usize, usize) {
        (self.img.width() as usize, self.img.height() as usize)
    }

    fn remember(&mut self) {
        self.past.push(self.now.clone());
        if self.past.len() > 20 {
            self.past.remove(0);
        }
    }

    pub fn undo(&mut self) {
        if let Some(s) = self.past.pop() {
            self.now = s;
        }
    }

    pub fn can_undo(&self) -> bool {
        !self.past.is_empty()
    }

    pub fn on(&self) -> Vec<bool> {
        self.now.layers.iter().map(|l| l.1).collect()
    }

    /// A mask saved before, as the only layer.
    pub fn set_saved(&mut self, m: &GrayImage) {
        let (w, h) = self.img.dimensions();
        let m = if m.dimensions() == (w, h) { m.clone() } else { imageops::resize(m, w, h, imageops::FilterType::Triangle) };
        if m.as_raw().iter().any(|v| *v > 127) {
            self.now.layers = vec![(Arc::new(m.into_raw()), true)];
        }
    }

    /// The model's subject: without the faint haze, one layer for each piece
    /// that is not tiny (the largest first). Takes the place of what there was.
    pub fn set_subject(&mut self, m: &GrayImage) {
        let (w, h) = self.size();
        let m: Vec<u8> = m.as_raw().iter().map(|v| ((*v as i32 - 40) * 255 / 190).clamp(0, 255) as u8).collect();
        let mut seen = vec![false; m.len()];
        let mut found: Vec<(usize, Vec<usize>)> = vec![];
        for start in 0..m.len() {
            if seen[start] || m[start] == 0 {
                continue;
            }
            seen[start] = true;
            let (mut px, mut i, mut solid) = (vec![start], 0, 0);
            while i < px.len() {
                let p = px[i];
                i += 1;
                solid += (m[p] > 230) as usize;
                let (x, y) = (p % w, p / w);
                for (ok, q) in [(x > 0, p.wrapping_sub(1)), (x + 1 < w, p + 1), (y > 0, p.wrapping_sub(w)), (y + 1 < h, p + w)] {
                    if ok && !seen[q] && m[q] > 0 {
                        seen[q] = true;
                        px.push(q);
                    }
                }
            }
            if solid > m.len() / 500 {
                found.push((solid, px));
            }
        }
        found.sort_by_key(|f| std::cmp::Reverse(f.0));
        self.remember();
        let empty = Arc::new(vec![0u8; m.len()]);
        self.now = State { add: empty.clone(), erase: empty, layers: found.into_iter().take(8).map(|(_, px)| {
            let mut l = vec![0u8; m.len()];
            px.iter().for_each(|p| l[*p] = m[*p]);
            (Arc::new(l), true)
        }).collect() };
    }

    pub fn toggle(&mut self, i: usize) {
        if i < self.now.layers.len() {
            self.remember();
            self.now.layers[i].1 ^= true;
        }
    }

    /// A tap (fractions of the picture): the layer there goes in front or
    /// back; where there is none, a new one with what looks alike around.
    pub fn tap(&mut self, fx: f64, fy: f64) -> bool {
        let (w, h) = self.size();
        let (x, y) = (((fx * w as f64) as usize).min(w - 1), ((fy * h as f64) as usize).min(h - 1));
        let p = y * w + x;
        if let Some(i) = self.now.layers.iter().rposition(|l| l.0[p] > 127) {
            self.toggle(i);
            return true;
        }
        if self.now.layers.len() >= 12 {
            return false;
        }
        match self.alike(x, y) {
            Some(l) => {
                self.remember();
                self.now.layers.push((Arc::new(l), true));
                true
            }
            None => false,
        }
    }

    /// The area around a point of about its colour, found at a quarter of
    /// the size (which also hides the noise) with its edge softened.
    fn alike(&self, x: usize, y: usize) -> Option<Vec<u8>> {
        let (w, h) = self.img.dimensions();
        let (sw, sh) = (w / 4, h / 4);
        let s = imageops::blur(&imageops::thumbnail(&self.img, sw, sh), 1.0);
        let far = |a: &image::Rgb<u8>, b: &image::Rgb<u8>| (0..3).map(|c| (a[c] as i32 - b[c] as i32).pow(2)).sum::<i32>();
        let start = ((x as u32 / 4).min(sw - 1), (y as u32 / 4).min(sh - 1));
        let seed = *s.get_pixel(start.0, start.1);
        let mut m = GrayImage::new(sw, sh);
        m.put_pixel(start.0, start.1, image::Luma([255]));
        let mut todo = vec![start];
        let mut n = 0u32;
        while let Some((x, y)) = todo.pop() {
            n += 1;
            let here = *s.get_pixel(x, y);
            for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let (a, b) = (x as i32 + dx, y as i32 + dy);
                if a < 0 || b < 0 || a >= sw as i32 || b >= sh as i32 {
                    continue;
                }
                let (a, b) = (a as u32, b as u32);
                let q = s.get_pixel(a, b);
                // near the first colour, and no edge in between
                if m.get_pixel(a, b)[0] == 0 && far(q, &seed) < 55 * 55 && far(q, &here) < 16 * 16 {
                    m.put_pixel(a, b, image::Luma([255]));
                    todo.push((a, b));
                }
            }
        }
        if n < sw * sh / 1000 {
            return None;
        }
        // closes the pinholes: grown and shrunk back by the blur's threshold
        let mut m = imageops::blur(&m, 1.5);
        m.pixels_mut().for_each(|p| p[0] = ((p[0] as i32 - 70) * 255 / 90).clamp(0, 255) as u8);
        Some(imageops::resize(&m, w, h, imageops::FilterType::Triangle).into_raw())
    }

    /// A finger's stroke: points and radius as fractions of the picture's
    /// width and height (radius: width).
    pub fn stroke(&mut self, pts: &[(f64, f64)], radius: f64, add: bool) {
        if pts.is_empty() {
            return;
        }
        self.remember();
        let (w, h) = self.size();
        let r = (radius * w as f64).max(2.0);
        let soft = (r * 0.15).clamp(1.5, 8.0);
        let pts: Vec<(f64, f64)> = pts.iter().map(|p| (p.0 * w as f64, p.1 * h as f64)).collect();
        let (to, from) = if add { (&mut self.now.add, &mut self.now.erase) } else { (&mut self.now.erase, &mut self.now.add) };
        let (to, from) = (Arc::make_mut(to), Arc::make_mut(from));
        for i in 0..pts.len() {
            let (a, b) = (pts[i.saturating_sub(1)], pts[i]);
            let range = |a: f64, b: f64, max: usize| (((a.min(b) - r).max(0.0)) as usize, ((a.max(b) + r + 1.0).clamp(0.0, max as f64)) as usize);
            let ((x0, x1), (y0, y1)) = (range(a.0, b.0, w), range(a.1, b.1, h));
            let (dx, dy) = (b.0 - a.0, b.1 - a.1);
            let len = (dx * dx + dy * dy).max(1e-9);
            for y in y0..y1 {
                for x in x0..x1 {
                    let (px, py) = (x as f64 - a.0, y as f64 - a.1);
                    let t = ((px * dx + py * dy) / len).clamp(0.0, 1.0);
                    let d = ((px - t * dx).powi(2) + (py - t * dy).powi(2)).sqrt();
                    let v = (((r - d) / soft).clamp(0.0, 1.0) * 255.0) as u8;
                    let k = y * w + x;
                    if v > to[k] {
                        to[k] = v;
                    }
                    from[k] = from[k].min(255 - v);
                }
            }
        }
    }

    pub fn mask(&self) -> GrayImage {
        let mut m = self.now.add.to_vec();
        for (l, _) in self.now.layers.iter().filter(|l| l.1) {
            m.iter_mut().zip(l.iter()).for_each(|(a, b)| *a = (*a).max(*b));
        }
        m.iter_mut().zip(self.now.erase.iter()).for_each(|(a, e)| *a = (*a as u32 * (255 - *e as u32) / 255) as u8);
        GrayImage::from_raw(self.img.width(), self.img.height(), m).expect("size")
    }

    /// What goes in front, on nothing.
    pub fn front(&self, mask: &GrayImage) -> RgbaImage {
        let mut out = RgbaImage::new(self.img.width(), self.img.height());
        for ((o, p), m) in out.pixels_mut().zip(self.img.pixels()).zip(mask.as_raw()) {
            if *m > 0 {
                *o = Rgba([p[0], p[1], p[2], *m]);
            }
        }
        out
    }
}

/// The same search as the lock screen's (depth.rs `cut`, clock.rs): keep
/// both alike.
pub fn place(mask: &GrayImage) -> Place {
    const PAD: i32 = 20;
    const WIDTH: i32 = 380;
    const HEIGHT: i32 = 150;
    let (w, h) = (W as i32, H as i32);
    let (ox, oy) = ((mask.width() as i32 - w) / 2, (mask.height() as i32 - h) / 2);
    let left = (w / SCALE - WIDTH) / 2;
    let first = (WIDTH as f64 - 4.0 * 74.0 - 38.0) / 2.0;
    let mut top = None;
    let mut hidden = false;
    for t in (120..=h / SCALE / 2 - HEIGHT).step_by(4) {
        let digits = [0.0, 74.0, 186.0, 260.0].map(|d| {
            let x0 = left as f64 + first + d;
            let (mut sum, mut n) = (0u64, 0u64);
            for y in ((t + PAD) * SCALE..(t + HEIGHT - PAD) * SCALE).step_by(4) {
                for x in ((x0 * SCALE as f64) as i32..((x0 + 74.0) * SCALE as f64) as i32).step_by(4) {
                    sum += mask.get_pixel((x + ox) as u32, (y + oy) as u32)[0] as u64;
                    n += 1;
                }
            }
            sum as f64 / (n * 255) as f64
        });
        let all = digits.iter().sum::<f64>() / 4.0;
        if all > 0.18 || digits.iter().any(|d| *d > 0.32) {
            hidden = true;
            break;
        }
        if all >= 0.03 {
            top = Some(t);
        }
    }
    match top {
        Some(t) => Place::At(t),
        None if hidden => Place::Hidden,
        None => Place::Below,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn doc() -> Doc {
        // a red block at the bottom, a small green one apart, on grey
        let mut img = RgbImage::from_pixel(W, H, image::Rgb([90, 90, 90]));
        for (x, y, p) in img.enumerate_pixels_mut() {
            if y > 900 && (300..800).contains(&x) { *p = image::Rgb([200, 20, 20]) }
            if (100..300).contains(&y) && (100..300).contains(&x) { *p = image::Rgb([20, 200, 20]) }
        }
        Doc::new(img)
    }

    #[test]
    fn pieces_tap_stroke_undo() {
        let mut d = doc();
        let m = GrayImage::from_fn(W, H, |x, y| image::Luma([
            if (y > 900 && (300..800).contains(&x)) || ((100..300).contains(&y) && (100..300).contains(&x)) { 255 } else { 0 }]));
        d.set_subject(&m);
        assert_eq!(d.on(), [true, true]);
        assert!(d.tap(200.0 / W as f64, 200.0 / H as f64)); // the small one, to the back
        assert_eq!(d.on(), [true, false]);
        assert_eq!(d.mask().get_pixel(200, 200)[0], 0);
        d.stroke(&[(0.5, 0.8)], 0.05, false);
        assert_eq!(d.mask().get_pixel(W / 2, H * 8 / 10)[0], 0);
        d.stroke(&[(0.5, 0.8)], 0.05, true);
        assert_eq!(d.mask().get_pixel(W / 2, H * 8 / 10)[0], 255);
        d.undo();
        assert_eq!(d.mask().get_pixel(W / 2, H * 8 / 10)[0], 0);
    }

    #[test]
    fn tap_makes_a_layer() {
        let mut d = doc();
        assert!(d.tap(0.5, 0.7));
        let m = d.mask();
        assert_eq!((m.get_pixel(550, 1800)[0], m.get_pixel(50, 1800)[0]), (255, 0));
    }

    #[test]
    fn places() {
        let block = |top: u32| GrayImage::from_fn(W, H, |_, y| image::Luma([if y > top { 255 } else { 0 }]));
        assert!(matches!(place(&block(2000)), Place::Below));
        assert!(matches!(place(&block(100)), Place::Hidden));
        assert!(matches!(place(&block(900)), Place::At(t) if (120..470).contains(&t)));
    }
}
