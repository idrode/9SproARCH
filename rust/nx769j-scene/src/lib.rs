//! What the user puts on the lock screen with the Fondos app: the clock, the
//! date and icons, each with its font, size, stretch, colour and movements,
//! and the part of the picture that shows. One file for each wallpaper,
//! ~/Pictures/wallpapers/.lock/<file name>.json; without it, the ordinary
//! lock screen.
//!
//! nx769j-greeter and Fondos draw with this same code, so what the app shows
//! is what the lock screen will show. A picture depends only on the item, the
//! text and the seconds since the start: nothing is kept between frames.
//!
//! It runs inside the lock screen, built with panic = "abort": a panic here
//! would leave the phone locked without a keypad. So every number read from
//! the file is limited (`Item::sane`), and nothing is indexed or unwrapped.

mod fx;
mod shape;
mod style;

pub use fx::KINDS;
pub use shape::{ICONS, fonts};
pub use style::{Fx, Item, MAX_ITEMS, Style, View};

use cairo::Context;
use fx::Pose;
use shape::Shape;

pub type Rgb = (f64, f64, f64);

/// The theme's colours, for items without their own.
#[derive(Clone, Copy)]
pub struct Ink {
    pub main: Rgb,
    pub accent: Rgb,
}

impl Ink {
    pub fn of(neo: bool) -> Ink {
        if neo { Ink { main: (0.0, 0.0, 0.0), accent: (0.0, 1.0, 1.0) } }
        else { Ink { main: (1.0, 1.0, 1.0), accent: (0.0, 1.0, 0.718) } }
    }
}

/// "#rrggbb".
fn colour(s: &str) -> Option<Rgb> {
    let n = u32::from_str_radix(s.strip_prefix('#').filter(|h| h.len() == 6)?, 16).ok()?;
    let c = |shift: u32| ((n >> shift) & 255) as f64 / 255.0;
    Some((c(16), c(8), c(0)))
}

fn mix(a: Rgb, b: Rgb, k: f64) -> Rgb {
    let m = |a: f64, b: f64| a + (b - a) * k;
    (m(a.0, b.0), m(a.1, b.1), m(a.2, b.2))
}

/// One item, ready to draw.
pub struct Painter {
    item: Item,
    text: String,
    /// What it shows, and what it turns into (icons).
    shapes: Vec<Shape>,
    /// The characters of the "decode" movement.
    noise: Vec<Shape>,
}

impl Painter {
    pub fn new(item: &Item) -> Painter {
        let item = item.clone().sane();
        let mut p = Painter { noise: Vec::new(), shapes: Vec::new(), text: String::new(), item };
        if p.item.fx.iter().any(|f| f.kind == "decode") && p.item.kind != "icon" {
            p.noise = fx::NOISE.chars().map(|c| Shape::new(&p.item, &c.to_string())).collect();
        }
        p.tick();
        p
    }

    pub fn item(&self) -> &Item {
        &self.item
    }

    /// Other numbers for the same item; the letters are made again only if
    /// they change.
    pub fn set(&mut self, item: &Item) {
        let item = item.clone().sane();
        let same = |a: &Item, b: &Item| a.kind == b.kind && a.font == b.font && a.weight == b.weight && a.text == b.text
            && a.text2 == b.text2 && a.format == b.format && a.caps == b.caps
            && a.fx.iter().any(|f| f.kind == "decode") == b.fx.iter().any(|f| f.kind == "decode");
        if same(&item, &self.item) { self.item = item } else { *self = Painter::new(&item) }
    }

    /// The time or the date may have changed: true if the text did.
    pub fn tick(&mut self) -> bool {
        let text = self.item.now();
        if text == self.text && !self.shapes.is_empty() {
            return false;
        }
        self.shapes = vec![Shape::new(&self.item, &text)];
        if self.item.kind == "icon" && !self.item.text2.is_empty() {
            self.shapes.push(Shape::new(&self.item, &self.item.text2));
        }
        self.text = text;
        true
    }

