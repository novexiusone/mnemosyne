use super::result;
use crate::db::Db;
use crate::models::Settings;
use std::sync::Mutex;

#[tauri::command]
pub fn get_settings(db: tauri::State<'_, Mutex<Db>>) -> Result<Settings, String> {
    result(db.lock().map_err(|e| e.to_string())?.settings())
}

#[tauri::command]
pub fn update_settings(
    db: tauri::State<'_, Mutex<Db>>,
    settings: Settings,
) -> Result<Settings, String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .update_settings(settings),
    )
}

#[tauri::command]
pub fn get_connection_mode(db: tauri::State<'_, Mutex<Db>>) -> Result<Option<String>, String> {
    result(db.lock().map_err(|e| e.to_string())?.connection_mode())
}

#[tauri::command]
pub fn set_connection_mode(
    db: tauri::State<'_, Mutex<Db>>,
    mode: Option<String>,
) -> Result<(), String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .set_connection_mode(mode.as_deref()),
    )
}

#[tauri::command]
pub fn get_media_dir(db: tauri::State<'_, Mutex<Db>>) -> Result<String, String> {
    Ok(db
        .lock()
        .map_err(|e| e.to_string())?
        .media_dir
        .to_string_lossy()
        .into_owned())
}
