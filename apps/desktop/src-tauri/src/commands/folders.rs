use super::result;
use crate::db::Db;
use crate::models::{DeckFolder, DeckFolderInput};
use std::sync::Mutex;

#[tauri::command]
pub fn list_folders(db: tauri::State<'_, Mutex<Db>>) -> Result<Vec<DeckFolder>, String> {
    result(db.lock().map_err(|e| e.to_string())?.list_folders())
}

#[tauri::command]
pub fn create_folder(
    db: tauri::State<'_, Mutex<Db>>,
    input: DeckFolderInput,
) -> Result<DeckFolder, String> {
    result(db.lock().map_err(|e| e.to_string())?.create_folder(input))
}

#[tauri::command]
pub fn update_folder(
    db: tauri::State<'_, Mutex<Db>>,
    id: String,
    input: DeckFolderInput,
) -> Result<DeckFolder, String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .update_folder(&id, input),
    )
}

#[tauri::command]
pub fn delete_folder(db: tauri::State<'_, Mutex<Db>>, id: String) -> Result<(), String> {
    result(db.lock().map_err(|e| e.to_string())?.delete_folder(&id))
}

#[tauri::command]
pub fn reorder_folders(db: tauri::State<'_, Mutex<Db>>, ids: Vec<String>) -> Result<(), String> {
    result(db.lock().map_err(|e| e.to_string())?.reorder_folders(ids))
}

#[tauri::command]
pub fn move_folder(
    db: tauri::State<'_, Mutex<Db>>,
    id: String,
    parent_id: Option<String>,
) -> Result<DeckFolder, String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .move_folder(&id, parent_id),
    )
}
