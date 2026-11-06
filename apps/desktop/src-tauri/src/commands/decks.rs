use super::result;
use crate::db::Db;
use crate::models::{Deck, DeckInput};
use std::sync::Mutex;

#[tauri::command]
pub fn list_decks(db: tauri::State<'_, Mutex<Db>>) -> Result<Vec<Deck>, String> {
    result(db.lock().map_err(|e| e.to_string())?.list_decks())
}

#[tauri::command]
pub fn create_deck(db: tauri::State<'_, Mutex<Db>>, input: DeckInput) -> Result<Deck, String> {
    result(db.lock().map_err(|e| e.to_string())?.create_deck(input))
}

#[tauri::command]
pub fn update_deck(
    db: tauri::State<'_, Mutex<Db>>,
    id: String,
    input: DeckInput,
) -> Result<Deck, String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .update_deck(&id, input),
    )
}

#[tauri::command]
pub fn delete_deck(db: tauri::State<'_, Mutex<Db>>, id: String) -> Result<(), String> {
    result(db.lock().map_err(|e| e.to_string())?.delete_deck(&id))
}

#[tauri::command]
pub fn reorder_decks(
    db: tauri::State<'_, Mutex<Db>>,
    folder_id: Option<String>,
    ids: Vec<String>,
) -> Result<(), String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .reorder_decks(folder_id, ids),
    )
}
