//! Moving wallpapers. A video, or a GIF / WebP that moves, becomes two files:
//! the wallpaper itself, a still picture (its first frame), which is what
//! the rest of the shell knows about; and .live/<its name>.mp4, which the
//! home screen (rootfs/shell/LiveWallpaper.qml) and the lock screen
//! (nx769j-greeter's live.rs) play over it. ffmpeg does the work.

use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Mutex;

/// Longest animation kept, in seconds.
pub const LONGEST: f64 = 30.0;
const VIDEOS: [&str; 8] = ["mp4", "m4v", "mov", "mkv", "webm", "avi", "3gp", "ogv"];

fn ext(p: &Path) -> String {
    p.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default()
}

pub fn is_video(p: &Path) -> bool {
    VIDEOS.contains(&ext(p).as_str())
}

/// A video, or a picture with more than one frame.
pub fn moves(p: &Path) -> bool {
    use image::AnimationDecoder;
    let open = || std::fs::File::open(p).ok().map(BufReader::new);
    match ext(p).as_str() {
        "gif" => open().and_then(|f| image::codecs::gif::GifDecoder::new(f).ok())
            .is_some_and(|d| d.into_frames().take(2).filter(|f| f.is_ok()).count() == 2),
        "webp" => open().and_then(|f| image::codecs::webp::WebPDecoder::new(f).ok()).is_some_and(|d| d.has_animation()),
        _ => is_video(p),
    }
}

fn ffmpeg() -> Command {
    let mut c = Command::new("ffmpeg");
    c.args(["-hide_banner", "-loglevel", "error", "-nostdin", "-y"]).stdin(Stdio::null());
    c
}

fn seconds(p: &Path) -> f64 {
    Command::new("ffprobe").args(["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0"]).arg(p).output().ok()
        .and_then(|o| String::from_utf8_lossy(&o.stdout).trim().parse().ok()).unwrap_or(0.0)
}

/// Where a video's still picture is kept: another once the video changes.
pub fn still_path(p: &Path) -> PathBuf {
    use std::hash::{Hash, Hasher};
    let mut h = std::collections::hash_map::DefaultHasher::new();
    p.hash(&mut h);
    if let Ok(m) = std::fs::metadata(p) {
        m.len().hash(&mut h);
        m.modified().ok().hash(&mut h);
    }
    let cache = std::env::var_os("XDG_CACHE_HOME").map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".cache"));
    cache.join(format!("nx769j-fondos/{:016x}.jpg", h.finish()))
}

/// The first frame of a video, one video at a time.
pub fn still(p: &Path) -> Result<PathBuf, String> {
    static ONE: Mutex<()> = Mutex::new(());
    let _one = ONE.lock().unwrap_or_else(|e| e.into_inner());
    let out = still_path(p);
    if out.exists() {
        return Ok(out);
    }
    if let Some(d) = out.parent() {
        std::fs::create_dir_all(d).map_err(|e| e.to_string())?;
    }
    let part = out.with_extension("part.jpg");
    let ok = ffmpeg().args(["-threads", "2", "-i"]).arg(p).args(["-map", "0:v:0", "-frames:v", "1", "-q:v", "2", "-update", "1"]).arg(&part)
        .stderr(Stdio::null()).status().is_ok_and(|s| s.success());
    if !ok || !part.exists() {
        return Err("No se pudo abrir el vídeo".into());
    }
    std::fs::rename(&part, &out).map_err(|e| e.to_string())?;
    Ok(out)
}

