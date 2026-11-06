use crate::{
    config::Config,
    db,
    error::ApiError,
    models::{AuthenticatedDevice, PushInput, PushResponse, SyncChangeInput},
};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
use sha2::{Digest, Sha256};
use sqlx::SqlitePool;

pub async fn push(
    pool: &SqlitePool,
    config: &Config,
    device: AuthenticatedDevice,
    idempotency_key: &str,
    input: PushInput,
) -> Result<PushResponse, ApiError> {
    if idempotency_key.is_empty()
        || idempotency_key.len() > 128
        || !idempotency_key
            .chars()
            .all(|character| character.is_ascii_graphic())
    {
        return Err(ApiError::validation(
            "Idempotency-Key must contain between 1 and 128 visible ASCII characters",
        ));
    }
    if input.changes.is_empty() || input.changes.len() > config.sync_max_batch_size {
        return Err(ApiError::validation(
            "Sync batch size is outside the configured limit",
        ));
    }
    for change in &input.changes {
        validate_change(config, change)?;
    }
    let canonical = serde_json::to_vec(&input).map_err(ApiError::internal)?;
    let request_hash = hex::encode(Sha256::digest(canonical));
    db::push_changes(pool, &device, idempotency_key, &request_hash, &input).await
}

fn validate_change(config: &Config, change: &SyncChangeInput) -> Result<(), ApiError> {
    if change.entity_id.is_empty()
        || change.entity_id.len() > 128
        || change.entity_id.chars().any(char::is_control)
    {
        return Err(ApiError::validation("Entity id is invalid"));
    }
    if !matches!(
        change.entity_type.as_str(),
        "deck_folder" | "deck" | "note" | "card" | "review_log" | "setting" | "ai_config"
    ) {
        return Err(ApiError::validation("Entity type is not supported"));
    }
    if change.algorithm != "XChaCha20-Poly1305"
        || change.key_version < 1
        || change.schema_version < 1
        || change.base_version < 0
    {
        return Err(ApiError::validation(
            "Encryption envelope or version is invalid",
        ));
    }
    let nonce = URL_SAFE_NO_PAD
        .decode(&change.nonce)
        .map_err(|_| ApiError::validation("Nonce must be unpadded base64url"))?;
    if nonce.len() != 24 {
        return Err(ApiError::validation(
            "XChaCha20-Poly1305 nonce must contain 24 bytes",
        ));
    }
    let ciphertext = URL_SAFE_NO_PAD
        .decode(&change.ciphertext)
        .map_err(|_| ApiError::validation("Ciphertext must be unpadded base64url"))?;
    if ciphertext.is_empty() || ciphertext.len() > config.sync_max_ciphertext_bytes {
        return Err(ApiError::validation(
            "Ciphertext size is outside the configured limit",
        ));
    }
    Ok(())
}

pub async fn pull(
    pool: &SqlitePool,
    config: &Config,
    device: AuthenticatedDevice,
    input: crate::models::PullInput,
) -> Result<crate::models::PullResponse, ApiError> {
    let sequence = decode_cursor(input.cursor.as_deref(), &device.user_id)?;
    let limit = input.limit.unwrap_or(config.sync_default_pull_limit);
    if limit == 0 || limit > config.sync_max_pull_limit {
        return Err(ApiError::validation(
            "Pull limit is outside the configured limit",
        ));
    }
    let mut changes = db::pull_changes(pool, &device.user_id, sequence, limit).await?;
    let has_more = changes.len() > limit as usize;
    if has_more {
        changes.pop();
    }
    let next_sequence = changes.last().map_or(sequence, |change| change.sequence);
    Ok(crate::models::PullResponse {
        changes,
        next_cursor: encode_cursor(&device.user_id, next_sequence)?,
        has_more,
    })
}

pub async fn status(
    pool: &SqlitePool,
    config: &Config,
    device: AuthenticatedDevice,
) -> Result<crate::models::SyncStatusResponse, ApiError> {
    Ok(crate::models::SyncStatusResponse {
        latest_sequence: db::latest_sequence(pool, &device.user_id).await?,
        limits: crate::models::SyncLimitsResponse {
            max_batch_size: config.sync_max_batch_size,
            max_ciphertext_bytes: config.sync_max_ciphertext_bytes,
            default_pull_limit: config.sync_default_pull_limit,
            max_pull_limit: config.sync_max_pull_limit,
        },
    })
}

#[derive(serde::Deserialize, serde::Serialize)]
#[serde(rename_all = "camelCase")]
struct Cursor {
    user_id: String,
    sequence: i64,
}

fn encode_cursor(user_id: &str, sequence: i64) -> Result<String, ApiError> {
    let payload = serde_json::to_vec(&Cursor {
        user_id: user_id.into(),
        sequence,
    })
    .map_err(ApiError::internal)?;
    Ok(URL_SAFE_NO_PAD.encode(payload))
}

fn decode_cursor(cursor: Option<&str>, user_id: &str) -> Result<i64, ApiError> {
    let Some(cursor) = cursor else { return Ok(0) };
    let invalid = || {
        ApiError::new(
            axum::http::StatusCode::BAD_REQUEST,
            "INVALID_CURSOR",
            "Sync cursor is invalid",
        )
    };
    let bytes = URL_SAFE_NO_PAD.decode(cursor).map_err(|_| invalid())?;
    let cursor: Cursor = serde_json::from_slice(&bytes).map_err(|_| invalid())?;
    if cursor.user_id != user_id || cursor.sequence < 0 {
        return Err(invalid());
    }
    Ok(cursor.sequence)
}
