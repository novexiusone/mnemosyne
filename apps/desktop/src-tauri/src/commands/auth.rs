use super::result;
use crate::db::Db;
use crate::{auth, sync::ai_config};
use std::sync::Mutex;

#[tauri::command]
pub async fn login(
    base_url: String,
    email: String,
    password: String,
    device_name: String,
) -> Result<auth::AuthStatus, String> {
    result(auth::login(&base_url, &email, &password, &device_name).await)
}

#[tauri::command]
pub async fn refresh_session(base_url: String) -> Result<Option<auth::AuthStatus>, String> {
    result(auth::refresh_if_needed(&base_url).await)
}

#[tauri::command]
pub fn auth_status() -> Result<Option<auth::AuthStatus>, String> {
    result(auth::status())
}

/// Signing out also forgets the account's content key on this device.
#[tauri::command]
pub async fn logout(db: tauri::State<'_, Mutex<Db>>, base_url: String) -> Result<(), String> {
    result(auth::logout(&base_url).await)?;
    result(ai_config::forget(&db))
}

#[tauri::command]
pub async fn register(
    base_url: String,
    email: String,
    password: String,
    device_name: String,
) -> Result<Option<auth::AuthStatus>, String> {
    result(auth::register(&base_url, &email, &password, &device_name).await)
}
