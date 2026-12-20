//! Contact photos: a picture from the user's files, cropped to the square
//! chosen on screen, made small and put in the vCard as a JPEG data URI.
//! The book (evolution's file backend) then keeps it as a file in its
//! `photos/` folder and the card points to it (PHOTO;VALUE=uri:file://...).

use std::io::Cursor;
use std::path::{Path, PathBuf};

use base64::Engine;
use image::{imageops::FilterType, DynamicImage, ImageDecoder, ImageReader};
use serde::{Deserialize, Serialize};

/// Side of the stored photo, in pixels.
const SIDE: u32 = 480;

/// A new photo: the file and the square to keep, as fractions of the
/// picture's width (x, size) and height (y), after the camera's rotation.
#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct Crop {
    pub path: String,
    pub x: f64,
    pub y: f64,
    pub size: f64,
}

fn open(path: &Path) -> Result<DynamicImage, String> {
    let mut decoder = ImageReader::open(path)
        .map_err(|e| e.to_string())?
        .with_guessed_format()
        .map_err(|e| e.to_string())?
        .into_decoder()
        .map_err(|e| e.to_string())?;
    let orientation = decoder.orientation().ok();
    let mut img = DynamicImage::from_decoder(decoder).map_err(|e| e.to_string())?;
    if let Some(o) = orientation {
        img.apply_orientation(o);
    }
    Ok(img)
}

/// The vCard 4 PHOTO value for a crop: data:image/jpeg;base64,...
pub fn make(crop: &Crop) -> Result<String, String> {
    let path = crop.path.strip_prefix("file://").unwrap_or(&crop.path);
    let img = open(Path::new(path)).map_err(|e| format!("No se pudo abrir la foto: {e}"))?;
    let (w, h) = (img.width() as f64, img.height() as f64);
    let side = (crop.size.clamp(0.01, 1.0) * w).min(w).min(h).max(1.0);
    let x = (crop.x * w).clamp(0.0, w - side);
    let y = (crop.y * h).clamp(0.0, h - side);
    let square = img.crop_imm(x as u32, y as u32, side as u32, side as u32);
    let small = if square.width() > SIDE { square.resize_exact(SIDE, SIDE, FilterType::Lanczos3) } else { square };
    let mut jpeg = Vec::new();
    let mut cursor = Cursor::new(&mut jpeg);
    let enc = image::codecs::jpeg::JpegEncoder::new_with_quality(&mut cursor, 85);
    small.to_rgb8().write_with_encoder(enc).map_err(|e| e.to_string())?;
    Ok(format!("data:image/jpeg;base64,{}", base64::engine::general_purpose::STANDARD.encode(&jpeg)))
}

/// What QML can show for a PHOTO line: a file:// URL. Inline photos
/// (data URIs, or vCard 3 ENCODING=b) are written to the cache first.
pub fn display(params: &str, value: &str, uid: &str) -> String {
    let v = value.trim();
    if v.starts_with("file://") {
        return v.to_string();
    }
    let b64 = if let Some(i) = v.find(";base64,") {
        &v[i + 8..]
    } else if params.to_ascii_lowercase().contains("encoding=b") {
        v
    } else {
        return String::new();
    };
    let Ok(bytes) = base64::engine::general_purpose::STANDARD.decode(b64.replace(['\\', ' '], "")) else {
        return String::new();
    };
    let dir = cache_dir();
    if std::fs::create_dir_all(&dir).is_err() {
        return String::new();
    }
    // a name per content, so a changed photo is not taken from QML's cache
    let mut h: u64 = 1469598103934665603;
    for b in uid.bytes().chain(bytes.iter().copied()) {
        h = (h ^ b as u64).wrapping_mul(1099511628211);
    }
    let file = dir.join(format!("{h:016x}.img"));
    if !file.exists() && std::fs::write(&file, &bytes).is_err() {
        return String::new();
    }
    format!("file://{}", file.display())
}

fn cache_dir() -> PathBuf {
    let base = std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".cache"));
    base.join("nx769j-contactos")
}
