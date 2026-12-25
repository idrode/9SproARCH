//! The file: what is on the lock screen and where.

use pango::glib;
use serde::{Deserialize, Serialize};

pub const MAX_ITEMS: usize = 24;
const MAX_FX: usize = 5;

/// The part of the picture on the screen: the point of it (0 to 1) at the
/// screen's centre, and how much closer than just covering the screen.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct View {
    pub x: f64,
    pub y: f64,
    pub zoom: f64,
}

impl Default for View {
    fn default() -> View {
        View { x: 0.5, y: 0.5, zoom: 1.0 }
    }
}

impl View {
    /// Its rectangle in a picture of `iw` x `ih`, for a screen of `w` x `h`.
    pub fn part(&self, (iw, ih): (i32, i32), (w, h): (i32, i32)) -> (i32, i32, i32, i32) {
        let (fw, fh) = (iw.max(1) as f64, ih.max(1) as f64);
        let s = (w as f64 / fw).max(h as f64 / fh) * limit(self.zoom, 1.0, 8.0, 1.0);
        let side = |full: f64, screen: i32| (screen as f64 / s).round().clamp(1.0, full);
        let (pw, ph) = (side(fw, w), side(fh, h));
        let place = |c: f64, full: f64, part: f64| (limit(c, 0.0, 1.0, 0.5) * full - part / 2.0).round().clamp(0.0, full - part);
        (place(self.x, fw, pw) as i32, place(self.y, fh, ph) as i32, pw as i32, ph as i32)
    }
}

/// A movement. Several can go together.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Fx {
    /// One of `KINDS`.
    pub kind: String,
    pub speed: f64,
    pub force: f64,
    /// Seconds still between one time and the next.
    pub rest: f64,
}

impl Default for Fx {
    fn default() -> Fx {
        Fx { kind: String::new(), speed: 1.0, force: 1.0, rest: 0.0 }
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Item {
    /// clock, date, icon
    pub kind: String,
    /// Icons: a character of the Nerd Font, and the one it turns into.
    pub text: String,
    pub text2: String,
    /// clock: 24, 12, stack, stack12. date: long, short, day, number, numbers.
    pub format: String,
    pub caps: bool,
    pub font: String,
    pub weight: i32,
    /// The letters' size (icons: their height), in logical pixels.
    pub size: f64,
    /// Stretched across and down.
    pub sx: f64,
    pub sy: f64,
    /// Space between letters.
    pub gap: f64,
    /// The centre, on a screen of 558 x 1240.
    pub x: f64,
    pub y: f64,
    pub rot: f64,
    /// "#rrggbb"; "" = the theme's.
    pub color: String,
    pub color2: String,
    pub alpha: f64,
    /// solid, line, glow
    pub fill: String,
    /// How thick the line is, 1 = normal.
    pub line: f64,
    /// Behind the picture's subject.
    pub behind: bool,
    pub fx: Vec<Fx>,
}

impl Default for Item {
    fn default() -> Item {
        Item {
            kind: "icon".into(), text: String::new(), text2: String::new(), format: String::new(), caps: false,
            font: crate::shape::ICONS.into(), weight: 400, size: 84.0, sx: 1.0, sy: 1.0, gap: 0.0, x: 279.0, y: 620.0,
            rot: 0.0, color: String::new(), color2: String::new(), alpha: 1.0, fill: "solid".into(), line: 1.0,
            behind: true, fx: Vec::new(),
        }
    }
}

/// Between two limits; `or` if it is no number.
pub(crate) fn limit(v: f64, lo: f64, hi: f64, or: f64) -> f64 {
    if v.is_finite() { v.clamp(lo, hi) } else { or }
}

const DAYS: [&str; 7] = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"];
const MONTHS: [&str; 12] = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre",
                            "octubre", "noviembre", "diciembre"];

impl Item {
    /// As the ordinary lock screen's (clock.rs): Oswald Bold, forming out of
    /// random characters.
    pub fn clock() -> Item {
        Item {
            kind: "clock".into(), format: "24".into(), font: "Oswald".into(), weight: 700, size: 140.0, y: 215.0,
            fx: vec![Fx { kind: "decode".into(), rest: 9.0, ..Fx::default() }], ..Item::default()
        }
    }

    pub fn date() -> Item {
        Item { kind: "date".into(), format: "long".into(), size: 18.0, y: 312.0, ..Item::default() }
    }

