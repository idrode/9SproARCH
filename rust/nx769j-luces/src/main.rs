//! nx769j-luces: the RGB lights (fan ring, shoulder triggers, "9S" logo) and
//! the fan of the RedMagic 9S Pro. Used by the shell (Lights.qml), which keeps
//! the settings; nothing is kept here, and nothing stays running.
//!
//!   nx769j-luces leds off
//!   nx769j-luces leds ring=spin:00ffff triggers=breathe:ff0000 logo=static:ffffff
//!                     [brightness=0..100] [speed=slow|normal|fast]
//!       effects: off static breathe; spin (ring), alternate (triggers), beat (logo)
//!       several colours (ring=static:ff0000,0000ff) are dealt out to the zones
//!   nx769j-luces fan auto|quiet|cold|fixed=0..11
//!   nx769j-luces status          {"rpm":..,"level":..,"max":..,"temp":..,"leds":..,"fan":..}
//!
//! Lights: the LED class only (multi_intensity, brightness and the pattern
//! trigger's hw_pattern), so it works with any AW22127 driver. The ring has
//! light only while the fan turns: it shares its supply.
//!
//! Fan: the kernel drives it from the trip temperatures of two sensors, and
//! those can be changed. So a "fixed" speed is a floor: it still speeds up by
//! itself when the phone gets hot. The critical trip is never touched.
//!
//! Root or the video group (96-nx769j-lights.rules).

use std::path::{Path, PathBuf};
use std::time::Duration;
use std::{env, fs, process, thread};

type Res<T> = Result<T, String>;

fn sys() -> PathBuf {
    env::var_os("NX769J_SYS").map_or_else(|| "/sys".into(), PathBuf::from) // tests: a made-up tree
}
fn read(p: &Path) -> Res<String> {
    fs::read_to_string(p).map(|s| s.trim().to_string()).map_err(|e| format!("{}: {e}", p.display()))
}
fn write(p: &Path, v: &str) -> Res<()> {
    fs::write(p, v).map_err(|e| format!("{}: {e}", p.display()))
}
fn writable(p: &Path) -> bool {
    fs::OpenOptions::new().write(true).open(p).is_ok()
}
fn number(p: &Path) -> Option<i64> {
    read(p).ok()?.parse().ok()
}

// ── lights ──────────────────────────────────────────────────────────────

const PARTS: [(&str, &[&str]); 3] = [
    ("ring", &["rgb:fan-1", "rgb:fan-2", "rgb:fan-3", "rgb:fan-4"]), // counterclockwise
    ("triggers", &["rgb:shoulder-left", "rgb:shoulder-right"]),
    ("logo", &["rgb:logo"]),
];

#[derive(Debug, PartialEq, Clone)]
enum Light {
    Off,
    Static(u32),
    /// (level, ms): each level ramps to the next one, the last to the first.
    /// The chip holds 12 of these for triggers and logo together, 36 for the
    /// ring, none over 8191 ms.
    Pattern(Vec<(u32, u32)>),
}

/// What zone `i` of the `n` of its part does. `top`: brightest level, 1..=255.
fn light(effect: &str, i: u32, n: u32, top: u32, pace: f32) -> Res<Light> {
    let ms = |t: u32| ((t as f32 * pace) as u32).clamp(1, 8191);
    Ok(match effect {
        "off" => Light::Off,
        "static" => Light::Static(top),
        "breathe" => Light::Pattern(vec![(0, ms(1400)), (top, ms(1400)), (0, ms(300))]),
        // one light after another, each fading as the next one comes in
        "spin" | "alternate" => {
            let step = ms(if effect == "spin" { 250 } else { 700 });
            let dark = (n.max(2) - 2) * step;
            let mut f = Vec::new();
            if i + 1 == n {
                f.push((top, step));
                f.push((0, dark));
                f.push((0, step));
            } else {
                f.push((0, i * step));
                f.push((0, step));
                f.push((top, step));
                f.push((0, dark - i * step));
            }
            f.retain(|&(_, t)| t > 0);
            Light::Pattern(f)
        }
        "beat" => Light::Pattern(vec![(0, ms(120)), (top, ms(180)), (0, ms(120)), (top * 7 / 10, ms(350)), (0, ms(900))]),
        _ => return Err(format!("unknown effect: {effect}")),
    })
}

