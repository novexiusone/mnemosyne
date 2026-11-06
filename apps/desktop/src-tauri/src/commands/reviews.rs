use super::result;
use crate::db::Db;
use crate::models::{CardView, Dashboard, SchedulingState, ScoreInputs};
use std::sync::Mutex;

#[tauri::command]
pub fn get_review_queue(
    db: tauri::State<'_, Mutex<Db>>,
    deck_id: Option<String>,
) -> Result<Vec<CardView>, String> {
    result(db.lock().map_err(|e| e.to_string())?.review_queue(deck_id))
}

#[tauri::command]
#[allow(clippy::too_many_arguments)]
pub fn record_review(
    db: tauri::State<'_, Mutex<Db>>,
    card_id: String,
    rating: i64,
    review_duration_ms: i64,
    previous: SchedulingState,
    next: SchedulingState,
    reviewed_at: i64,
) -> Result<CardView, String> {
    result(db.lock().map_err(|e| e.to_string())?.record_review(
        &card_id,
        rating,
        review_duration_ms,
        previous,
        next,
        reviewed_at,
    ))
}

#[tauri::command]
pub fn get_dashboard(db: tauri::State<'_, Mutex<Db>>) -> Result<Dashboard, String> {
    result(db.lock().map_err(|e| e.to_string())?.dashboard())
}

#[tauri::command]
pub fn get_score_inputs(db: tauri::State<'_, Mutex<Db>>) -> Result<ScoreInputs, String> {
    result(db.lock().map_err(|e| e.to_string())?.score_inputs())
}

#[tauri::command]
pub fn record_score(db: tauri::State<'_, Mutex<Db>>, value: i64) -> Result<Option<i64>, String> {
    result(db.lock().map_err(|e| e.to_string())?.record_score(value))
}