    /// Letters to logical pixels, across and down.
    fn scale(&self) -> (f64, f64) {
        let k = self.item.size / shape::UNIT;
        (k * self.item.sx, k * self.item.sy)
    }

    /// Width and height of what is drawn, without movements nor rotation.
    pub fn size(&self) -> (f64, f64) {
        let (kx, ky) = self.scale();
        let gap = self.item.gap / kx.max(0.01);
        self.shapes.iter().fold((1.0, 1.0), |b: (f64, f64), s| (b.0.max(s.width(gap) * kx), b.1.max(s.height * ky)))
    }

    /// How far from its centre it may draw.
    pub fn reach(&self) -> (f64, f64) {
        let (w, h) = self.size();
        let (hw, hh) = (w / 2.0, h / 2.0);
        let a = self.item.rot.to_radians();
        let (mut x, mut y) = (hw * a.cos().abs() + hh * a.sin().abs(), hw * a.sin().abs() + hh * a.cos().abs());
        let (turns, grow, pad) = fx::reach(&self.item.fx, self.unit());
        if turns {
            let r = hw.hypot(hh);
            (x, y) = (r, r);
        }
        let glow = if self.item.fill == "glow" { self.glow() } else { 0.0 };
        let more = |v: f64| (v * grow + pad + glow + 6.0).ceil().clamp(8.0, 1400.0);
        (more(x), more(y))
    }

    /// What the movements' distances are measured with: 1 for a logo 84 high.
    fn unit(&self) -> f64 {
        (self.size().1 / 84.0).clamp(0.4, 2.0)
    }

    fn glow(&self) -> f64 {
        (self.item.size * 0.16).clamp(4.0, 34.0)
    }

    /// Seconds until the picture changes, at `t` seconds from the start.
    /// None: never by itself.
    pub fn next(&self, t: f64) -> Option<f64> {
        fx::next(&self.item.fx, t, self.text.chars().count())
    }

    /// Draws it with its centre at 0,0, in logical pixels.
    pub fn draw(&self, cr: &Context, t: f64, ink: Ink) {
        let main = colour(&self.item.color).unwrap_or(ink.main);
        let accent = colour(&self.item.color2).unwrap_or(ink.accent);
        let pose = Pose::at(&self.item.fx, t, self.text.chars().count(), self.unit());
        let alpha = self.item.alpha * pose.alpha;
        if alpha <= 0.004 || self.shapes.is_empty() {
            return;
        }
        let _ = cr.save();
        cr.translate(pose.dx, pose.dy);
        cr.rotate((self.item.rot + pose.rot).to_radians());
        // a scale of 0 breaks the context for good
        let safe = |v: f64| if v.abs() < 0.02 { 0.02 } else { v };
        cr.scale(safe(pose.sx), safe(pose.sy));
        let old = if self.shapes.len() > 1 { pose.which } else { 0 };
        let new = if self.shapes.len() > 1 { 1 - old } else { 0 };
        let main = mix(main, accent, pose.tint);
        match &pose.glitch {
            None => self.text(cr, old, &pose, (0.0, 0.0), main, accent, alpha),
            Some(g) => {
                let (w, _) = self.reach();
                let (_, tall) = self.size();
                let ghost = g.ghost;
                for s in &g.slices {
                    let _ = cr.save();
                    cr.rectangle(-w, -tall / 2.0 + s.y * tall, w * 2.0, s.h * tall);
                    cr.clip();
                    let i = if s.new { new } else { old };
                    self.text(cr, i, &pose, (s.dx - ghost, 0.0), accent, accent, alpha * 0.75);
                    self.text(cr, i, &pose, (s.dx + ghost, 0.0), main, accent, alpha * 0.35);
                    self.text(cr, i, &pose, (s.dx, 0.0), main, accent, alpha);
                    let _ = cr.restore();
                }
                let (wide, _) = self.size();
                for b in &g.blocks {
                    let (r, gr, bl) = if b.accent { accent } else { main };
                    cr.set_source_rgba(r, gr, bl, 0.85 * alpha);
                    cr.rectangle((b.x - 0.5) * wide, (b.y - 0.5) * tall, b.w, b.h);
                    let _ = cr.fill();
                }
            }
        }
        let _ = cr.restore();
    }

