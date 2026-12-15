//! The logos under the lock screen's clock: Arch's breaks up like a bad
//! signal (slices pushed sideways, mint and white copies, stray blocks) and
//! settles as Hyprland's, then back, for ever. Both are glyphs of the
//! clock's own font (Nerd Fonts' nf-linux-*), drawn as cairo paths.
//!
//! Between changes nothing is redrawn. Each step rolls its dice once and
//! keeps them, so a redraw for another reason shows the same picture.

use gtk::prelude::*;
use gtk::{cairo, glib};
use std::cell::{Cell, OnceCell, RefCell};
use std::rc::Rc;
use std::time::Duration;

const LOGOS: [&str; 2] = ["\u{F303}", "\u{F359}"]; // archlinux, hyprland
const FONT: &str = "CaskaydiaCove NF";
const MINT: (f64, f64, f64) = (0.0, 1.0, 0.718);
/// White, or the neo theme's black.
fn white() -> (f64, f64, f64) {
    (crate::ink(), crate::ink(), crate::ink())
}

const WIDTH: i32 = 200;
const HEIGHT: i32 = 112;
const LOGO: f64 = 84.0; // height of the logos

const STEP: Duration = Duration::from_millis(45);
const REST: Duration = Duration::from_millis(3500);
const FIRST_REST: Duration = Duration::from_millis(1600);
const BREAK: u32 = 8; // steps the old logo only breaks up
const MIX: u32 = 12; // steps its slices turn into the new one
const SETTLE: u32 = 5; // steps the new one still shakes

/// A horizontal band of the picture.
struct Slice {
    y: f64,
    h: f64,
    dx: f64,
    logo: usize,
}

struct Block {
    x: f64,
    y: f64,
    w: f64,
    h: f64,
    mint: bool,
}

#[derive(Default)]
struct Frame {
    slices: Vec<Slice>,
    ghost: f64, // how far the coloured copies are, 0 = none
    blocks: Vec<Block>,
}

pub struct Logos {
    pub area: gtk::DrawingArea,
    current: Cell<usize>,
    step: Cell<u32>,
    frame: RefCell<Frame>,
    /// Counts restarts, so timers of an earlier one stop.
    run: Cell<u32>,
    outlines: OnceCell<[Vec<cairo::PathSegment>; 2]>,
}

fn rnd(a: f64, b: f64) -> f64 {
    glib::random_double_range(a, b)
}

/// The outline of logo `i`, LOGO high and centred on 0,0. Arch's comes with
/// a tiny "TM" that would push it off the centre: specks are dropped.
fn outline(cr: &cairo::Context, i: usize) -> Vec<cairo::PathSegment> {
    use cairo::PathSegment::*;
    cr.select_font_face(FONT, cairo::FontSlant::Normal, cairo::FontWeight::Normal);
    cr.set_font_size(100.0);
    cr.new_path();
    cr.move_to(0.0, 0.0);
    cr.text_path(LOGOS[i]);
    let Ok(path) = cr.copy_path() else { return Vec::new() };
    cr.new_path();

    let points = |s: &cairo::PathSegment| match *s {
        MoveTo(p) | LineTo(p) => vec![p],
        CurveTo(a, b, c) => vec![a, b, c],
        ClosePath => vec![],
    };
    // x0, y0, x1, y1
    let bounds = |segs: &[cairo::PathSegment]| segs.iter().flat_map(points).fold(
        (f64::MAX, f64::MAX, f64::MIN, f64::MIN),
        |b, (x, y)| (b.0.min(x), b.1.min(y), b.2.max(x), b.3.max(y)));
    let mut parts: Vec<Vec<cairo::PathSegment>> = Vec::new();
    for seg in path.iter() {
        if matches!(seg, MoveTo(_)) || parts.is_empty() {
            parts.push(Vec::new());
        }
        if let Some(p) = parts.last_mut() {
            p.push(seg);
        }
    }
    parts.retain(|p| { let b = bounds(p); b.3 - b.1 > 10.0 });
    let segs = parts.concat();
    let b = bounds(&segs);
    if segs.is_empty() || b.3 <= b.1 {
        return Vec::new();
    }
    let (k, cx, cy) = (LOGO / (b.3 - b.1), (b.0 + b.2) / 2.0, (b.1 + b.3) / 2.0);
    let t = |(x, y): (f64, f64)| ((x - cx) * k, (y - cy) * k);
    segs.iter().map(|s| match *s {
        MoveTo(p) => MoveTo(t(p)),
        LineTo(p) => LineTo(t(p)),
        CurveTo(a, b, c) => CurveTo(t(a), t(b), t(c)),
        ClosePath => ClosePath,
    }).collect()
}