fn colour(s: &str) -> Res<[u8; 3]> {
    let bad = || format!("not a colour (RRGGBB): {s}");
    if s.len() != 6 {
        return Err(bad());
    }
    let v = u32::from_str_radix(s, 16).map_err(|_| bad())?;
    Ok([(v >> 16) as u8, (v >> 8) as u8, v as u8])
}

fn set_led(led: &Path, want: &Light, c: [u8; 3]) -> Res<()> {
    let trigger = led.join("trigger");
    let patterned = || read(&trigger).is_ok_and(|t| t.contains("[pattern]"));
    let intensity = || write(&led.join("multi_intensity"), &format!("{} {} {}", c[0], c[1], c[2]));
    match want {
        Light::Off => write(&led.join("brightness"), "0"), // also takes the trigger away
        Light::Static(level) => {
            if patterned() {
                write(&trigger, "none")?;
            }
            intensity()?;
            write(&led.join("brightness"), &level.to_string())
        }
        Light::Pattern(frames) => {
            let hw = led.join("hw_pattern");
            if !patterned() {
                write(&trigger, "pattern")?;
            }
            // the file is new and root's until udev's rule has seen it
            for _ in 0..60 {
                if writable(&hw) {
                    break;
                }
                thread::sleep(Duration::from_millis(50));
            }
            intensity()?;
            let text: Vec<String> = frames.iter().map(|(l, t)| format!("{l} {t}")).collect();
            write(&hw, &text.join(" "))
        }
    }
}

fn leds(args: &[String]) -> Res<()> {
    let (mut bright, mut pace) = (100.0f32, 1.0f32);
    let mut parts: Vec<(usize, String, Vec<[u8; 3]>)> = Vec::new();
    for a in args {
        if a == "off" {
            parts = (0..PARTS.len()).map(|p| (p, "off".into(), vec![[0; 3]])).collect();
            continue;
        }
        let (k, v) = a.split_once('=').ok_or(format!("what is {a}?"))?;
        match k {
            "brightness" => bright = v.parse::<f32>().map_err(|e| format!("{a}: {e}"))?.clamp(0.0, 100.0),
            "speed" => {
                pace = match v {
                    "slow" => 2.0,
                    "normal" => 1.0,
                    "fast" => 0.5,
                    _ => return Err(format!("unknown speed: {v}")),
                }
            }
            _ => {
                let p = PARTS.iter().position(|p| p.0 == k).ok_or(format!("unknown part: {k}"))?;
                let (effect, cs) = v.split_once(':').unwrap_or((v, "ffffff"));
                parts.push((p, effect.into(), cs.split(',').map(colour).collect::<Res<_>>()?));
            }
        }
    }
    if parts.is_empty() {
        return Err("no lights named".into());
    }
    // the eye sees the low end better: squared
    let b = bright / 100.0;
    let top = ((0.02 + 0.98 * b * b) * 255.0).round().max(1.0) as u32;
    let mut todo = Vec::new();
    for (p, effect, cs) in &parts {
        let zones = PARTS[*p].1;
        for (i, z) in zones.iter().enumerate() {
            todo.push((z, light(effect, i as u32, zones.len() as u32, top, pace)?, cs[i % cs.len()]));
        }
    }
    // the triggers first, all of them: making them takes a while, and zones
    // written together start together
    for (z, l, _) in &todo {
        let t = sys().join("class/leds").join(z).join("trigger");
        if matches!(l, Light::Pattern(_)) && !read(&t)?.contains("[pattern]") {
            write(&t, "pattern")?;
        }
    }
    for (z, l, c) in &todo {
        set_led(&sys().join("class/leds").join(z), l, *c)?;
    }
    Ok(())
}

// ── fan ─────────────────────────────────────────────────────────────────

