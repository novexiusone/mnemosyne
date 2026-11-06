//! Syncs decks, folders, notes, cards and review logs with the Sync API, in the
//! same encrypted format as the mobile app.

use super::client::{SyncChange, SyncClient};
use super::crypto::ContentKey;
use crate::auth;
use crate::db::{is_library_entity, Db, PendingRecord, RemoteRecord};
use crate::error::AppError;
use serde::Serialize;
use serde_json::json;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, MutexGuard};

const BATCH_SIZE: usize = 100;
/// A conflict is settled by pulling again; another device may keep it busy a little.
const MAX_ROUNDS: usize = 3;

static RUNNING: AtomicBool = AtomicBool::new(false);

#[derive(Debug, Serialize)]
#[serde(tag = "state", rename_all = "snake_case")]
pub enum LibrarySyncStatus {
    SignedOut,
    /// Another run is still in progress.
    Busy,
    Synced {
        pulled: usize,
        pushed: usize,
    },
}

struct RunGuard;

impl Drop for RunGuard {
    fn drop(&mut self) {
        RUNNING.store(false, Ordering::SeqCst);
    }
}

pub async fn synchronize(db: &Mutex<Db>, base_url: &str) -> Result<LibrarySyncStatus, AppError> {
    if RUNNING.swap(true, Ordering::SeqCst) {
        return Ok(LibrarySyncStatus::Busy);
    }
    let _guard = RunGuard;
    let Some(token) = auth::access_token(base_url).await? else {
        return Ok(LibrarySyncStatus::SignedOut);
    };
    let Some(key) = ContentKey::stored()? else {
        return Ok(LibrarySyncStatus::SignedOut);
    };
    let client = SyncClient::new(base_url, token);
    let (mut pulled, mut pushed) = (0, 0);
    for _ in 0..MAX_ROUNDS {
        pulled += pull(db, &client, &key).await?;
        let (accepted, conflicts) = push(db, &client, &key).await?;
        pushed += accepted;
        if conflicts == 0 {
            break;
        }
    }
    Ok(LibrarySyncStatus::Synced { pulled, pushed })
}

/// Collects every page before applying anything: the server orders records by
/// their latest edit, so a child can come pages before its edited parent.
async fn pull(db: &Mutex<Db>, client: &SyncClient, key: &ContentKey) -> Result<usize, AppError> {
    let start = lock(db)?.library_sync_cursor()?;
    let mut cursor = start.clone();
    let mut records = Vec::new();
    loop {
        let page = client.pull(cursor.as_deref()).await?;
        for change in &page.changes {
            if is_library_entity(&change.entity_type) {
                records.push(decrypt(key, change)?);
            }
        }
        let advanced = cursor.as_deref() != Some(page.next_cursor.as_str());
        cursor = Some(page.next_cursor);
        if !page.has_more || !advanced {
            break;
        }
    }
    match cursor {
        Some(cursor) if Some(&cursor) != start.as_ref() => {
            lock(db)?.apply_remote_records(records, &cursor)
        }
        _ => Ok(0),
    }
}

fn decrypt(key: &ContentKey, change: &SyncChange) -> Result<RemoteRecord, AppError> {
    Ok(RemoteRecord {
        entity_type: change.entity_type.clone(),
        entity_id: change.entity_id.clone(),
        version: change.version,
        deleted: change.deleted,
        payload: key.decrypt(change)?,
    })
}

/// Uploads local changes and returns how many were accepted and rejected.
async fn push(
    db: &Mutex<Db>,
    client: &SyncClient,
    key: &ContentKey,
) -> Result<(usize, usize), AppError> {
    let pending = lock(db)?.pending_records()?;
    let (mut accepted, mut conflicts) = (0, 0);
    for batch in pending.chunks(BATCH_SIZE) {
        let changes = batch
            .iter()
            .map(|record| encrypt(key, record))
            .collect::<Result<Vec<_>, _>>()?;
        let results = client.push_batch(changes).await?;
        let db = lock(db)?;
        for result in results {
            let record = batch.iter().find(|record| {
                record.entity_id == result.entity_id && record.entity_type == result.entity_type
            });
            match (record, result.status.as_str(), result.change) {
                (Some(record), "applied", Some(change)) => {
                    db.record_synced(record, change.version)?;
                    accepted += 1;
                }
                _ => conflicts += 1,
            }
        }
    }
    Ok((accepted, conflicts))
}

fn encrypt(
    key: &ContentKey,
    record: &PendingRecord,
) -> Result<super::client::SyncChangeInput, AppError> {
    // A tombstone carries only its identity, so deleted content leaves the server.
    let payload = if record.deleted {
        json!({ "id": record.entity_id })
    } else {
        record.payload.clone()
    };
    key.encrypt_record(
        &record.entity_type,
        &record.entity_id,
        record.base_version,
        &payload,
        record.deleted,
    )
}

fn lock(db: &Mutex<Db>) -> Result<MutexGuard<'_, Db>, AppError> {
    db.lock()
        .map_err(|error| AppError::Message(error.to_string()))
}
