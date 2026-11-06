use super::result;
use crate::db::Db;
use crate::error::AppError;
use crate::media::{self, ImportedMedia};
use std::path::PathBuf;
use std::sync::Mutex;
use tauri::ipc::{InvokeBody, Request};

const EXTENSION_HEADER: &str = "x-media-extension";

#[tauri::command]
pub fn import_media(
    db: tauri::State<'_, Mutex<Db>>,
    source_path: String,
) -> Result<ImportedMedia, String> {
    result(media_dir(&db).and_then(|directory| media::import_file(&directory, &source_path)))
}

/// Takes the file as a raw body: as JSON, a 50 MB recording would become a 200 MB array of numbers.
#[tauri::command]
pub fn import_media_bytes(
    db: tauri::State<'_, Mutex<Db>>,
    request: Request<'_>,
) -> Result<ImportedMedia, String> {
    let InvokeBody::Raw(bytes) = request.body() else {
        return Err("Die Mediendatei konnte nicht gelesen werden.".into());
    };
    let extension = request
        .headers()
        .get(EXTENSION_HEADER)
        .and_then(|value| value.to_str().ok())
        .unwrap_or_default();
    result(media_dir(&db).and_then(|directory| media::import_bytes(&directory, bytes, extension)))
}

fn media_dir(db: &Mutex<Db>) -> Result<PathBuf, AppError> {
    Ok(db
        .lock()
        .map_err(|error| AppError::Message(error.to_string()))?
        .media_dir
        .clone())
}
