//! Letters and icons as outlines. They are made once at one size and then
//! only scaled, so stretching or resizing costs nothing.

use crate::style::Item;
use cairo::{Context, PathSegment};
use pango::FontDescription;

/// The size the outlines are made at.
pub const UNIT: f64 = 200.0;
/// The font of the icons, also the date's by default.
pub const ICONS: &str = "CaskaydiaCove NF";

type Point = (f64, f64);

/// An outline with its centre at 0,0 (across: its ink; down: see `Shape`).
#[derive(Clone, Default)]
pub struct Glyph {
    path: Vec<PathSegment>,
}

fn points(s: &PathSegment) -> Vec<Point> {
    match *s {
        PathSegment::MoveTo(p) | PathSegment::LineTo(p) => vec![p],
        PathSegment::CurveTo(a, b, c) => vec![a, b, c],
        PathSegment::ClosePath => vec![],
    }
}

fn moved(path: &[PathSegment], f: impl Fn(Point) -> Point) -> Vec<PathSegment> {
    path.iter().map(|s| match *s {
        PathSegment::MoveTo(p) => PathSegment::MoveTo(f(p)),
        PathSegment::LineTo(p) => PathSegment::LineTo(f(p)),
        PathSegment::CurveTo(a, b, c) => PathSegment::CurveTo(f(a), f(b), f(c)),
        PathSegment::ClosePath => PathSegment::ClosePath,
    }).collect()
}

/// x0, y0, x1, y1; None without ink.
fn bounds(path: &[PathSegment]) -> Option<(f64, f64, f64, f64)> {
    let b = path.iter().flat_map(points).fold((f64::MAX, f64::MAX, f64::MIN, f64::MIN),
        |b, (x, y)| (b.0.min(x), b.1.min(y), b.2.max(x), b.3.max(y)));
    (b.2 > b.0 && b.3 > b.1).then_some(b)
}

/// The longest of its contours.
fn longest(path: &[PathSegment]) -> f64 {
    let (mut best, mut now, mut at) = (0.0f64, 0.0, (0.0, 0.0));
    let far = |a: Point, b: Point| (a.0 - b.0).hypot(a.1 - b.1);
    for s in path {
        match *s {
            PathSegment::MoveTo(p) => { best = best.max(now); now = 0.0; at = p }
            PathSegment::LineTo(p) => { now += far(at, p); at = p }
            // between the chord and its control lines
            PathSegment::CurveTo(a, b, c) => { now += (far(at, c) + far(at, a) + far(a, b) + far(b, c)) / 2.0; at = c }
            PathSegment::ClosePath => now += UNIT, // the way back is not known: plenty
        }
    }
    best.max(now)
}

impl Glyph {
    /// Adds it to the path, at a place of the shape.
    pub fn trace(&self, cr: &Context, (x, y): Point, (kx, ky): Point) {
        let f = |p: Point| ((p.0 + x) * kx, (p.1 + y) * ky);
        for s in &self.path {
            match *s {
                PathSegment::MoveTo(p) => { let p = f(p); cr.move_to(p.0, p.1) }
                PathSegment::LineTo(p) => { let p = f(p); cr.line_to(p.0, p.1) }
                PathSegment::CurveTo(a, b, c) => {
                    let (a, b, c) = (f(a), f(b), f(c));
                    cr.curve_to(a.0, a.1, b.0, b.1, c.0, c.1)
                }
                PathSegment::ClosePath => cr.close_path(),
            }
        }
    }
}

struct Cell {
    glyph: Glyph,
    wide: f64,
    /// Noise never takes its place (":" and spaces).
    fixed: bool,
}

pub struct Shape {
    lines: Vec<Vec<Cell>>,
    /// From one line to the next.
    pitch: f64,
    pub height: f64,
    pub longest: f64,
}

pub struct Letter<'a> {
    pub glyph: &'a Glyph,
    pub x: f64,
    pub y: f64,
    pub fixed: bool,
}

