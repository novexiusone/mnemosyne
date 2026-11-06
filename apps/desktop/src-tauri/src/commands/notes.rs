use super::result;
use crate::db::Db;
use crate::models::{Deck, DeckInput, NoteInput, NoteView};
use std::sync::Mutex;

#[tauri::command]
pub fn list_notes(
    db: tauri::State<'_, Mutex<Db>>,
    deck_id: Option<String>,
    query: Option<String>,
) -> Result<Vec<NoteView>, String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .list_notes(deck_id, query),
    )
}

#[tauri::command]
pub fn create_note(db: tauri::State<'_, Mutex<Db>>, input: NoteInput) -> Result<NoteView, String> {
    result(db.lock().map_err(|e| e.to_string())?.create_note(input))
}

#[tauri::command]
pub fn create_notes(
    db: tauri::State<'_, Mutex<Db>>,
    inputs: Vec<NoteInput>,
) -> Result<usize, String> {
    result(db.lock().map_err(|e| e.to_string())?.create_notes(inputs))
}

#[tauri::command]
pub fn create_deck_with_notes(
    db: tauri::State<'_, Mutex<Db>>,
    deck: DeckInput,
    notes: Vec<NoteInput>,
) -> Result<Deck, String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .create_deck_with_notes(deck, notes),
    )
}

#[tauri::command]
pub fn update_note(
    db: tauri::State<'_, Mutex<Db>>,
    id: String,
    input: NoteInput,
) -> Result<NoteView, String> {
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .update_note(&id, input),
    )
}

#[tauri::command]
pub fn delete_note(db: tauri::State<'_, Mutex<Db>>, id: String) -> Result<(), String> {
    result(db.lock().map_err(|e| e.to_string())?.delete_note(&id))
}
