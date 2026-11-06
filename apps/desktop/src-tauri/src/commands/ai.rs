use super::result;
use crate::{ai, db::Db, error::AppError, models::Settings};
use std::sync::Mutex;

#[tauri::command]
pub async fn generate_cards(
    db: tauri::State<'_, Mutex<Db>>,
    request: ai::GenerationRequest,
) -> Result<ai::Generation, String> {
    let settings: Settings = db.lock().map_err(|e| e.to_string())?.settings()?;
    result(ai::generate(settings, request).await)
}

#[tauri::command]
pub async fn rewrite_card(
    db: tauri::State<'_, Mutex<Db>>,
    text: String,
    draft: ai::AiDraft,
) -> Result<ai::AiDraft, String> {
    let settings: Settings = db.lock().map_err(|e| e.to_string())?.settings()?;
    result(ai::rewrite(settings, text, draft).await)
}

#[tauri::command]
pub fn set_ai_api_key(db: tauri::State<'_, Mutex<Db>>, api_key: String) -> Result<(), String> {
    result(ai::set_api_key(&api_key).and_then(|()| mark_changed(&db)))
}

#[tauri::command]
pub fn has_ai_api_key() -> Result<bool, String> {
    result(ai::api_key().map(|api_key| api_key.is_some()))
}

#[tauri::command]
pub fn clear_ai_api_key(db: tauri::State<'_, Mutex<Db>>) -> Result<(), String> {
    result(ai::clear_api_key().and_then(|()| mark_changed(&db)))
}

fn mark_changed(db: &Mutex<Db>) -> Result<(), AppError> {
    db.lock()
        .map_err(|error| AppError::Message(error.to_string()))?
        .mark_ai_config_changed()
}
