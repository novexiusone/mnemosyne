use crate::{error::ApiError, models::AuthenticatedDevice};
use sqlx::SqlitePool;

pub async fn password_hash(pool: &SqlitePool, user_id: &str) -> Result<String, ApiError> {
    Ok(
        sqlx::query_scalar("SELECT password_hash FROM users WHERE id = ?")
            .bind(user_id)
            .fetch_one(pool)
            .await?,
    )
}

pub async fn wrapped_content_key(
    pool: &SqlitePool,
    user_id: &str,
) -> Result<Option<String>, ApiError> {
    Ok(
        sqlx::query_scalar("SELECT wrapped_content_key FROM users WHERE id = ?")
            .bind(user_id)
            .fetch_one(pool)
            .await?,
    )
}

/// Returns false when the account already has a wrapped key.
pub async fn store_wrapped_content_key(
    pool: &SqlitePool,
    user_id: &str,
    wrapped_content_key: &str,
) -> Result<bool, ApiError> {
    let result = sqlx::query(
        "UPDATE users SET wrapped_content_key = ? WHERE id = ? AND wrapped_content_key IS NULL",
    )
    .bind(wrapped_content_key)
    .bind(user_id)
    .execute(pool)
    .await?;
    Ok(result.rows_affected() == 1)
}

pub async fn change_password(
    pool: &SqlitePool,
    device: &AuthenticatedDevice,
    password_hash: &str,
    wrapped_content_key: &str,
) -> Result<(), ApiError> {
    let mut transaction = pool.begin().await?;
    let now = chrono::Utc::now().timestamp_millis();
    sqlx::query("UPDATE users SET password_hash = ?, wrapped_content_key = ? WHERE id = ?")
        .bind(password_hash)
        .bind(wrapped_content_key)
        .bind(&device.user_id)
        .execute(&mut *transaction)
        .await?;
    for table in ["sessions", "session_families"] {
        sqlx::query(&format!(
            "UPDATE {table} SET revoked_at = COALESCE(revoked_at, ?) WHERE user_id = ? AND device_id != ?"
        ))
        .bind(now)
        .bind(&device.user_id)
        .bind(&device.device_id)
        .execute(&mut *transaction)
        .await?;
    }
    transaction.commit().await?;
    Ok(())
}

pub async fn delete_account(pool: &SqlitePool, user_id: &str) -> Result<(), ApiError> {
    let mut transaction = pool.begin().await?;
    for table in [
        "mutation_receipts",
        "sync_changes",
        "sync_state",
        "recovery_tokens",
        "sessions",
        "session_families",
        "devices",
    ] {
        sqlx::query(&format!("DELETE FROM {table} WHERE user_id = ?"))
            .bind(user_id)
            .execute(&mut *transaction)
            .await?;
    }
    sqlx::query("DELETE FROM users WHERE id = ?")
        .bind(user_id)
        .execute(&mut *transaction)
        .await?;
    transaction.commit().await?;
    Ok(())
}
