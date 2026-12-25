//! The movements. Each is a function of the time only, and starts and ends
//! at rest, so they can be put together and stop between one time and the
//! next. Their names in the app: LockPanel.qml.

use crate::style::Fx;
use std::f64::consts::TAU;

pub const KINDS: [&str; 13] = ["glitch", "decode", "trace", "neon", "shine", "tint", "breathe", "pulse", "float",
                               "wave", "swing", "spin", "flip"];
pub const NOISE: &str = "0123456789#%&$@!?<>/=+*";

/// A step of the broken signals (clock.rs, logos.rs).
const STEP: f64 = 0.045;
const FRAME: f64 = 1.0 / 30.0;
/// Steps of "glitch": it breaks up, turns into the other, settles.
const BREAK: i64 = 8;
const MIX: i64 = 12;
const STEPS: i64 = 25;
/// Steps of the short flicker of "decode".
const FLICKER: i64 = 4;

/// Seconds that each takes at speed 1.
fn length(f: &Fx, letters: usize) -> f64 {
    let s = match f.kind.as_str() {
        "glitch" => STEPS as f64 * STEP,
        "decode" => (6 + 2 * letters.min(40)) as f64 * STEP,
        "trace" => 2.6,
        "neon" => 1.6,
        "shine" => 1.8,
        "tint" => 4.0,
        "breathe" => 3.0,
        "pulse" => 1.2,
        "float" => 4.0,
        "wave" => 2.4,
        "swing" => 2.4,
        "spin" => 4.0,
        _ => 1.6,
    };
    s / f.speed
}

/// The time it is (0, 1...), and how far through it: None while still.
fn turn(f: &Fx, t: f64, letters: usize) -> (i64, Option<f64>, f64) {
    let t = if t.is_finite() { t.clamp(0.0, 1e7) } else { 0.0 };
    let run = length(f, letters);
    match f.kind.as_str() {
        // whole at the start; later only a flicker now and then
        "decode" if t >= run => {
            let (short, rest) = (FLICKER as f64 * STEP / f.speed, f.rest.max(1.0));
            let (n, u) = (((t - run) / (short + rest)).floor(), (t - run) % (short + rest));
            if u < rest { (n as i64 + 1, None, rest - u) } else { (n as i64 + 1, Some((u - rest) / short), 0.0) }
        }
        _ => {
            // a logo is seen whole before it breaks up
            let lead = if f.kind == "glitch" { f.rest.min(1.6) } else { 0.0 };
            if t < lead {
                return (0, None, lead - t);
            }
            let (all, t) = (run + f.rest, t - lead);
            let (n, u) = ((t / all).floor() as i64, t % all);
            if u < run { (n, Some(u / run), 0.0) } else { (n + 1, None, all - u) }
        }
    }
}

pub fn next(fx: &[Fx], t: f64, letters: usize) -> Option<f64> {
    fx.iter().map(|f| match turn(f, t, letters) {
        (_, None, left) => left.max(0.01),
        _ if matches!(f.kind.as_str(), "glitch" | "decode" | "neon") => (STEP / f.speed).max(FRAME),
        _ => FRAME,
    }).reduce(f64::min)
}

/// Dice: always the same for the same numbers.
fn dice(n: i64, step: i64, k: i64) -> f64 {
    let mut z = (n as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15) ^ (step as u64).wrapping_mul(0xC2B2_AE3D_27D4_EB4F)
        ^ (k as u64).wrapping_mul(0x1656_67B1_9E37_79F9);
    z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    ((z ^ (z >> 31)) >> 11) as f64 / (1u64 << 53) as f64
}

/// A band of the picture; `y` and `h` from 0 to 1.
pub struct Slice {
    pub y: f64,
    pub h: f64,
    pub dx: f64,
    pub new: bool,
}

pub struct Block {
    pub x: f64,
    pub y: f64,
    pub w: f64,
    pub h: f64,
    pub accent: bool,
}

pub struct Glitch {
    pub slices: Vec<Slice>,
    pub blocks: Vec<Block>,
    /// How far the coloured copies are.
    pub ghost: f64,
}

pub struct Ghost {
    pub noise: Vec<Option<usize>>,
    pub dx: f64,
    pub dy: f64,
    pub alpha: f64,
    pub accent: bool,
}

pub struct Decode {
    /// For each letter, the character of `NOISE` in its place.
    pub noise: Vec<Option<usize>>,
    pub ghosts: Vec<Ghost>,
}

pub struct Pose {
    pub dx: f64,
    pub dy: f64,
    pub sx: f64,
    pub sy: f64,
    pub rot: f64,
    pub alpha: f64,
    /// How much of the second colour.
    pub tint: f64,
    /// 0 the icon, 1 the one it turns into.
    pub which: usize,
    pub glitch: Option<Glitch>,
    pub decode: Option<Decode>,
    pub trace: Option<f64>,
    pub shine: Option<f64>,
    /// Phase and height.
    pub wave: Option<(f64, f64)>,
}

