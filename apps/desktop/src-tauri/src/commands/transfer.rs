use super::result;
use crate::{anki, db::Db, models::ImportSummary};
use std::sync::Mutex;

#[tauri::command]
pub fn export_csv(
    db: tauri::State<'_, Mutex<Db>>,
    deck_id: Option<String>,
    path: String,
) -> Result<usize, String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .export_csv(deck_id, &path),
    )
}

#[tauri::command]
pub fn inspect_apkg(path: String) -> Result<ImportSummary, String> {
    result(anki::inspect(&path))
}

#[tauri::command]
pub fn import_apkg(
    db: tauri::State<'_, Mutex<Db>>,
    path: String,
    target_deck_id: Option<String>,
) -> Result<ImportSummary, String> {
    let parsed = anki::parse(&path)?;
    let media_dir = db.lock().map_err(|e| e.to_string())?.media_dir.clone();
    let media = anki::extract_media(&parsed, &media_dir)?;
    let mut summary = db
        .lock()
        .map_err(|e| e.to_string())?
        .import_batch(parsed.notes, target_deck_id)?;
    summary.media = media;
    Ok(summary)
}