/// Makes outlines in one font.
struct Maker {
    cr: Context,
    layout: pango::Layout,
}

impl Maker {
    fn new(font: &str, weight: i32) -> Option<Maker> {
        let s = cairo::ImageSurface::create(cairo::Format::A8, 1, 1).ok()?;
        let cr = Context::new(&s).ok()?;
        let layout = pangocairo::functions::create_layout(&cr);
        let mut o = cairo::FontOptions::new().ok()?;
        o.set_hint_style(cairo::HintStyle::None);
        o.set_hint_metrics(cairo::HintMetrics::Off);
        pangocairo::functions::context_set_font_options(&layout.context(), Some(&o));
        let mut d = FontDescription::new();
        d.set_family(font);
        d.set_weight(weight_of(weight));
        d.set_absolute_size(UNIT * pango::SCALE as f64);
        layout.set_font_description(Some(&d));
        Some(Maker { cr, layout })
    }

    /// The outline, from the start of its cell and its line's top; and its width.
    fn outline(&self, text: &str) -> (Vec<PathSegment>, f64) {
        self.layout.set_text(text);
        self.cr.new_path();
        self.cr.move_to(0.0, 0.0);
        pangocairo::functions::layout_path(&self.cr, &self.layout);
        let all: Vec<PathSegment> = self.cr.copy_path().map(|p| p.iter().collect()).unwrap_or_default();
        // cairo leaves moves with nothing drawn from them: they are no ink
        let path = all.iter().zip(all.iter().skip(1).map(Some).chain([None]))
            .filter(|(s, next)| !matches!((s, next), (PathSegment::MoveTo(_), None | Some(PathSegment::MoveTo(_)))))
            .map(|(s, _)| *s).collect();
        self.cr.new_path();
        (path, self.layout.extents().1.width() as f64 / pango::SCALE as f64)
    }
}

fn weight_of(w: i32) -> pango::Weight {
    use pango::Weight::*;
    match w {
        ..150 => Thin,
        150..250 => Ultralight,
        250..350 => Light,
        350..450 => Normal,
        450..550 => Medium,
        550..650 => Semibold,
        650..750 => Bold,
        750..850 => Ultrabold,
        _ => Heavy,
    }
}

/// Only its large pieces: Arch's logo comes with a tiny "TM" that would push
/// it off the centre.
fn without_specks(path: Vec<PathSegment>) -> Vec<PathSegment> {
    let Some(all) = bounds(&path) else { return path };
    let mut parts: Vec<Vec<PathSegment>> = Vec::new();
    for s in path {
        match parts.last_mut() {
            Some(p) if !matches!(s, PathSegment::MoveTo(_)) => p.push(s),
            _ => parts.push(vec![s]),
        }
    }
    let least = (all.3 - all.1) * 0.1;
    parts.retain(|p| bounds(p).is_some_and(|b| b.3 - b.1 > least));
    parts.concat()
}

