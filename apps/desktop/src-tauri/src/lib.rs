mod ai;
mod anki;
mod auth;
mod commands;
mod db;
mod error;
mod mcp;
mod media;
mod models;
mod notifications;
mod secrets;
mod sync;

use db::Db;
use std::sync::Mutex;
use tauri::Manager;

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_shell::init())
        .plugin(tauri_plugin_deep_link::init())
        .plugin(tauri_plugin_notification::init())
        .plugin(tauri_plugin_dialog::init())
        .setup(|app| {
            let data_dir = app.path().app_data_dir()?;
            std::fs::create_dir_all(&data_dir)?;
            let db = Db::new(data_dir.join("mnemosyne.db"), data_dir.join("media"))?;
            let config = db.mcp_config()?;
            app.manage(Mutex::new(db));
            app.manage(mcp::Server::default());
            let mcp_handle = app.handle().clone();
            tauri::async_runtime::spawn(async move {
                let server = mcp_handle.state::<mcp::Server>();
                if let Err(error) = server.apply(&mcp_handle, &config, mcp::token).await {
                    eprintln!("Failed to start the MCP server: {error}");
                }
            });
            notifications::install_delegate();
            let handle = app.handle().clone();
            tauri::async_runtime::spawn(async move {
                if let Err(error) = notifications::sync(&handle).await {
                    eprintln!("Failed to synchronize notifications: {error}");
                }
            });
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            commands::decks::list_decks,
            commands::decks::create_deck,
            commands::decks::update_deck,
            commands::decks::delete_deck,
            commands::decks::reorder_decks,
            commands::folders::list_folders,
            commands::folders::create_folder,
            commands::folders::update_folder,
            commands::folders::delete_folder,
            commands::folders::reorder_folders,
            commands::folders::move_folder,
            commands::notes::list_notes,
            commands::notes::create_note,
            commands::notes::create_notes,
            commands::notes::create_deck_with_notes,
            commands::notes::update_note,
            commands::notes::delete_note,
            commands::reviews::get_review_queue,
            commands::reviews::record_review,
            commands::reviews::get_dashboard,
            commands::reviews::get_score_inputs,
            commands::reviews::record_score,
            commands::settings::get_settings,
            commands::settings::update_settings,
            commands::settings::get_connection_mode,
            commands::settings::set_connection_mode,
            commands::settings::get_media_dir,
            commands::mcp::get_mcp_config,
            commands::mcp::set_mcp_config,
            commands::mcp::get_mcp_token,
            commands::mcp::regenerate_mcp_token,
            commands::media::import_media,
            commands::media::import_media_bytes,
            commands::notifications::sync_notifications,
            commands::notifications::send_test_notification,
            commands::transfer::export_csv,
            commands::transfer::inspect_apkg,
            commands::transfer::import_apkg,
            commands::ai::generate_cards,
            commands::ai::rewrite_card,
            commands::ai::set_ai_api_key,
            commands::ai::has_ai_api_key,
            commands::ai::clear_ai_api_key,
            commands::auth::login,
            commands::auth::register,
            commands::auth::refresh_session,
            commands::auth::auth_status,
            commands::auth::logout,
            commands::sync::sync_ai_config,
            commands::sync::sync_library,
        ])
        .run(tauri::generate_context!())
        .expect("Failed to start Mnemosyne");
}