/// Makes the animation (`out`, .mp4) and its first frame (`first`, .png) from
/// the part (x, y, w, h: fractions; w 0 = all) of `from`. No sound, no larger
/// than the screen, 30 frames a second at most. `progress`: 0 to 1.
pub fn make(from: &Path, (x, y, w, h): (f64, f64, f64, f64), out: &Path, first: &Path, progress: &dyn Fn(f64)) -> Result<(), String> {
    let total = match seconds(from) { t if t > 0.0 => t.min(LONGEST), _ => LONGEST };
    let crop = if w > 0.0 {
        let c = |v: f64| v.clamp(0.0, 1.0);
        format!("crop=trunc(iw*{:.5}):trunc(ih*{:.5}):iw*{:.5}:ih*{:.5},", c(w).max(0.01), c(h).max(0.01), c(x), c(y))
    } else { String::new() };
    // as small as still covers the screen, never larger than it was; even sides
    let k = "min(1\\,max(1116/iw\\,2480/ih))";
    let filter = format!("{crop}scale=trunc(iw*{k}/2)*2:trunc(ih*{k}/2)*2:flags=bicubic:out_color_matrix=bt709:out_range=tv,setsar=1");
    let mut child = ffmpeg().arg("-i").arg(from)
        .args(["-t", &LONGEST.to_string(), "-map", "0:v:0", "-an", "-sn", "-vf", &filter, "-fpsmax", "30",
               "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p", "-threads", "6",
               "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv",
               "-movflags", "+faststart", "-progress", "pipe:1", "-f", "mp4"]).arg(out)
        .stdout(Stdio::piped()).stderr(Stdio::null()).spawn().map_err(|e| format!("No se pudo usar ffmpeg: {e}"))?;
    if let Some(o) = child.stdout.take() {
        for line in BufReader::new(o).lines().map_while(Result::ok) {
            if let Some(us) = line.strip_prefix("out_time_us=").and_then(|v| v.parse::<f64>().ok()) {
                progress((us / 1e6 / total).clamp(0.0, 1.0));
            }
        }
    }
    let fail = || "No se pudo preparar la animación".to_string();
    if !child.wait().is_ok_and(|s| s.success()) {
        return Err(fail());
    }
    let ok = ffmpeg().arg("-i").arg(out).args(["-frames:v", "1", "-update", "1"]).arg(first).status().is_ok_and(|s| s.success());
    if ok && first.exists() { Ok(()) } else { Err(fail()) }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dir() -> PathBuf {
        let d = std::env::temp_dir().join(format!("fondos-moving-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        d
    }
    fn sample(name: &str, args: &[&str]) -> PathBuf {
        let p = dir().join(name);
        assert!(ffmpeg().args(["-f", "lavfi", "-i"]).args(args).arg(&p).status().unwrap().success());
        p
    }

    #[test]
    fn what_moves() {
        assert!(moves(&sample("a.gif", &["testsrc=s=64x64:r=5:d=1"])));
        assert!(!moves(&sample("b.gif", &["testsrc=s=64x64:r=5:d=1", "-frames:v", "1"])));
        assert!(!moves(&sample("c.png", &["testsrc=s=64x64:r=5:d=1", "-frames:v", "1", "-update", "1"])));
        assert!(moves(Path::new("x.MP4")));
    }

    #[test]
    fn a_part_of_a_gif() {
        // odd sizes, and a part: even sides come out, not larger than it was
        let gif = sample("d.gif", &["testsrc=s=301x201:r=10:d=1"]);
        let (out, first) = (dir().join("d.mp4"), dir().join("d.png"));
        make(&gif, (0.25, 0.0, 0.5, 1.0), &out, &first, &|_| {}).unwrap();
        assert_eq!(image::image_dimensions(&first).unwrap(), (150, 200));
        assert!((seconds(&out) - 1.0).abs() < 0.2);
        // all of a large one: as small as still covers the screen
        let big = sample("e.mp4", &["testsrc=s=2560x2560:r=5:d=1", "-pix_fmt", "yuv420p"]);
        make(&big, (0.0, 0.0, 0.0, 0.0), &out, &first, &|_| {}).unwrap();
        assert_eq!(image::image_dimensions(&first).unwrap(), (2480, 2480));
        assert!(still(&big).unwrap().exists());
        let _ = std::fs::remove_file(still_path(&big));
    }
}
