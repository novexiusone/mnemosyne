use crate::{
    error::ApiError,
    models::{
        AuthenticatedDevice, PushInput, PushResponse, PushResult, SyncChange, SyncChangeInput,
    },
};
use axum::http::StatusCode;
use sqlx::{FromRow, Sqlite, SqlitePool, Transaction};

pub async fn push_changes(
    pool: &SqlitePool,
    device: &AuthenticatedDevice,
    key: &str,
    request_hash: &str,
    input: &PushInput,
) -> Result<PushResponse, ApiError> {
    let mut transaction = pool.begin_with("BEGIN IMMEDIATE").await?;
    let receipt = sqlx::query_as::<_, ReceiptRow>("SELECT request_hash, state, response_json FROM mutation_receipts WHERE user_id = ? AND device_id = ? AND idempotency_key = ?")
        .bind(&device.user_id)
        .bind(&device.device_id)
        .bind(key)
        .fetch_optional(&mut *transaction)
        .await?;
    if let Some(receipt) = receipt {
        if receipt.request_hash != request_hash {
            return Err(ApiError::new(
                StatusCode::CONFLICT,
                "IDEMPOTENCY_KEY_REUSED",
                "Idempotency key was reused with a different payload",
            ));
        }
        if receipt.state == "completed" {
            let response = serde_json::from_str(&receipt.response_json.unwrap_or_default())
                .map_err(ApiError::internal)?;
            return Ok(response);
        }
        return Err(ApiError::new(
            StatusCode::CONFLICT,
            "MUTATION_IN_PROGRESS",
            "An identical mutation is still in progress",
        ));
    }
    sqlx::query("INSERT INTO mutation_receipts (user_id, device_id, idempotency_key, request_hash, state, created_at) VALUES (?, ?, ?, ?, 'in_progress', ?)")
        .bind(&device.user_id)
        .bind(&device.device_id)
        .bind(key)
        .bind(request_hash)
        .bind(chrono::Utc::now().timestamp_millis())
        .execute(&mut *transaction)
        .await?;

    let mut results = Vec::with_capacity(input.changes.len());
    for change in &input.changes {
        let current = current_change(
            &mut transaction,
            &device.user_id,
            &change.entity_type,
            &change.entity_id,
        )
        .await?;
        let result = match current {
            Some(current) if current.version != change.base_version => {
                if change.entity_type == "review_log"
                    && change.base_version == 0
                    && same_envelope(&current, change)
                {
                    PushResult::applied(current)
                } else {
                    PushResult::conflict(change, Some(current))
                }
            }
            Some(current) if change.entity_type == "review_log" => {
                PushResult::conflict(change, Some(current))
            }
            None if change.base_version != 0 => PushResult::conflict(change, None),
            current => {
                let next_version = current.as_ref().map_or(1, |current| current.version + 1);
                let sequence = next_sequence(&mut transaction, &device.user_id).await?;
                let updated = write_change(
                    &mut transaction,
                    &device.user_id,
                    change,
                    next_version,
                    sequence,
                )
                .await?;
                PushResult::applied(updated)
            }
        };
        results.push(result);
    }
    let response = PushResponse { results };
    let response_json = serde_json::to_string(&response).map_err(ApiError::internal)?;
    sqlx::query("UPDATE mutation_receipts SET state = 'completed', response_json = ? WHERE user_id = ? AND device_id = ? AND idempotency_key = ?")
        .bind(response_json)
        .bind(&device.user_id)
        .bind(&device.device_id)
        .bind(key)
        .execute(&mut *transaction)
        .await?;
    transaction.commit().await?;
    Ok(response)
}

async fn current_change(
    transaction: &mut Transaction<'_, Sqlite>,
    user_id: &str,
    entity_type: &str,
    entity_id: &str,
) -> Result<Option<SyncChange>, ApiError> {
    let row = sqlx::query_as::<_, SyncChangeRow>("SELECT entity_type, entity_id, version, sequence, algorithm, ciphertext, nonce, key_version, schema_version, deleted, updated_at FROM sync_changes WHERE user_id = ? AND entity_type = ? AND entity_id = ?")
        .bind(user_id)
        .bind(entity_type)
        .bind(entity_id)
        .fetch_optional(&mut **transaction)
        .await?;
    Ok(row.map(Into::into))
}

async fn next_sequence(
    transaction: &mut Transaction<'_, Sqlite>,
    user_id: &str,
) -> Result<i64, ApiError> {
    let sequence = sqlx::query_scalar("UPDATE sync_state SET last_sequence = last_sequence + 1 WHERE user_id = ? RETURNING last_sequence")
        .bind(user_id)
        .fetch_one(&mut **transaction)
        .await?;
    Ok(sequence)
}

