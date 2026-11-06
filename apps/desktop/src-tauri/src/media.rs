//! Stores media files for cards. Photos and screenshots become WebP to save
//! space; everything else is kept byte for byte.

use crate::error::AppError;
use image::{DynamicImage, ImageDecoder, ImageReader};
use serde::Serialize;
use std::io::Cursor;
use std::path::Path;
use uuid::Uuid;

const MAX_MEDIA_BYTES: u64 = 50 * 1024 * 1024;
const MAX_IMAGE_EDGE: u32 = 1920;
const WEBP_QUALITY: f32 = 82.0;
const EXTENSIONS: &[&str] = &[
    "png", "jpg", "jpeg", "gif", "webp", "svg", "mp3", "wav", "ogg", "m4a", "mp4", "webm", "mov",
];
/// GIF stays out because re-encoding would drop its animation.
const CONVERTIBLE: &[&str] = &["png", "jpg", "jpeg"];

#[derive(Debug, Serialize)]
pub struct ImportedMedia {
    pub filename: String,
    pub original_bytes: u64,
    pub stored_bytes: u64,
}

pub fn import_file(media_dir: &Path, source_path: &str) -> Result<ImportedMedia, AppError> {
    let source = std::fs::canonicalize(source_path)?;
    let metadata = source.metadata()?;
    if !metadata.is_file() {
        return Err(too_large());
    }
    ensure_size(metadata.len())?;
    let extension = source
        .extension()
        .and_then(|value| value.to_str())
        .unwrap_or_default()
        .to_string();
    import_bytes(media_dir, &std::fs::read(source)?, &extension)
}

pub fn import_bytes(
    media_dir: &Path,
    bytes: &[u8],
    extension: &str,
) -> Result<ImportedMedia, AppError> {
    ensure_size(bytes.len() as u64)?;
    let extension = extension.to_lowercase();
    if !EXTENSIONS.contains(&extension.as_str()) {
        return Err(AppError::Message("Nicht unterstützter Medientyp.".into()));
    }
    let converted = CONVERTIBLE
        .contains(&extension.as_str())
        .then(|| to_webp(bytes))
        .flatten()
        .filter(|webp| webp.len() < bytes.len());
    let (stored, stored_extension) = match &converted {
        Some(webp) => (webp.as_slice(), "webp"),
        None => (bytes, extension.as_str()),
    };
    let filename = format!("{}.{stored_extension}", Uuid::new_v4());
    std::fs::create_dir_all(media_dir)?;
    std::fs::write(media_dir.join(&filename), stored)?;
    Ok(ImportedMedia {
        filename,
        original_bytes: bytes.len() as u64,
        stored_bytes: stored.len() as u64,
    })
}

/// Returns `None` for an image that cannot be decoded, which is then kept as is.
fn to_webp(bytes: &[u8]) -> Option<Vec<u8>> {
    let image = shrink(decode_upright(bytes)?).into_rgba8();
    let encoder = webp::Encoder::from_rgba(image.as_raw(), image.width(), image.height());
    Some(encoder.encode(WEBP_QUALITY).to_vec())
}

fn decode_upright(bytes: &[u8]) -> Option<DynamicImage> {
    let mut decoder = ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .ok()?
        .into_decoder()
        .ok()?;
    let orientation = decoder.orientation().ok()?;
    let mut image = DynamicImage::from_decoder(decoder).ok()?;
    image.apply_orientation(orientation);
    Some(image)
}

fn shrink(image: DynamicImage) -> DynamicImage {
    if image.width().max(image.height()) > MAX_IMAGE_EDGE {
        image.thumbnail(MAX_IMAGE_EDGE, MAX_IMAGE_EDGE)
    } else {
        image
    }
}

fn ensure_size(bytes: u64) -> Result<(), AppError> {
    if bytes > MAX_MEDIA_BYTES {
        return Err(too_large());
    }
    Ok(())
}

fn too_large() -> AppError {
    AppError::Message("Mediendateien müssen reguläre Dateien mit höchstens 50 MB sein.".into())
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::{ImageFormat, RgbaImage};

    fn png(width: u32, height: u32) -> Vec<u8> {
        let image = RgbaImage::from_fn(width, height, |x, y| {
            image::Rgba([(x % 251) as u8, (y % 241) as u8, ((x * y) % 239) as u8, 255])
        });
        let mut bytes = Cursor::new(Vec::new());
        image.write_to(&mut bytes, ImageFormat::Png).unwrap();
        bytes.into_inner()
    }

    #[test]
    fn large_images_become_smaller_webp_files() {
        let directory = tempfile::tempdir().unwrap();
        let source = png(2400, 1200);
        let imported = import_bytes(directory.path(), &source, "PNG").unwrap();
        assert!(imported.filename.ends_with(".webp"));
        assert!(imported.stored_bytes < imported.original_bytes);
        let bytes = std::fs::read(directory.path().join(&imported.filename)).unwrap();
        let decoded = webp::Decoder::new(&bytes).decode().unwrap();
        assert_eq!((decoded.width(), decoded.height()), (1920, 960));
    }

    #[test]
    fn other_media_is_kept_unchanged() {
        let directory = tempfile::tempdir().unwrap();
        let imported = import_bytes(directory.path(), b"<svg></svg>", "svg").unwrap();
        assert!(imported.filename.ends_with(".svg"));
        assert_eq!(imported.stored_bytes, 11);
    }

    #[test]
    fn undecodable_images_are_kept_and_unknown_types_rejected() {
        let directory = tempfile::tempdir().unwrap();
        let imported = import_bytes(directory.path(), b"not an image", "png").unwrap();
        assert!(imported.filename.ends_with(".png"));
        assert!(import_bytes(directory.path(), b"x", "exe").is_err());
    }
}
