use super::result;
use crate::db::Db;
use crate::mcp::{self, Server};
use crate::models::McpConfig;
use std::sync::Mutex;
use tauri::{AppHandle, State};

#[tauri::command]
pub fn get_mcp_config(db: State<'_, Mutex<Db>>) -> Result<McpConfig, String> {
    result(db.lock().map_err(|e| e.to_string())?.mcp_config())
}

/// The server is applied first so a taken port is reported before anything is saved.
#[tauri::command]
pub async fn set_mcp_config(
    app: AppHandle,
    db: State<'_, Mutex<Db>>,
    server: State<'_, Server>,
    config: McpConfig,
) -> Result<McpConfig, String> {
    result(server.apply(&app, &config, mcp::token).await)?;
    result(
        db.lock()
            .map_err(|e| e.to_string())?
            .set_mcp_config(&config),
    )?;
    Ok(config)
}

#[tauri::command]
pub fn get_mcp_token() -> Result<String, String> {
    result(mcp::token())
}

/// Clients holding the old token lose access at once.
#[tauri::command]
pub async fn regenerate_mcp_token(
    app: AppHandle,
    db: State<'_, Mutex<Db>>,
    server: State<'_, Server>,
) -> Result<String, String> {
    let token = result(mcp::regenerate_token())?;
    let config = result(db.lock().map_err(|e| e.to_string())?.mcp_config())?;
    result(server.apply(&app, &config, mcp::token).await)?;
    Ok(token)
}
