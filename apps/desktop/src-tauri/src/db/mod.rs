mod ai_sync;
mod decks;
mod folders;
mod library_sync;
mod mcp;
mod migrations;
mod notes;
mod notifications;
mod reviews;
mod score;
mod settings;
mod shared;
mod stats;
mod transfer;

use crate::error::AppError;
use rusqlite::Connection;
use std::path::PathBuf;
use std::time::Duration;

pub use library_sync::{is_library_entity, PendingRecord, RemoteRecord};
#[cfg(test)]
pub use mcp::DEFAULT_PERMISSIONS;
pub use shared::{cloze_indices, new_scheduling, now};

pub struct Db {
    pub(crate) conn: Connection,
    pub media_dir: PathBuf,
}

impl Db {
    pub fn new(path: PathBuf, media_dir: PathBuf) -> Result<Self, AppError> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        std::fs::create_dir_all(&media_dir)?;
        let conn = Connection::open(path)?;
        conn.busy_timeout(Duration::from_secs(5))?;
        conn.pragma_update(None, "foreign_keys", "ON")?;
        migrations::migrate(&conn)?;
        Ok(Self { conn, media_dir })
    }
}