    /// As the ordinary lock screen's logos (logos.rs): it breaks up like a
    /// bad signal and settles as the other.
    pub fn icon(text: &str, text2: &str) -> Item {
        Item {
            text: text.into(), text2: text2.into(), y: 392.0,
            fx: vec![Fx { kind: "glitch".into(), rest: 3.5, ..Fx::default() }], ..Item::default()
        }
    }

    /// Every number within limits.
    pub fn sane(mut self) -> Item {
        let d = Item::default();
        self.size = limit(self.size, 8.0, 700.0, d.size);
        self.sx = limit(self.sx, 0.2, 5.0, 1.0);
        self.sy = limit(self.sy, 0.2, 5.0, 1.0);
        self.gap = limit(self.gap, -80.0, 160.0, 0.0);
        self.x = limit(self.x, -200.0, 760.0, d.x);
        self.y = limit(self.y, -200.0, 1440.0, d.y);
        self.rot = limit(self.rot, -360.0, 360.0, 0.0);
        self.alpha = limit(self.alpha, 0.0, 1.0, 1.0);
        self.line = limit(self.line, 0.2, 8.0, 1.0);
        self.weight = self.weight.clamp(100, 1000);
        self.fx.retain(|f| crate::KINDS.contains(&f.kind.as_str()));
        self.fx.truncate(MAX_FX);
        for f in &mut self.fx {
            f.speed = limit(f.speed, 0.1, 5.0, 1.0);
            f.force = limit(f.force, 0.0, 2.5, 1.0);
            f.rest = limit(f.rest, 0.0, 60.0, 0.0);
        }
        // one character each; one that is no letter stops pango
        let one = |s: &str| s.chars().find(|c| !c.is_control()).map(String::from).unwrap_or_default();
        (self.text, self.text2) = (one(&self.text), one(&self.text2));
        self.font.retain(|c| !c.is_control());
        self
    }

    /// What it says now.
    pub fn now(&self) -> String {
        let s = match (self.kind.as_str(), glib::DateTime::now_local()) {
            ("clock", Ok(n)) => {
                let twelve = self.format.ends_with("12");
                let h = if twelve { (n.hour() + 11) % 12 + 1 } else { n.hour() };
                let h = if twelve { h.to_string() } else { format!("{h:02}") };
                format!("{h}{}{:02}", if self.format.starts_with("stack") { '\n' } else { ':' }, n.minute())
            }
            ("date", Ok(n)) => {
                let day = DAYS.get(n.day_of_week() as usize - 1).copied().unwrap_or("");
                let month = MONTHS.get(n.month() as usize - 1).copied().unwrap_or("");
                let short = |s: &str| s.chars().take(3).collect::<String>();
                match self.format.as_str() {
                    "short" => format!("{} {} {}", short(day), n.day_of_month(), short(month)),
                    "day" => day.to_string(),
                    "number" => n.day_of_month().to_string(),
                    "numbers" => format!("{:02}/{:02}", n.day_of_month(), n.month()),
                    _ => format!("{day}, {} de {month}", n.day_of_month()),
                }
            }
            ("icon", _) => self.text.clone(),
            _ => String::new(),
        };
        if self.caps { s.to_uppercase() } else { s }
    }
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Style {
    pub view: View,
    /// How dark (neo: how light) the picture gets; none = the theme's.
    pub shade: Option<f64>,
    pub items: Vec<Item>,
}

impl Style {
    /// None if it is not such a file.
    pub fn parse(json: &str) -> Option<Style> {
        let mut s: Style = serde_json::from_str(json).ok()?;
        s.view.x = limit(s.view.x, 0.0, 1.0, 0.5);
        s.view.y = limit(s.view.y, 0.0, 1.0, 0.5);
        s.view.zoom = limit(s.view.zoom, 1.0, 8.0, 1.0);
        s.shade = s.shade.map(|v| limit(v, 0.0, 0.9, 0.22));
        s.items.truncate(MAX_ITEMS);
        s.items = s.items.into_iter().map(Item::sane).collect();
        Some(s)
    }

    /// Of the wallpaper with this file name.
    pub fn load(wallpapers: &std::path::Path, name: &str) -> Option<Style> {
        Style::parse(&std::fs::read_to_string(wallpapers.join(".lock").join(format!("{name}.json"))).ok()?)
    }
}