impl Shape {
    pub fn new(item: &Item, text: &str) -> Shape {
        let mut s = Shape { lines: Vec::new(), pitch: 0.0, height: 1.0, longest: 1.0 };
        let icon = item.kind == "icon";
        let Some(m) = Maker::new(if icon { ICONS } else { &item.font }, if icon { 400 } else { item.weight }) else { return s };
        if icon {
            let (path, _) = m.outline(text);
            let path = if text == "\u{F303}" { without_specks(path) } else { path };
            if let Some(b) = bounds(&path) {
                // as high as the size says; very wide ones, as wide
                let k = UNIT / (b.3 - b.1).max((b.2 - b.0) / 1.6);
                let (cx, cy) = ((b.0 + b.2) / 2.0, (b.1 + b.3) / 2.0);
                let path = moved(&path, |p| ((p.0 - cx) * k, (p.1 - cy) * k));
                s.longest = longest(&path);
                s.height = (b.3 - b.1) * k;
                s.lines.push(vec![Cell { glyph: Glyph { path }, wide: (b.2 - b.0) * k, fixed: false }]);
            }
            return s;
        }
        // all the lines are placed by a digit's or a capital's height
        let clock = item.kind == "clock";
        let (top, bottom) = bounds(&m.outline(if clock { "0" } else { "H" }).0).map_or((0.0, UNIT), |b| (b.1, b.3));
        let middle = (top + bottom) / 2.0;
        // digits in cells of one width: nothing moves while they change
        let digit = if clock { ('0'..='9').map(|c| m.outline(&c.to_string()).1).fold(1.0, f64::max) } else { 0.0 };
        for line in text.split('\n') {
            s.lines.push(line.chars().map(|c| {
                let (path, wide) = m.outline(&c.to_string());
                let cell = if clock && c != ':' { digit } else { wide };
                // the clock's in the middle of their cells, by their ink
                let cx = if clock { bounds(&path).map_or(0.0, |b| (b.0 + b.2) / 2.0) } else { wide / 2.0 };
                let path = moved(&path, |p| (p.0 - cx, p.1 - middle));
                s.longest = s.longest.max(longest(&path));
                Cell { glyph: Glyph { path }, wide: cell, fixed: c == ':' || c == ' ' }
            }).collect());
        }
        s.pitch = (bottom - top) * if clock { 1.16 } else { 1.6 };
        s.height = (bottom - top) + s.pitch * (s.lines.len() as f64 - 1.0);
        s
    }

    fn line_width(line: &[Cell], gap: f64) -> f64 {
        line.iter().map(|c| c.wide).sum::<f64>() + gap * (line.len() as f64 - 1.0).max(0.0)
    }

    pub fn width(&self, gap: f64) -> f64 {
        self.lines.iter().map(|l| Self::line_width(l, gap)).fold(1.0, f64::max)
    }

    pub fn first(&self) -> Option<&Glyph> {
        self.lines.first()?.first().map(|c| &c.glyph)
    }

    /// Each letter and the place of its centre, from the shape's.
    pub fn letters(&self, gap: f64) -> impl Iterator<Item = Letter<'_>> {
        let up = self.pitch * (self.lines.len() as f64 - 1.0) / 2.0;
        self.lines.iter().enumerate().flat_map(move |(n, line)| {
            let mut x = -Self::line_width(line, gap) / 2.0;
            line.iter().map(move |c| {
                let at = x + c.wide / 2.0;
                x += c.wide + gap;
                Letter { glyph: &c.glyph, x: at, y: n as f64 * self.pitch - up, fixed: c.fixed }
            })
        })
    }
}

/// The fonts worth choosing for a clock: those for one script or for symbols
/// are left out, the showy ones go first.
pub fn fonts() -> Vec<String> {
    use pango::prelude::*;
    const FIRST: [&str; 20] = [
        "Oswald", "Bebas Neue", "Anton", "Six Caps", "Orbitron", "Audiowide", "Michroma", "Unbounded", "Righteous",
        "Space Grotesk", "Monoton", "Rubik Glitch", "Press Start 2P", "VT323", "Major Mono Display", "Playfair Display",
        "Pacifico", ICONS, "Roboto", "Roboto Condensed"];
    let out = |n: &str| (n.starts_with("Noto ") && n != "Noto Sans" && n != "Noto Serif") || n.contains("Symbols")
        || (n.starts_with("Caskaydia") && n != ICONS) || n.contains("Math") || n == "D050000L"
        || matches!(n, "Sans" | "Serif" | "Monospace" | "System-ui");
    let mut all: Vec<String> = pangocairo::FontMap::default().list_families().iter()
        .map(|f| f.name().to_string()).filter(|n| !out(n)).collect();
    // the Nerd Font goes by two names
    if !all.iter().any(|n| n == ICONS) { all.push(ICONS.into()) }
    all.sort_by_key(|n| (FIRST.iter().position(|f| f == n).unwrap_or(99), n.to_lowercase()));
    all.dedup();
    all
}
