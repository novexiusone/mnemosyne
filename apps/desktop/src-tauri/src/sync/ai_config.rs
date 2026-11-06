use super::client::{SyncChange, SyncClient};
use super::crypto::ContentKey;
use crate::db::{now, Db};
use crate::error::AppError;
use crate::{ai, auth};
use serde::{Deserialize, Serialize};
use std::sync::{Mutex, MutexGuard};

const ENTITY_TYPE: &str = "ai_config";
const ENTITY_ID: &str = "default";

#[derive(Debug, Serialize)]
#[serde(tag = "state", rename_all = "snake_case")]
pub enum AiSyncStatus {
    SignedOut,
    /// `applied` reports that another device's configuration was taken over.
    Synced {
        applied: bool,
    },
}

/// Base URL, model, own instructions and API key, encrypted as one record.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct AiConfig {
    id: String,
    base_url: String,
    model: String,
    prompt: String,
    api_key: Option<String>,
    updated_at: i64,
}

/// Downloads a newer configuration from another device and uploads local
/// changes; the most recently edited configuration wins.
pub async fn synchronize(db: &Mutex<Db>, base_url: &str) -> Result<AiSyncStatus, AppError> {
    let Some(client) = client(base_url).await? else {
        return Ok(AiSyncStatus::SignedOut);
    };
    let Some(key) = ContentKey::stored()? else {
        return Ok(AiSyncStatus::SignedOut);
    };
    let state = lock(db)?.ai_sync_state()?;
    let (cursor, remote) = pull_latest(&client, state.cursor.clone()).await?;
    let mut version = state.version;
    let mut upload = state.changed_at;
    let mut applied = false;
    if let Some(change) = remote.filter(|change| change.version > state.version) {
        let config: AiConfig = serde_json::from_value(key.decrypt(&change)?)?;
        version = change.version;
        if upload.is_none_or(|changed_at| changed_at <= config.updated_at) {
            apply(&*lock(db)?, &config)?;
            upload = None;
            applied = true;
        }
    } else if version == 0 && upload.is_none() {
        upload = Some(now());
    }
    if let Some(changed_at) = upload {
        let config = local_config(&*lock(db)?, changed_at)?;
        version = push(&client, &key, &config, version).await?;
    }
    lock(db)?.finish_ai_sync(cursor.as_deref(), version, state.changed_at)?;
    Ok(AiSyncStatus::Synced { applied })
}

/// Removes the account's key and sync progress; local AI settings stay.
pub fn forget(db: &Mutex<Db>) -> Result<(), AppError> {
    ContentKey::forget()?;
    let db = lock(db)?;
    db.reset_library_sync()?;
    db.reset_ai_sync()
}

async fn client(base_url: &str) -> Result<Option<SyncClient>, AppError> {
    Ok(auth::access_token(base_url)
        .await?
        .map(|token| SyncClient::new(base_url, token)))
}

/// Pulls every page after `cursor` and keeps the newest AI configuration.
async fn pull_latest(
    client: &SyncClient,
    mut cursor: Option<String>,
) -> Result<(Option<String>, Option<SyncChange>), AppError> {
    let mut latest: Option<SyncChange> = None;
    loop {
        let page = client.pull(cursor.as_deref()).await?;
        for change in page.changes {
            if change.entity_type == ENTITY_TYPE
                && change.entity_id == ENTITY_ID
                && latest
                    .as_ref()
                    .is_none_or(|known| change.version > known.version)
            {
                latest = Some(change);
            }
        }
        let advanced = cursor.as_deref() != Some(page.next_cursor.as_str());
        cursor = Some(page.next_cursor);
        if !page.has_more || !advanced {
            return Ok((cursor, latest));
        }
    }
}

/// Uploads `config`; a concurrent upload from another device is overwritten
/// because this edit is newer than everything pulled before.
async fn push(
    client: &SyncClient,
    key: &ContentKey,
    config: &AiConfig,
    base_version: i64,
) -> Result<i64, AppError> {
    let payload = serde_json::to_value(config)?;
    let mut base_version = base_version;
    for _ in 0..2 {
        let result = client
            .push(key.encrypt(ENTITY_TYPE, ENTITY_ID, base_version, &payload)?)
            .await?;
        match (result.status.as_str(), result.change, result.current) {
            ("applied", Some(change), _) => return Ok(change.version),
            ("conflict", _, Some(current)) => base_version = current.version,
            _ => break,
        }
    }
    Err(AppError::Message(
        "Die KI-Einstellungen konnten nicht synchronisiert werden.".into(),
    ))
}

fn local_config(db: &Db, updated_at: i64) -> Result<AiConfig, AppError> {
    let settings = db.settings()?;
    Ok(AiConfig {
        id: ENTITY_ID.into(),
        base_url: settings.ai_base_url,
        model: settings.ai_model,
        prompt: settings.ai_prompt,
        api_key: ai::api_key()?,
        updated_at,
    })
}

fn apply(db: &Db, config: &AiConfig) -> Result<(), AppError> {
    db.apply_ai_config(&config.base_url, &config.model, &config.prompt)?;
    match &config.api_key {
        Some(api_key) => ai::set_api_key(api_key),
        None => ai::clear_api_key(),
    }
}

fn lock(db: &Mutex<Db>) -> Result<MutexGuard<'_, Db>, AppError> {
    db.lock()
        .map_err(|error| AppError::Message(error.to_string()))
}
