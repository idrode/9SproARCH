//! The big clock: Oswald Bold, settling into the time out of random
//! characters, with a mint and a white copy jittering behind it (a broken
//! signal). Drawn character by character in cells of one width, so nothing
//! moves while the characters change (Oswald is not monospaced).

use crate::depth;
use gtk::prelude::*;
use gtk::{cairo, glib, graphene};
use std::cell::{Cell, RefCell};
use std::rc::Rc;
use std::time::Duration;

const FONT: &str = "Oswald";
const SIZE: f64 = 140.0;
const DIGIT: f64 = 74.0; // cell of a digit
const COLON: f64 = 38.0;
pub const WIDTH: i32 = 380; // the time and room for the copies
pub const HEIGHT: i32 = 150;

const GLITCH_CHARS: &[u8] = b"0123456789#%&$@!?<>/=+*";

fn rnd(a: i32, b: i32) -> i32 {
    glib::random_int_range(a, b)
}

fn glitch_char() -> char {
    GLITCH_CHARS[rnd(0, GLITCH_CHARS.len() as i32) as usize] as char
}

struct Ghost {
    text: String,
    alpha: f64,
    dx: f64,
    dy: f64,
    mint: bool,
}

pub struct Clock {
    pub area: gtk::DrawingArea,
    target: RefCell<String>,
    shown: RefCell<String>,
    ghosts: RefCell<Vec<Ghost>>,
    frame: Cell<u32>,
    frames: Cell<u32>,
    full: Cell<bool>,
    running: Cell<bool>,
    /// The wallpaper's subject, drawn over the digits, and its opacity.
    front: RefCell<Option<depth::Layer>>,
    front_alpha: Cell<f64>,
}

/// Left and right edge of the four digits of "HH:MM", from the area's left.
pub fn digit_cells() -> [(f64, f64); 4] {
    let left = (WIDTH as f64 - 4.0 * DIGIT - COLON) / 2.0;
    [0.0, DIGIT, 2.0 * DIGIT + COLON, 3.0 * DIGIT + COLON].map(|x| (left + x, left + x + DIGIT))
}

fn draw_text(cr: &cairo::Context, text: &str, dx: f64, dy: f64) {
    let cell = |c: char| if c == ':' { COLON } else { DIGIT };
    let mut x = (WIDTH as f64 - text.chars().map(cell).sum::<f64>()) / 2.0 + dx;
    // all on the digits' baseline, the digits centred in the area
    let Ok(zero) = cr.text_extents("0") else { return };
    let y = HEIGHT as f64 / 2.0 - zero.y_bearing() - zero.height() / 2.0 + dy;
    for c in text.chars() {
        let s = c.to_string();
        if let Ok(e) = cr.text_extents(&s) {
            cr.move_to(x + cell(c) / 2.0 - e.x_bearing() - e.width() / 2.0, y);
            let _ = cr.show_text(&s);
        }
        x += cell(c);
    }
}

impl Clock {
    pub fn new() -> Rc<Self> {
        let area = gtk::DrawingArea::builder().content_width(WIDTH).content_height(HEIGHT)
            .halign(gtk::Align::Center).can_target(false).build();
        let c = Rc::new(Clock {
            area, target: RefCell::default(), shown: RefCell::default(), ghosts: RefCell::default(),
            frame: Cell::new(0), frames: Cell::new(0), full: Cell::new(false), running: Cell::new(false),
            front: RefCell::default(), front_alpha: Cell::new(0.0),
        });
        let w = Rc::downgrade(&c);
        c.area.set_draw_func(move |_, cr, _, _| if let Some(c) = w.upgrade() { c.draw(cr) });
        c
    }

    fn draw(&self, cr: &cairo::Context) {
        cr.select_font_face(FONT, cairo::FontSlant::Normal, cairo::FontWeight::Bold);
        cr.set_font_size(SIZE);
        for g in self.ghosts.borrow().iter() {
            // mint and white; the neo theme's cyan and black
            let (r, gr, b) = match (g.mint, crate::ink() > 0.5) {
                (true, true) => (0.0, 1.0, 0.718),
                (true, false) => (0.0, 1.0, 1.0),
                (false, _) => (crate::ink(), crate::ink(), crate::ink()),
            };
            cr.set_source_rgba(r, gr, b, g.alpha);
            draw_text(cr, &g.text, g.dx, g.dy);
        }
        cr.set_source_rgb(crate::ink(), crate::ink(), crate::ink());
        draw_text(cr, &self.shown.borrow(), 0.0, 0.0);
        if let Some(front) = self.front.borrow().as_ref().filter(|_| self.front_alpha.get() > 0.0) {
            // where the area is now: the subject stays put while the clock moves
            let at = self.area.root().and_then(|r| self.area.compute_point(&r, &graphene::Point::zero()));
            if let Some(p) = at {
                front.draw(cr, p.x() as f64, p.y() as f64, self.front_alpha.get());
            }
        }
    }

    pub fn set_front(&self, front: Option<depth::Layer>) {
        *self.front.borrow_mut() = front;
        self.area.queue_draw();
    }

    pub fn set_front_alpha(&self, alpha: f64) {
        self.front_alpha.set(alpha);
        self.area.queue_draw();
    }

    /// New text; shown at once unless an animation is running.
    pub fn set(&self, text: &str) {
        *self.target.borrow_mut() = text.to_string();
        if !self.running.get() && *self.shown.borrow() != text {
            *self.shown.borrow_mut() = text.to_string();
            self.area.queue_draw();
        }
    }

    /// full: every character forms from noise, left to right (~0.6 s);
    /// otherwise a short flicker of a few characters.
    pub fn play(self: &Rc<Self>, full: bool) {
        let n = self.target.borrow().chars().count() as u32;
        self.full.set(full);
        self.frame.set(0);
        self.frames.set(if full { 6 + 2 * n } else { 4 });
        if self.running.replace(true) {
            return;
        }
        let w = Rc::downgrade(self);
        glib::timeout_add_local(Duration::from_millis(45), move || match w.upgrade() {
            Some(c) if c.step() => glib::ControlFlow::Continue,
            _ => glib::ControlFlow::Break,
        });
    }

    fn step(&self) -> bool {
        self.area.queue_draw();
        let (f, target) = (self.frame.get(), self.target.borrow().clone());
        self.ghosts.borrow_mut().clear();
        if f >= self.frames.get() {
            *self.shown.borrow_mut() = target;
            self.running.set(false);
            return false;
        }
        let full = self.full.get();
        let shown: String = target.chars().enumerate().map(|(i, c)| {
            let settled = if full {
                f >= 3 + 2 * i as u32 || (c == ':' && f >= 2)
            } else {
                f >= 2 || rnd(0, 100) >= 25
            };
            // the colon keeps its narrow cell
            if settled || c == ':' { c } else { glitch_char() }
        }).collect();
        for mint in [true, false] {
            if rnd(0, 100) < 70 {
                self.ghosts.borrow_mut().push(Ghost {
                    text: shown.chars().map(|c| if c != ':' && rnd(0, 100) < 25 { glitch_char() } else { c }).collect(),
                    alpha: 0.25 + rnd(0, 55) as f64 / 100.0,
                    dx: rnd(-10, 11) as f64,
                    dy: rnd(-4, 5) as f64,
                    mint,
                });
            }
        }
        *self.shown.borrow_mut() = shown;
        self.frame.set(f + 1);
        true
    }
}