async fn write_change(
    transaction: &mut Transaction<'_, Sqlite>,
    user_id: &str,
    change: &SyncChangeInput,
    version: i64,
    sequence: i64,
) -> Result<SyncChange, ApiError> {
    let now = chrono::Utc::now().timestamp_millis();
    sqlx::query("INSERT INTO sync_changes (user_id, entity_type, entity_id, version, sequence, algorithm, ciphertext, nonce, key_version, schema_version, deleted, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(user_id, entity_type, entity_id) DO UPDATE SET version = excluded.version, sequence = excluded.sequence, algorithm = excluded.algorithm, ciphertext = excluded.ciphertext, nonce = excluded.nonce, key_version = excluded.key_version, schema_version = excluded.schema_version, deleted = excluded.deleted, updated_at = excluded.updated_at")
        .bind(user_id)
        .bind(&change.entity_type)
        .bind(&change.entity_id)
        .bind(version)
        .bind(sequence)
        .bind(&change.algorithm)
        .bind(&change.ciphertext)
        .bind(&change.nonce)
        .bind(change.key_version)
        .bind(change.schema_version)
        .bind(change.deleted)
        .bind(now)
        .execute(&mut **transaction)
        .await?;
    Ok(SyncChange {
        entity_type: change.entity_type.clone(),
        entity_id: change.entity_id.clone(),
        version,
        sequence,
        algorithm: change.algorithm.clone(),
        ciphertext: change.ciphertext.clone(),
        nonce: change.nonce.clone(),
        key_version: change.key_version,
        schema_version: change.schema_version,
        deleted: change.deleted,
        updated_at: now,
    })
}

fn same_envelope(current: &SyncChange, input: &SyncChangeInput) -> bool {
    current.algorithm == input.algorithm
        && current.ciphertext == input.ciphertext
        && current.nonce == input.nonce
        && current.key_version == input.key_version
        && current.schema_version == input.schema_version
        && current.deleted == input.deleted
}

pub async fn pull_changes(
    pool: &SqlitePool,
    user_id: &str,
    sequence: i64,
    limit: u32,
) -> Result<Vec<SyncChange>, ApiError> {
    let rows = sqlx::query_as::<_, SyncChangeRow>("SELECT entity_type, entity_id, version, sequence, algorithm, ciphertext, nonce, key_version, schema_version, deleted, updated_at FROM sync_changes WHERE user_id = ? AND sequence > ? ORDER BY sequence ASC LIMIT ?")
        .bind(user_id)
        .bind(sequence)
        .bind(i64::from(limit) + 1)
        .fetch_all(pool)
        .await?;
    Ok(rows.into_iter().map(Into::into).collect())
}

pub async fn latest_sequence(pool: &SqlitePool, user_id: &str) -> Result<i64, ApiError> {
    let sequence = sqlx::query_scalar("SELECT last_sequence FROM sync_state WHERE user_id = ?")
        .bind(user_id)
        .fetch_one(pool)
        .await?;
    Ok(sequence)
}

#[derive(FromRow)]
struct ReceiptRow {
    request_hash: String,
    state: String,
    response_json: Option<String>,
}

#[derive(FromRow)]
struct SyncChangeRow {
    entity_type: String,
    entity_id: String,
    version: i64,
    sequence: i64,
    algorithm: String,
    ciphertext: String,
    nonce: String,
    key_version: i64,
    schema_version: i64,
    deleted: bool,
    updated_at: i64,
}

impl From<SyncChangeRow> for SyncChange {
    fn from(row: SyncChangeRow) -> Self {
        Self {
            entity_type: row.entity_type,
            entity_id: row.entity_id,
            version: row.version,
            sequence: row.sequence,
            algorithm: row.algorithm,
            ciphertext: row.ciphertext,
            nonce: row.nonce,
            key_version: row.key_version,
            schema_version: row.schema_version,
            deleted: row.deleted,
            updated_at: row.updated_at,
        }
    }
}

impl PushResult {
    fn applied(change: SyncChange) -> Self {
        Self {
            entity_id: change.entity_id.clone(),
            entity_type: change.entity_type.clone(),
            status: crate::models::PushStatus::Applied,
            change: Some(change),
            current: None,
        }
    }

    fn conflict(input: &SyncChangeInput, current: Option<SyncChange>) -> Self {
        Self {
            entity_id: input.entity_id.clone(),
            entity_type: input.entity_type.clone(),
            status: crate::models::PushStatus::Conflict,
            change: None,
            current,
        }
    }
}