/// The temperature (m°C) at which each level, from 1, starts.
fn curve(mode: &str, levels: usize) -> Res<Vec<i64>> {
    let line = |from: i64, step: i64| (0..levels as i64).map(|n| (from + n * step) * 1000).collect::<Vec<_>>();
    Ok(match mode {
        "auto" => line(40, 4), // as in the device tree
        "quiet" => line(60, 3),
        "cold" => line(30, 3),
        _ => {
            let n: usize = mode
                .strip_prefix("fixed=")
                .and_then(|n| n.parse().ok())
                .filter(|n| *n <= levels)
                .ok_or(format!("unknown fan mode: {mode}"))?;
            // up to it, always; past it, only when it is really hot
            line(60, 3).iter().enumerate().map(|(i, t)| if i < n { 1000 } else { *t.max(&76_000) }).collect()
        }
    })
}

struct Zone {
    dir: PathBuf,
    /// temperature files of the fan's trips, level 1 first
    trips: Vec<PathBuf>,
}

fn entries(class: &str, prefix: &str) -> Vec<PathBuf> {
    let Ok(d) = fs::read_dir(sys().join("class").join(class)) else { return vec![] };
    d.flatten().filter(|e| e.file_name().to_string_lossy().starts_with(prefix)).map(|e| e.path()).collect()
}
fn zones() -> Vec<Zone> {
    let mut all = Vec::new();
    for dir in entries("thermal", "thermal_zone") {
        if !read(&dir.join("type")).is_ok_and(|t| t == "cpu7-top-thermal" || t == "gpuss0-thermal") {
            continue;
        }
        let trips = (0..)
            .map(|i| (dir.join(format!("trip_point_{i}_type")), dir.join(format!("trip_point_{i}_temp"))))
            .take_while(|(k, _)| k.exists())
            .filter(|(k, _)| read(k).is_ok_and(|t| t == "active"))
            .map(|(_, t)| t)
            .collect();
        all.push(Zone { dir, trips });
    }
    all
}
fn cooler() -> Option<PathBuf> {
    entries("thermal", "cooling_device").into_iter().find(|d| read(&d.join("type")).is_ok_and(|t| t == "pwm-fan"))
}

/// The levels the fan may be at now: lowest and highest (each level holds
/// until 2 °C under its trip).
fn expected(temps: &[i64], trips: &[i64]) -> (i64, i64) {
    let at = |slack: i64| {
        temps.iter().map(|t| trips.iter().filter(|trip| *t >= **trip - slack).count() as i64).max().unwrap_or(0)
    };
    (at(0), at(2000))
}

fn fan(mode: &str) -> Res<()> {
    let zones = zones();
    let cooler = cooler().ok_or("no fan")?;
    let levels = number(&cooler.join("max_state")).ok_or("no fan levels")? as usize;
    if zones.is_empty() || zones.iter().any(|z| z.trips.len() != levels) {
        return Err("the fan's temperatures are not as expected: nothing changed".into());
    }
    let want = curve(mode, levels)?;
    for z in &zones {
        for (f, t) in z.trips.iter().zip(&want) {
            write(f, &t.to_string())?;
        }
    }
    // The governor only lets a level go (or takes it) when it sees the
    // temperature move, and it looks when a trip changes: move one by 0.001 °C
    // until the fan is where it should be.
    for i in 0..40 {
        thread::sleep(Duration::from_millis(150));
        let temps: Vec<i64> = zones.iter().filter_map(|z| number(&z.dir.join("temp"))).collect();
        let (low, high) = expected(&temps, &want);
        if number(&cooler.join("cur_state")).is_some_and(|s| s >= low && s <= high) {
            break;
        }
        for z in &zones {
            write(&z.trips[levels - 1], &(want[levels - 1] + (i + 1) % 2).to_string())?;
        }
    }
    for z in &zones {
        write(&z.trips[levels - 1], &want[levels - 1].to_string())?;
    }
    Ok(())
}

