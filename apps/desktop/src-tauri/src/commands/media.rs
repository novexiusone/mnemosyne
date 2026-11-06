use super::result;
use crate::db::Db;
use crate::error::AppError;
use crate::media::{self, ImportedMedia};
use std::path::PathBuf;
use std::sync::Mutex;

#[tauri::command]
pub fn import_media(
    db: tauri::State<'_, Mutex<Db>>,
    source_path: String,
) -> Result<ImportedMedia, String> {
    result(media_dir(&db).and_then(|directory| media::import_file(&directory, &source_path)))
}

#[tauri::command]
pub fn import_media_bytes(
    db: tauri::State<'_, Mutex<Db>>,
    bytes: Vec<u8>,
    extension: String,
) -> Result<ImportedMedia, String> {
    result(media_dir(&db).and_then(|directory| media::import_bytes(&directory, &bytes, &extension)))
}

fn media_dir(db: &Mutex<Db>) -> Result<PathBuf, AppError> {
    Ok(db
        .lock()
        .map_err(|error| AppError::Message(error.to_string()))?
        .media_dir
        .clone())
}
