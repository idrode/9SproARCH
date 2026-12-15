//! The status bar's icons, the same drawings as the shell's WifiIcon.qml,
//! CellIcon.qml and BatteryGlyph.qml: thick, round, dim where empty.

use gtk::prelude::*;
use gtk::cairo::{Context, LineCap, Operator};
use std::cell::Cell;
use std::f64::consts::{FRAC_PI_2, PI, TAU};
use std::rc::Rc;

const SIZE: i32 = 19; // Theme.barGlyph
const DIM: f64 = 0.3;

/// A drawing and the value it shows.
pub struct Icon {
    pub area: gtk::DrawingArea,
    value: Rc<Cell<f64>>,
}

impl Icon {
    fn new(w: i32, h: i32, draw: impl Fn(&Context, f64, f64, f64) + 'static) -> Self {
        let area = gtk::DrawingArea::builder().content_width(w).content_height(h)
            .valign(gtk::Align::Center).visible(false).build();
        let value = Rc::new(Cell::new(0.0));
        let v = value.clone();
        area.set_draw_func(move |_, cr, w, h| draw(cr, v.get(), w as f64, h as f64));
        Icon { area, value }
    }

    pub fn set(&self, value: f64) {
        if self.value.replace(value) != value {
            self.area.queue_draw();
        }
    }

    /// Bands: 0 (no signal) .. 3.
    pub fn wifi() -> Self {
        Icon::new(SIZE, SIZE, |cr, bars, w, h| {
            cr.scale(w / 16.0, h / 16.0);
            cr.set_line_cap(LineCap::Round);
            cr.set_line_width(2.4);
            let ink = |on: bool| cr.set_source_rgba(crate::ink(), crate::ink(), crate::ink(), if on { 1.0 } else { DIM });
            ink(bars >= 1.0);
            cr.arc(8.0, 12.0, 1.75, 0.0, TAU);
            let _ = cr.fill();
            for (i, r) in [4.6, 8.4].into_iter().enumerate() {
                ink(bars >= i as f64 + 2.0);
                cr.arc(8.0, 12.0, r, -FRAC_PI_2 - 0.838, -FRAC_PI_2 + 0.838);
                let _ = cr.stroke();
            }
        })
    }

    /// Bars: 0 (no signal) .. 4; negative: no radio, crossed out.
    pub fn cell() -> Self {
        Icon::new(SIZE, SIZE, |cr, bars, w, h| {
            cr.scale(w / 16.0, h / 16.0);
            cr.set_line_cap(LineCap::Round);
            // a group: the slash cuts a gap in the bars, not in the window
            cr.push_group();
            cr.set_line_width(2.6);
            for (i, top) in [11.6, 9.0, 6.35, 3.7].into_iter().enumerate() {
                let on = bars < 0.0 || bars > i as f64;
                cr.set_source_rgba(crate::ink(), crate::ink(), crate::ink(), if on { 1.0 } else { DIM });
                let x = 2.2 + i as f64 * 3.87;
                cr.move_to(x, 12.4);
                cr.line_to(x, top);
                let _ = cr.stroke();
            }
            if bars < 0.0 {
                cr.set_source_rgb(crate::ink(), crate::ink(), crate::ink());
                for (op, width) in [(Operator::DestOut, 3.5), (Operator::Over, 1.5)] {
                    cr.set_operator(op);
                    cr.set_line_width(width);
                    cr.move_to(2.6, 2.6);
                    cr.line_to(13.4, 14.0);
                    let _ = cr.stroke();
                }
            }
            if cr.pop_group_to_source().is_ok() {
                let _ = cr.paint();
            }
        })
    }

    /// Charge in %.
    pub fn battery() -> Self {
        Icon::new(30, 14, |cr, pct, w, h| {
            cr.scale(w / 26.0, h / 12.0);
            cr.set_source_rgba(crate::ink(), crate::ink(), crate::ink(), 0.35);
            rounded_rect(cr, 0.0, 0.0, 22.5, 12.0, 4.0);
            let _ = cr.fill();
            cr.set_source_rgba(crate::ink(), crate::ink(), crate::ink(), if pct >= 99.5 { 1.0 } else { 0.35 });
            rounded_rect(cr, 23.7, 3.6, 2.0, 4.8, 1.0);
            let _ = cr.fill();
            // the charge, cut by the body's own round corners
            cr.set_source_rgb(crate::ink(), crate::ink(), crate::ink());
            rounded_rect(cr, 0.0, 0.0, 22.5, 12.0, 4.0);
            cr.clip();
            cr.rectangle(0.0, 0.0, (22.5 * pct.clamp(0.0, 100.0) / 100.0).max(1.5), 12.0);
            let _ = cr.fill();
        })
    }
}

fn rounded_rect(cr: &Context, x: f64, y: f64, w: f64, h: f64, r: f64) {
    cr.new_sub_path();
    cr.arc(x + w - r, y + r, r, -FRAC_PI_2, 0.0);
    cr.arc(x + w - r, y + h - r, r, 0.0, FRAC_PI_2);
    cr.arc(x + r, y + h - r, r, FRAC_PI_2, PI);
    cr.arc(x + r, y + r, r, PI, 3.0 * FRAC_PI_2);
    cr.close_path();
}

/// The shell's thresholds (Status.wifiBars).
pub fn wifi_bars(dbm: i32) -> f64 {
    match dbm {
        d if d >= -60 => 3.0,
        d if d >= -70 => 2.0,
        _ => 1.0,
    }
}

/// The shell's thresholds (Status.cellBars), -1 without radio.
pub fn cell_bars(c: &crate::modem::Cell) -> f64 {
    match c.quality {
        _ if c.off => -1.0,
        q if q >= 70 => 4.0,
        q if q >= 45 => 3.0,
        q if q >= 25 => 2.0,
        q if q > 0 => 1.0,
        _ => 0.0,
    }
}