    /// The letters, with the copies of "decode" behind.
    #[allow(clippy::too_many_arguments)]
    fn text(&self, cr: &Context, which: usize, pose: &Pose, at: (f64, f64), c: Rgb, accent: Rgb, alpha: f64) {
        let Some(shape) = self.shapes.get(which) else { return };
        let none = Vec::new();
        for g in pose.decode.iter().flat_map(|d| &d.ghosts) {
            let c = if g.accent { accent } else { c };
            self.letters(cr, shape, &g.noise, pose, (at.0 + g.dx, at.1 + g.dy), c, accent, alpha * g.alpha, true);
        }
        let noise = pose.decode.as_ref().map_or(&none, |d| &d.noise);
        self.letters(cr, shape, noise, pose, at, c, accent, alpha, false);
    }

    #[allow(clippy::too_many_arguments)]
    fn letters(&self, cr: &Context, shape: &Shape, noise: &[Option<usize>], pose: &Pose, at: (f64, f64), c: Rgb,
               accent: Rgb, alpha: f64, plain: bool) {
        let (kx, ky) = self.scale();
        let gap = self.item.gap / kx.max(0.01);
        cr.new_path();
        let _ = cr.save();
        cr.translate(at.0, at.1);
        for (i, l) in shape.letters(gap).enumerate() {
            let dy = pose.wave.map_or(0.0, |(p, far)| ((p - i as f64 * 0.13) * std::f64::consts::TAU).sin() * far);
            // a character of noise takes the place of the letter, in its cell
            let noisy = noise.get(i).copied().flatten().filter(|_| !l.fixed)
                .and_then(|n| self.noise.get(n)).and_then(|s| s.first());
            let g = noisy.unwrap_or(l.glyph);
            g.trace(cr, (l.x, l.y + dy / ky.max(0.01)), (kx, ky));
        }
        let _ = cr.restore();
        let set = |a: f64| cr.set_source_rgba(c.0, c.1, c.2, a);
        let line = (self.item.size * 0.022).clamp(1.2, 6.0) * self.item.line;
        cr.set_line_join(cairo::LineJoin::Round);
        cr.set_line_cap(cairo::LineCap::Round);
        if self.item.fill == "glow" && !plain {
            let far = self.glow();
            set(alpha * 0.07);
            for k in [1.0, 0.72, 0.48, 0.28, 0.12] {
                cr.set_line_width(far * 2.0 * k);
                let _ = cr.stroke_preserve();
            }
        }
        if let Some(p) = pose.trace.filter(|_| !plain) {
            // the outline draws itself, then fills
            let long = (shape.longest * kx.max(ky)).max(1.0);
            let drawn = (p / 0.7).min(1.0);
            cr.set_dash(&[(long * drawn).max(0.01), long * 2.0], 0.0);
            cr.set_line_width(line);
            set(alpha);
            let _ = cr.stroke_preserve();
            cr.set_dash(&[], 0.0);
            if self.item.fill != "line" && p > 0.7 {
                set(alpha * (p - 0.7) / 0.3);
                let _ = cr.fill_preserve();
            }
            cr.new_path();
            return;
        }
        set(alpha);
        if let Some(p) = pose.shine.filter(|_| !plain) {
            let (w, h) = self.size();
            let (from, band) = (-w * 0.5 - h * 0.6, (w * 0.12).max(h * 0.25));
            let x = from + (w + h * 1.2) * p;
            let g = cairo::LinearGradient::new(x - band, -band * 0.4, x + band, band * 0.4);
            g.add_color_stop_rgba(0.0, c.0, c.1, c.2, alpha);
            g.add_color_stop_rgba(0.5, accent.0, accent.1, accent.2, alpha);
            g.add_color_stop_rgba(1.0, c.0, c.1, c.2, alpha);
            let _ = cr.set_source(&g);
        }
        if self.item.fill == "line" {
            cr.set_line_width(line);
            let _ = cr.stroke();
        } else {
            let _ = cr.fill();
        }
        cr.new_path();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn picture(p: &Painter, t: f64) -> Vec<u8> {
        let (x, y) = p.reach();
        let mut s = cairo::ImageSurface::create(cairo::Format::ARgb32, (x * 2.0) as i32, (y * 2.0) as i32).unwrap();
        {
            let cr = Context::new(&s).unwrap();
            cr.translate(x, y);
            p.draw(&cr, t, Ink::of(false));
            cr.status().unwrap();
        }
        s.data().unwrap().to_vec()
    }

    #[test]
    fn every_movement_draws_and_stays_inside() {
        for kind in KINDS {
            for item in [Item::clock(), Item::date(), Item::icon("\u{F303}", "\u{F359}")] {
                let fx = vec![Fx { kind: kind.to_string(), speed: 1.0, force: 2.0, rest: 0.5 }];
                let p = Painter::new(&Item { fx, ..item });
                let (x, y) = p.reach();
                let (w, h) = ((x * 2.0) as usize, (y * 2.0) as usize);
                let mut drawn = false;
                for i in 0..60 {
                    let px = picture(&p, i as f64 * 0.083);
                    drawn |= px.iter().any(|v| *v > 200);
                    let edge = |x: usize, y: usize| px[(y * w + x) * 4 + 3] > 40;
                    assert!(!(0..w).any(|x| edge(x, 0) || edge(x, h - 1)), "{kind} {} reaches the top or bottom", p.item.kind);
                    assert!(!(0..h).any(|y| edge(0, y) || edge(w - 1, y)), "{kind} {} reaches a side", p.item.kind);
                }
                assert!(drawn, "{kind} drew nothing");
            }
        }
    }

    #[test]
    fn as_big_as_it_says() {
        // digits of Oswald at 140 px are 114 high; an icon, its size
        let (w, h) = Painter::new(&Item { text: String::new(), ..Item::clock() }).size();
        assert!((330.0..365.0).contains(&w) && (100.0..125.0).contains(&h), "{w} {h}");
        let (_, h) = Painter::new(&Item::icon("\u{F303}", "")).size();
        assert!((h - 84.0).abs() < 0.5, "{h}");
    }

    #[test]
    fn a_broken_file_does_no_harm() {
        assert!(Style::parse("{").is_none());
        assert!(Style::parse(r#"{"items":[{"kind":"clock","size":"big"}]}"#).is_none());
        let s = Style::parse(r##"{"shade":9,"view":{"x":-4,"y":1e300,"zoom":0},"items":[
            {"kind":"clock","size":1e300,"sx":-3,"sy":0,"gap":1e9,"x":1e12,"rot":1e30,"color":"#ñ0000","weight":-5,
             "fx":[{"kind":"glitch","speed":0,"force":1e9,"rest":-3},{"kind":"nope"}]},
            {"kind":"icon","text":""},{"kind":"icon","text":"\u0000"},{"kind":"what"}]}"##).unwrap();
        for i in &s.items {
            let p = Painter::new(i);
            for t in [0.0, 0.3, 1e9, -5.0, f64::NAN] {
                picture(&p, t);
                assert!(p.next(t).is_none_or(|n| n >= 0.01));
            }
        }
    }

    #[test]
    fn view_stays_in_the_picture() {
        for (iw, ih) in [(4000, 1000), (1000, 4000), (558, 1240), (3, 3)] {
            for v in [View::default(), View { x: 0.0, y: 1.0, zoom: 3.0 }, View { x: 0.9, y: 0.1, zoom: 1.0 }] {
                let (x, y, w, h) = v.part((iw, ih), (1116, 2480));
                assert!(x >= 0 && y >= 0 && w > 0 && h > 0 && x + w <= iw && y + h <= ih, "{x} {y} {w} {h} of {iw} {ih}");
            }
        }
    }
}
