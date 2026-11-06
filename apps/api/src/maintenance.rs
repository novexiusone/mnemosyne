use crate::db;
use sqlx::SqlitePool;
use std::time::Duration;

const INTERVAL: Duration = Duration::from_secs(60 * 60);
/// Offline clients retry a push with the same idempotency key; a month covers
/// long offline periods without keeping receipts forever.
const RECEIPT_RETENTION_MS: i64 = 30 * 24 * 60 * 60 * 1000;

/// Purges expired authentication and sync bookkeeping once an hour.
pub fn spawn(pool: SqlitePool) {
    tokio::spawn(async move {
        let mut interval = tokio::time::interval(INTERVAL);
        loop {
            interval.tick().await;
            let now = chrono::Utc::now().timestamp_millis();
            match db::purge_expired(&pool, now, RECEIPT_RETENTION_MS).await {
                Ok(deleted) => tracing::info!(deleted, "purged expired rows"),
                Err(error) => tracing::warn!(error = %error, "purging expired rows failed"),
            }
        }
    });
}