fn status() -> String {
    let n = |v: Option<i64>| v.map_or("null".to_string(), |v| v.to_string());
    let c = cooler();
    let of = |f: &str| n(c.as_ref().and_then(|c| number(&c.join(f))));
    let rpm = entries("hwmon", "hwmon").into_iter().find(|d| read(&d.join("name")).is_ok_and(|t| t == "pwmfan"));
    let zones = zones();
    let temp = zones.iter().filter_map(|z| number(&z.dir.join("temp"))).max();
    format!(
        "{{\"rpm\":{},\"level\":{},\"max\":{},\"temp\":{},\"leds\":{},\"fan\":{}}}",
        n(rpm.and_then(|d| number(&d.join("fan1_input")))),
        of("cur_state"),
        of("max_state"),
        n(temp.map(|t| t / 1000)),
        PARTS.iter().flat_map(|p| p.1).all(|z| writable(&sys().join("class/leds").join(z).join("trigger"))),
        !zones.is_empty() && zones.iter().all(|z| !z.trips.is_empty() && z.trips.iter().all(|t| writable(t))),
    )
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    let done = match args.first().map(String::as_str) {
        Some("leds") => leds(&args[1..]),
        Some("fan") if args.len() == 2 => fan(&args[1]),
        Some("status") => {
            println!("{}", status());
            Ok(())
        }
        _ => Err("nx769j-luces leds off|ring=…|triggers=…|logo=… [brightness=] [speed=] | fan auto|quiet|cold|fixed=N | status".into()),
    };
    if let Err(e) = done {
        eprintln!("nx769j-luces: {e}");
        process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn frames(effect: &str, i: u32, n: u32, pace: f32) -> Vec<(u32, u32)> {
        match light(effect, i, n, 255, pace).unwrap() {
            Light::Pattern(f) => f,
            other => panic!("{other:?}"),
        }
    }

    #[test]
    fn programs_fit_the_chip() {
        for pace in [0.5, 1.0, 2.0] {
            let ring = ["breathe", "spin"].map(|e| (0..4).map(|i| frames(e, i, 4, pace).len()).sum::<usize>());
            assert!(ring.iter().all(|n| *n <= 36));
            for t in ["breathe", "alternate"] {
                for l in ["breathe", "beat"] {
                    let n: usize = (0..2).map(|i| frames(t, i, 2, pace).len()).sum::<usize>() + frames(l, 0, 1, pace).len();
                    assert!(n <= 12, "{t} {l}: {n}");
                }
            }
            for f in (0..4).flat_map(|i| frames("spin", i, 4, pace)).chain(frames("breathe", 0, 1, pace)) {
                assert!((1..=8191).contains(&f.1));
            }
        }
    }

    /// Level of a pattern at time t.
    fn at(f: &[(u32, u32)], mut t: u32) -> f32 {
        t %= f.iter().map(|x| x.1).sum::<u32>();
        for (k, &(a, ms)) in f.iter().enumerate() {
            if t < ms {
                let b = f[(k + 1) % f.len()].0;
                return a as f32 + (b as f32 - a as f32) * t as f32 / ms as f32;
            }
            t -= ms;
        }
        unreachable!()
    }

    #[test]
    fn spin_goes_round() {
        for (effect, n) in [("spin", 4u32), ("alternate", 2)] {
            let z: Vec<_> = (0..n).map(|i| frames(effect, i, n, 1.0)).collect();
            let total = |f: &Vec<(u32, u32)>| f.iter().map(|x| x.1).sum::<u32>();
            assert!(z.iter().all(|f| total(f) == total(&z[0])), "{effect}: {z:?}");
            let step = total(&z[0]) / n;
            for i in 0..n {
                let t = (i + 1) * step; // zone i at its brightest, the others dark
                for (k, f) in z.iter().enumerate() {
                    assert_eq!(at(f, t), if k as u32 == i { 255.0 } else { 0.0 }, "{effect} zone {k} at {t}");
                }
            }
        }
    }

    #[test]
    fn curves() {
        for m in ["auto", "quiet", "cold", "fixed=0", "fixed=4", "fixed=11"] {
            let c = curve(m, 11).unwrap();
            assert!(c.windows(2).all(|w| w[0] <= w[1]), "{m}");
            assert!(c[10] <= 90_000, "{m}: full speed by 90 °C");
        }
        assert_eq!(curve("auto", 11).unwrap()[10], 80_000);
        assert!(curve("fixed=12", 11).is_err());
        assert_eq!(expected(&[45_000, 30_000], &curve("fixed=4", 11).unwrap()), (4, 4));
        assert_eq!(expected(&[43_000], &curve("auto", 11).unwrap()), (1, 2));
    }
}
