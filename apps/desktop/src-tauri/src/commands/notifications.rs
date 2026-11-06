use super::result;
use crate::notifications;
use tauri::AppHandle;

#[tauri::command]
pub async fn sync_notifications(app: AppHandle) -> Result<(), String> {
    result(notifications::sync(&app).await)
}

#[tauri::command]
pub async fn send_test_notification(app: AppHandle) -> Result<(), String> {
    result(notifications::send_test(&app).await)
}
