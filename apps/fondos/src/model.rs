//! Finds the subject of a picture with IS-Net (ONNX Runtime, on the CPU):
//! "foto" for photos, "dibujo" for flat drawings. Each model (~175 MB) is
//! downloaded the first time it is needed; the pictures never leave the phone.

use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;

use image::{imageops, GrayImage, RgbImage};
use ort::{session::Session, value::Tensor};

const SIDE: u32 = 1024;
const URL: &str = "https://github.com/danielgatis/rembg/releases/download/v0.0.0/";

fn file(drawing: bool) -> (&'static str, u64) {
    if drawing { ("isnet-anime.onnx", 176_069_933) } else { ("isnet-general-use.onnx", 178_648_008) }
}

fn dir() -> PathBuf {
    std::env::var_os("XDG_DATA_HOME").map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".local/share"))
        .join("nx769j-fondos")
}

/// The model's file, downloading it if needed (`progress`: 0 to 1).
fn fetch(drawing: bool, progress: &dyn Fn(f64)) -> Result<PathBuf, String> {
    let (name, size) = file(drawing);
    let path = dir().join(name);
    let len = |p: &PathBuf| std::fs::metadata(p).map(|m| m.len()).unwrap_or(0);
    if len(&path) == size {
        return Ok(path);
    }
    std::fs::create_dir_all(dir()).map_err(|e| e.to_string())?;
    let part = dir().join(format!("{name}.part"));
    let fail = || "No se pudo descargar el modelo (¿hay internet?)".to_string();
    let mut curl = Command::new("curl").args(["-sfL", "--speed-time", "30", "--speed-limit", "1000", "-o"])
        .arg(&part).arg(format!("{URL}{name}")).spawn().map_err(|_| fail())?;
    loop {
        match curl.try_wait() {
            Ok(None) => {}
            Ok(Some(s)) if s.success() && len(&part) == size => break,
            _ => return Err(fail()),
        }
        progress(len(&part) as f64 / size as f64);
        std::thread::sleep(Duration::from_millis(250));
    }
    std::fs::rename(&part, &path).map_err(|e| e.to_string())?;
    Ok(path)
}

/// The subject, white on black, as large as `img`.
pub fn subject(img: &RgbImage, drawing: bool, progress: &dyn Fn(f64)) -> Result<GrayImage, String> {
    let path = fetch(drawing, progress)?;
    progress(1.0);
    run(img, path).map_err(|e| format!("Falló el recorte: {e}"))
}

fn run(img: &RgbImage, path: PathBuf) -> Result<GrayImage, String> {
    let small = imageops::resize(img, SIDE, SIDE, imageops::FilterType::Triangle);
    let max = small.as_raw().iter().copied().max().unwrap_or(1).max(1) as f32;
    let n = (SIDE * SIDE) as usize;
    let mut input = vec![0f32; n * 3];
    for (i, p) in small.pixels().enumerate() {
        for c in 0..3 {
            input[c * n + i] = p[c] as f32 / max - 0.5;
        }
    }
    let env = ort::init().build().map_err(|e| e.to_string())?;
    let mut session = Session::builder(&env).map_err(|e| e.to_string())?
        .with_intra_threads(6).map_err(|e| e.to_string())?
        .commit_from_file(path).map_err(|e| e.to_string())?;
    let tensor = Tensor::from_array(([1usize, 3, SIDE as usize, SIDE as usize], input)).map_err(|e| e.to_string())?;
    let out = session.run(ort::inputs![tensor]).map_err(|e| e.to_string())?;
    let (_, data) = out[0].try_extract_tensor::<f32>().map_err(|e| e.to_string())?;
    let data = data.get(..n).ok_or("salida inesperada")?;
    let (lo, hi) = data.iter().fold((f32::MAX, f32::MIN), |(a, b), v| (a.min(*v), b.max(*v)));
    let mask = GrayImage::from_raw(SIDE, SIDE,
        data.iter().map(|v| ((v - lo) / (hi - lo).max(1e-6) * 255.0) as u8).collect()).ok_or("salida inesperada")?;
    Ok(imageops::resize(&mask, img.width(), img.height(), imageops::FilterType::Triangle))
}
