//! An MCP server on loopback that lets a client manage the library while the
//! app runs. It goes through the same `Db` as the UI.

mod guard;
#[cfg(test)]
mod tests;
mod tools;

use crate::error::AppError;
use crate::models::McpConfig;
use crate::secrets;
use axum::{middleware, Router};
use rmcp::transport::streamable_http_server::session::local::LocalSessionManager;
use rmcp::transport::streamable_http_server::{StreamableHttpServerConfig, StreamableHttpService};
use std::net::Ipv4Addr;
use std::sync::Arc;
use tauri::async_runtime::JoinHandle;
use tauri::{AppHandle, Runtime};
use tokio::net::TcpListener;
use tokio::sync::Mutex;
use tokio_util::sync::CancellationToken;
use uuid::Uuid;

struct Running {
    stop: CancellationToken,
    task: JoinHandle<()>,
}

#[derive(Default)]
pub struct Server {
    running: Mutex<Option<Running>>,
}

impl Server {
    /// Makes the running server match `config`: stopped, or freshly started.
    /// `token` is only asked for when the server starts, so a disabled server never reads the keychain.
    pub async fn apply<R: Runtime>(
        &self,
        app: &AppHandle<R>,
        config: &McpConfig,
        token: impl FnOnce() -> Result<String, AppError>,
    ) -> Result<(), AppError> {
        let mut running = self.running.lock().await;
        if let Some(Running { stop, task }) = running.take() {
            stop.cancel();
            let _ = task.await;
        }
        if config.enabled {
            *running = Some(start(app, config, token()?).await?);
        }
        Ok(())
    }
}

async fn start<R: Runtime>(
    app: &AppHandle<R>,
    config: &McpConfig,
    token: String,
) -> Result<Running, AppError> {
    let token: Arc<str> = token.into();
    let listener = TcpListener::bind((Ipv4Addr::LOCALHOST, config.port))
        .await
        .map_err(|error| {
            AppError::Message(format!("Port {} ist nicht verfügbar: {error}", config.port))
        })?;
    let stop = CancellationToken::new();
    let (app, permissions) = (app.clone(), config.permissions.clone());
    let service = StreamableHttpService::new(
        move || Ok(tools::Library::new(app.clone(), &permissions)),
        Arc::new(LocalSessionManager::default()),
        StreamableHttpServerConfig::default().with_cancellation_token(stop.child_token()),
    );
    let router = Router::new()
        .nest_service("/mcp", service)
        .layer(middleware::from_fn_with_state(token, guard::require_token));
    let shutdown = stop.clone();
    let task = tauri::async_runtime::spawn(async move {
        let served = axum::serve(listener, router)
            .with_graceful_shutdown(async move { shutdown.cancelled().await })
            .await;
        if let Err(error) = served {
            eprintln!("The MCP server stopped: {error}");
        }
    });
    Ok(Running { stop, task })
}

/// The bearer token clients must send; created on first use.
pub fn token() -> Result<String, AppError> {
    if let Some(token) = secrets::get(secrets::MCP_TOKEN)? {
        return Ok(token);
    }
    regenerate_token()
}

pub fn regenerate_token() -> Result<String, AppError> {
    let token = format!("{}{}", Uuid::new_v4().simple(), Uuid::new_v4().simple());
    secrets::set(secrets::MCP_TOKEN, &token)?;
    Ok(token)
}