fn glitch(n: i64, p: f64, force: f64, unit: f64) -> Glitch {
    let step = ((p * STEPS as f64) as i64).min(STEPS - 1);
    // how broken it is, and how much of it is the new one
    let (hard, new) = if step < BREAK {
        (0.25 + 0.75 * step as f64 / BREAK as f64, 0.0)
    } else if step < BREAK + MIX {
        (1.0, (step - BREAK + 1) as f64 / (MIX + 1) as f64)
    } else {
        (0.6 * (1.0 - (step - BREAK - MIX) as f64 / (STEPS - BREAK - MIX) as f64), 1.0)
    };
    let d = |k: i64| dice(n, step, k);
    let far = force * unit * hard;
    let mut g = Glitch { slices: Vec::new(), blocks: Vec::new(), ghost: (2.0 + 7.0 * d(0)) * far };
    // a little over the edges: strokes and accents
    let (mut y, mut k) = (-0.25, 10);
    while y < 1.25 {
        let h = 0.036 + 0.125 * d(k);
        let dx = if d(k + 1) < 0.35 + 0.4 * hard { (d(k + 2) * 52.0 - 26.0) * far } else { 0.0 };
        g.slices.push(Slice { y, h, dx, new: d(k + 3) < new });
        y += h;
        k += 4;
    }
    for i in 0..(d(1) * 7.0 * hard * force.min(1.5)) as i64 {
        let k = 1000 + i * 5;
        g.blocks.push(Block {
            x: d(k) * 0.8, y: d(k + 1) * 0.9 + 0.05, w: (6.0 + 28.0 * d(k + 2)) * unit, h: (1.5 + 3.5 * d(k + 3)) * unit,
            accent: d(k + 4) < 0.6,
        });
    }
    g
}

fn decode(n: i64, p: f64, letters: usize, force: f64, unit: f64) -> Decode {
    let steps = if n == 0 { 6 + 2 * letters.min(40) as i64 } else { FLICKER };
    let step = ((p * steps as f64) as i64).min(steps - 1);
    let any = |k: i64| Some((dice(n, step, k) * NOISE.len() as f64) as usize);
    let noise: Vec<Option<usize>> = (0..letters as i64).map(|i| {
        let settled = if n == 0 { step >= 3 + 2 * i } else { step >= 2 || dice(n, step, 100 + i) >= 0.25 };
        if settled { None } else { any(200 + i) }
    }).collect();
    let ghosts = [true, false].into_iter().enumerate().filter_map(|(g, accent)| {
        let d = |k: i64| dice(n, step, 1000 * (g as i64 + 1) + k);
        (d(0) < 0.7).then(|| Ghost {
            noise: noise.iter().enumerate().map(|(i, c)| if d(10 + i as i64) < 0.25 { any(3000 + i as i64) } else { *c }).collect(),
            alpha: 0.25 + 0.55 * d(1), dx: (d(2) * 20.0 - 10.0) * force * unit, dy: (d(3) * 8.0 - 4.0) * force * unit, accent,
        })
    }).collect();
    Decode { noise, ghosts }
}

impl Pose {
    pub fn at(fx: &[Fx], t: f64, letters: usize, unit: f64) -> Pose {
        let mut o = Pose {
            dx: 0.0, dy: 0.0, sx: 1.0, sy: 1.0, rot: 0.0, alpha: 1.0, tint: 0.0, which: 0,
            glitch: None, decode: None, trace: None, shine: None, wave: None,
        };
        // the first that can turns the icon into the other
        let turns = fx.iter().position(|f| matches!(f.kind.as_str(), "glitch" | "flip"));
        for (i, f) in fx.iter().enumerate() {
            let (n, p, _) = turn(f, t, letters);
            if turns == Some(i) {
                o.which = (n % 2) as usize;
            }
            let Some(p) = p else { continue };
            // 0 at both ends, 1 in the middle
            let hill = (1.0 - (p * TAU).cos()) / 2.0;
            let sway = (p * TAU).sin();
            let k = f.force;
            match f.kind.as_str() {
                "glitch" => o.glitch = Some(glitch(n, p, k, unit)),
                "decode" => o.decode = Some(decode(n, p, letters, k, unit)),
                "trace" => o.trace = Some(p),
                "neon" => {
                    let step = (p * 26.0) as i64;
                    // it fails at the start, then stays
                    let off = step < 14 && dice(n, step / 2, 7) < 0.55;
                    if off { o.alpha *= (1.0 - 0.8 * k).clamp(0.06, 1.0) }
                }
                "shine" => o.shine = Some(p),
                "tint" => o.tint = (hill * k).min(1.0),
                "breathe" => o.alpha *= 1.0 - (0.6 * k * hill).min(0.95),
                "pulse" => {
                    // two beats and a pause
                    let beat = |at: f64| (-((p - at) / 0.07).powi(2)).exp();
                    let s = 1.0 + 0.14 * k * (beat(0.2) + 0.7 * beat(0.45));
                    o.sx *= s;
                    o.sy *= s;
                }
                "float" => o.dy += -sway * 9.0 * k * unit,
                "wave" => o.wave = Some((p, 8.0 * k * unit * (hill * 3.0).min(1.0))),
                "swing" => o.rot += sway * 12.0 * k,
                "spin" => {
                    // starts and stops softly when it rests in between
                    let e = if f.rest > 0.0 { p * p * (3.0 - 2.0 * p) } else { p };
                    o.rot += 360.0 * e;
                }
                "flip" => {
                    o.sx *= (p * std::f64::consts::PI).cos().abs();
                    if p > 0.5 && turns == Some(i) {
                        o.which = 1 - o.which;
                    }
                }
                _ => {}
            }
        }
        o
    }
}

/// Whether they turn it round, how much bigger they make it, and how far
/// they push it.
pub fn reach(fx: &[Fx], unit: f64) -> (bool, f64, f64) {
    fx.iter().fold((false, 1.0, 0.0), |(turns, grow, pad), f| match f.kind.as_str() {
        "glitch" => (turns, grow, pad + 36.0 * f.force * unit),
        "decode" => (turns, grow, pad + 11.0 * f.force * unit + 16.0 * unit),
        "float" | "wave" => (turns, grow, pad + 10.0 * f.force * unit),
        "pulse" => (turns, grow * (1.0 + 0.15 * f.force), pad),
        "spin" | "swing" => (true, grow, pad),
        _ => (turns, grow, pad),
    })
}