fn fill_logo(cr: &cairo::Context, logo: &[cairo::PathSegment], dx: f64, (r, g, b): (f64, f64, f64), alpha: f64) {
    use cairo::PathSegment::*;
    let (x0, y0) = (WIDTH as f64 / 2.0 + dx, HEIGHT as f64 / 2.0);
    cr.new_path();
    for s in logo {
        match *s {
            MoveTo((x, y)) => cr.move_to(x0 + x, y0 + y),
            LineTo((x, y)) => cr.line_to(x0 + x, y0 + y),
            CurveTo((a, b), (c, d), (e, f)) => cr.curve_to(x0 + a, y0 + b, x0 + c, y0 + d, x0 + e, y0 + f),
            ClosePath => cr.close_path(),
        }
    }
    cr.set_source_rgba(r, g, b, alpha);
    let _ = cr.fill();
}

impl Logos {
    pub fn new() -> Rc<Self> {
        let area = gtk::DrawingArea::builder().content_width(WIDTH).content_height(HEIGHT)
            .halign(gtk::Align::Center).can_target(false).build();
        let l = Rc::new(Logos {
            area, current: Cell::new(0), step: Cell::new(0), frame: RefCell::default(), run: Cell::new(0),
            outlines: OnceCell::new(),
        });
        let w = Rc::downgrade(&l);
        l.area.set_draw_func(move |_, cr, _, _| if let Some(l) = w.upgrade() { l.draw(cr) });
        l
    }

    /// From Arch's logo (the lock screen appears, the screen turns on).
    pub fn restart(self: &Rc<Self>) {
        self.run.set(self.run.get().wrapping_add(1));
        self.current.set(0);
        *self.frame.borrow_mut() = Frame::default();
        self.area.queue_draw();
        self.rest(FIRST_REST);
    }

    fn rest(self: &Rc<Self>, time: Duration) {
        let (w, run) = (Rc::downgrade(self), self.run.get());
        glib::timeout_add_local_once(time, move || {
            if let Some(l) = w.upgrade().filter(|l| l.run.get() == run) {
                l.change();
            }
        });
    }

    fn change(self: &Rc<Self>) {
        self.step.set(0);
        let (w, run) = (Rc::downgrade(self), self.run.get());
        glib::timeout_add_local(STEP, move || {
            let Some(l) = w.upgrade().filter(|l| l.run.get() == run) else { return glib::ControlFlow::Break };
            // hidden (a call, an alarm): straight to the end
            if l.step.get() < BREAK + MIX + SETTLE && l.area.is_mapped() {
                l.roll();
                l.area.queue_draw();
                l.step.set(l.step.get() + 1);
                return glib::ControlFlow::Continue;
            }
            l.current.set(1 - l.current.get());
            *l.frame.borrow_mut() = Frame::default();
            l.area.queue_draw();
            l.rest(REST);
            glib::ControlFlow::Break
        });
    }

    /// The dice of one step.
    fn roll(&self) {
        let s = self.step.get();
        // how broken the picture is, and how much of it is the new logo
        let (force, new) = if s < BREAK {
            (0.25 + 0.75 * s as f64 / BREAK as f64, 0.0)
        } else if s < BREAK + MIX {
            (1.0, (s - BREAK + 1) as f64 / (MIX + 1) as f64)
        } else {
            (0.6 * (1.0 - (s - BREAK - MIX) as f64 / SETTLE as f64), 1.0)
        };
        let old = self.current.get();
        let mut f = Frame { ghost: rnd(2.0, 9.0) * force, ..Frame::default() };
        let mut y = 0.0;
        while y < HEIGHT as f64 {
            let h = rnd(4.0, 18.0);
            let dx = if rnd(0.0, 1.0) < 0.35 + 0.4 * force { rnd(-26.0, 26.0) * force } else { 0.0 };
            f.slices.push(Slice { y, h, dx, logo: if rnd(0.0, 1.0) < new { 1 - old } else { old } });
            y += h;
        }
        for _ in 0..(rnd(0.0, 7.0) * force) as usize {
            f.blocks.push(Block {
                x: rnd(30.0, WIDTH as f64 - 60.0), y: rnd(8.0, HEIGHT as f64 - 14.0),
                w: rnd(6.0, 34.0), h: rnd(1.5, 5.0), mint: rnd(0.0, 1.0) < 0.6,
            });
        }
        *self.frame.borrow_mut() = f;
    }

    fn draw(&self, cr: &cairo::Context) {
        let logos = self.outlines.get_or_init(|| [outline(cr, 0), outline(cr, 1)]);
        let f = self.frame.borrow();
        if f.slices.is_empty() {
            fill_logo(cr, &logos[self.current.get()], 0.0, white(), 1.0);
            return;
        }
        for s in &f.slices {
            let _ = cr.save();
            cr.rectangle(0.0, s.y, WIDTH as f64, s.h);
            cr.clip();
            fill_logo(cr, &logos[s.logo], s.dx - f.ghost, MINT, 0.75);
            fill_logo(cr, &logos[s.logo], s.dx + f.ghost, white(), 0.35);
            fill_logo(cr, &logos[s.logo], s.dx, white(), 1.0);
            let _ = cr.restore();
        }
        for b in &f.blocks {
            let (r, g, bl) = if b.mint { MINT } else { white() };
            cr.set_source_rgba(r, g, bl, 0.85);
            cr.rectangle(b.x, b.y, b.w, b.h);
            let _ = cr.fill();
        }
    }
}
