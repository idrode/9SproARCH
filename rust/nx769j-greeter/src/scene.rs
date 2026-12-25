//! The lock screen as the user made it in the Fondos app (nx769j-scene):
//! its own clock, date and icons in place of the ordinary ones, and the part
//! of the wallpaper that shows. A widget for each item, only as big as it
//! needs, so a moving icon does not redraw the screen (the lock is drawn by
//! cairo). Those behind the wallpaper's subject draw it over themselves.
//!
//! Each picture drawn asks for the next one, so with the screen off or the
//! keypad open, when nothing is drawn, no timer runs either.

use crate::depth;
use gtk::prelude::*;
use gtk::glib;
use nx769j_scene::{Ink, Item, Painter, Style};
use std::cell::{Cell, RefCell};
use std::rc::Rc;
use std::time::{Duration, Instant};

struct Part {
    area: gtk::DrawingArea,
    painter: RefCell<Painter>,
    start: Cell<Instant>,
    /// Corner of its area on the screen.
    at: Cell<(f64, f64)>,
    /// Counts pictures, so only the last one's timer asks for another.
    run: Cell<u32>,
    /// When the last picture was wanted, in seconds from the start.
    due: Cell<f64>,
}

pub struct Scene {
    pub root: gtk::Fixed,
    parts: Vec<Rc<Part>>,
    front: Rc<RefCell<Option<depth::Layer>>>,
}

impl Part {
    fn time(&self) -> f64 {
        self.start.get().elapsed().as_secs_f64()
    }

    /// Its area around its centre, on whole pixels.
    fn place(&self, root: &gtk::Fixed) {
        let p = self.painter.borrow();
        let ((rx, ry), item) = (p.reach(), p.item());
        let at = ((item.x - rx).round(), (item.y - ry).round());
        self.area.set_content_width((rx * 2.0).ceil() as i32 + 1);
        self.area.set_content_height((ry * 2.0).ceil() as i32 + 1);
        self.at.set(at);
        if self.area.parent().is_some() {
            root.move_(&self.area, at.0, at.1);
        } else {
            root.put(&self.area, at.0, at.1);
        }
    }

    /// Asks for the picture after the one of `t`, just drawn. Only from the
    /// drawing: what is asked for is not drawn yet when the timer ends.
    fn arm(self: &Rc<Self>, t: f64) {
        let run = self.run.get().wrapping_add(1);
        self.run.set(run);
        let Some(next) = self.painter.borrow().next(t) else { return };
        // counted from when this one was wanted: a late one delays no other
        let late = t - self.due.get();
        let due = if (0.0..next).contains(&late) { self.due.get() + next } else { t + next };
        self.due.set(due);
        let wait = (due - self.time()).clamp(0.001, 3600.0);
        let w = Rc::downgrade(self);
        glib::timeout_add_local_once(Duration::from_secs_f64(wait), move || {
            if let Some(p) = w.upgrade().filter(|p| p.run.get() == run) {
                p.area.queue_draw();
            }
        });
    }

    fn restart(&self) {
        self.start.set(Instant::now());
        self.due.set(0.0);
        self.area.queue_draw();
    }
}

impl Scene {
    pub fn new(style: &Style, neo: bool) -> Rc<Scene> {
        let root = gtk::Fixed::builder().can_target(false).overflow(gtk::Overflow::Hidden).build();
        let front: Rc<RefCell<Option<depth::Layer>>> = Rc::default();
        // those behind the subject first: the others go over them
        let mut items: Vec<&Item> = style.items.iter().collect();
        items.sort_by_key(|i| !i.behind);
        let ink = Ink::of(neo);
        let parts = items.into_iter().map(|item| {
            let p = Rc::new(Part {
                area: gtk::DrawingArea::builder().can_target(false).build(),
                painter: RefCell::new(Painter::new(item)), start: Cell::new(Instant::now()), at: Cell::default(),
                run: Cell::new(0), due: Cell::new(0.0),
            });
            let (w, front) = (Rc::downgrade(&p), front.clone());
            p.area.set_draw_func(move |_, cr, _, _| {
                let Some(p) = w.upgrade() else { return };
                let (painter, at, t) = (p.painter.borrow(), p.at.get(), p.time());
                let item = painter.item();
                let _ = cr.save();
                cr.translate(item.x - at.0, item.y - at.1);
                painter.draw(cr, t, ink);
                let _ = cr.restore();
                if let Some(f) = front.borrow().as_ref().filter(|_| item.behind) {
                    f.draw(cr, at.0, at.1, 1.0);
                }
                p.arm(t);
            });
            p.place(&root);
            p
        }).collect();
        Rc::new(Scene { root, parts, front })
    }

    pub fn set_front(&self, front: Option<depth::Layer>) {
        *self.front.borrow_mut() = front;
        self.parts.iter().for_each(|p| p.area.queue_draw());
    }

    /// The screen turned on: every movement from its start.
    pub fn restart(&self) {
        self.parts.iter().for_each(|p| p.restart());
    }

    /// Every second: the time and the date.
    pub fn tick(&self) {
        for p in &self.parts {
            if !p.painter.borrow_mut().tick() {
                continue;
            }
            p.place(&self.root);
            // the new time forms out of random characters
            if p.painter.borrow().item().fx.iter().any(|f| f.kind == "decode") {
                p.restart();
            } else {
                p.area.queue_draw();
            }
        }
    }
}
