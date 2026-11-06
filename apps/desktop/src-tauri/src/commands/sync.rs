use super::result;
use crate::db::Db;
use crate::sync::ai_config::{self, AiSyncStatus};
use crate::sync::library::{self, LibrarySyncStatus};
use std::sync::Mutex;

#[tauri::command]
pub async fn sync_ai_config(
    db: tauri::State<'_, Mutex<Db>>,
    base_url: String,
) -> Result<AiSyncStatus, String> {
    result(ai_config::synchronize(&db, &base_url).await)
}

#[tauri::command]
pub async fn sync_library(
    db: tauri::State<'_, Mutex<Db>>,
    base_url: String,
) -> Result<LibrarySyncStatus, String> {
    result(library::synchronize(&db, &base_url).await)
}
