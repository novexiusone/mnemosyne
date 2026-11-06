use crate::{db::UserRow, error::ApiError};
use sqlx::{FromRow, SqlitePool};
use uuid::Uuid;

/// Returns `None` when the email is already registered.
pub async fn create_unverified_user(
    pool: &SqlitePool,
    email: &str,
    password_hash: &str,
) -> Result<Option<UserRow>, ApiError> {
    let now = chrono::Utc::now().timestamp_millis();
    let user = UserRow {
        id: Uuid::new_v4().to_string(),
        email: email.to_string(),
        password_hash: password_hash.to_string(),
        email_verified_at: None,
        created_at: now,
    };
    let mut transaction = pool.begin().await?;
    let result = sqlx::query("INSERT INTO users (id, email, password_hash, email_verified_at, created_at) VALUES (?, ?, ?, NULL, ?)")
        .bind(&user.id)
        .bind(&user.email)
        .bind(&user.password_hash)
        .bind(now)
        .execute(&mut *transaction)
        .await;
    if let Err(error) = result {
        if super::identity::is_unique_violation(&error) {
            return Ok(None);
        }
        return Err(error.into());
    }
    sqlx::query("INSERT INTO sync_state (user_id, last_sequence) VALUES (?, 0)")
        .bind(&user.id)
        .execute(&mut *transaction)
        .await?;
    transaction.commit().await?;
    Ok(Some(user))
}

pub async fn create_recovery_token(
    pool: &SqlitePool,
    user_id: &str,
    kind: &str,
    token_hash: &str,
    expires_at: i64,
) -> Result<(), ApiError> {
    let now = chrono::Utc::now().timestamp_millis();
    let mut transaction = pool.begin().await?;
    sqlx::query(
        "UPDATE recovery_tokens SET used_at = ? WHERE user_id = ? AND kind = ? AND used_at IS NULL",
    )
    .bind(now)
    .bind(user_id)
    .bind(kind)
    .execute(&mut *transaction)
    .await?;
    sqlx::query("INSERT INTO recovery_tokens (id, user_id, kind, token_hash, expires_at, created_at) VALUES (?, ?, ?, ?, ?, ?)")
        .bind(Uuid::new_v4().to_string())
        .bind(user_id)
        .bind(kind)
        .bind(token_hash)
        .bind(expires_at)
        .bind(now)
        .execute(&mut *transaction)
        .await?;
    transaction.commit().await?;
    Ok(())
}

pub async fn consume_email_verification(
    pool: &SqlitePool,
    token_hash: &str,
) -> Result<(), ApiError> {
    let mut transaction = pool.begin_with("BEGIN IMMEDIATE").await?;
    let token = usable_token(&mut transaction, token_hash, "email_verification").await?;
    let now = chrono::Utc::now().timestamp_millis();
    sqlx::query("UPDATE recovery_tokens SET used_at = ? WHERE id = ? AND used_at IS NULL")
        .bind(now)
        .bind(&token.id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query("UPDATE users SET email_verified_at = COALESCE(email_verified_at, ?) WHERE id = ?")
        .bind(now)
        .bind(&token.user_id)
        .execute(&mut *transaction)
        .await?;
    transaction.commit().await?;
    Ok(())
}

pub async fn consume_password_reset(
    pool: &SqlitePool,
    token_hash: &str,
    password_hash: &str,
) -> Result<(), ApiError> {
    let mut transaction = pool.begin_with("BEGIN IMMEDIATE").await?;
    let token = usable_token(&mut transaction, token_hash, "password_reset").await?;
    let now = chrono::Utc::now().timestamp_millis();
    sqlx::query("UPDATE recovery_tokens SET used_at = ? WHERE id = ? AND used_at IS NULL")
        .bind(now)
        .bind(&token.id)
        .execute(&mut *transaction)
        .await?;
    // The old wrapped key cannot be opened with the new password. A device that
    // still holds the content key wraps it again at its next login.
    sqlx::query("UPDATE users SET password_hash = ?, wrapped_content_key = NULL WHERE id = ?")
        .bind(password_hash)
        .bind(&token.user_id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query("UPDATE sessions SET revoked_at = COALESCE(revoked_at, ?) WHERE user_id = ?")
        .bind(now)
        .bind(&token.user_id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query(
        "UPDATE session_families SET revoked_at = COALESCE(revoked_at, ?) WHERE user_id = ?",
    )
    .bind(now)
    .bind(&token.user_id)
    .execute(&mut *transaction)
    .await?;
    transaction.commit().await?;
    Ok(())
}

async fn usable_token(
    transaction: &mut sqlx::Transaction<'_, sqlx::Sqlite>,
    token_hash: &str,
    kind: &str,
) -> Result<RecoveryTokenRow, ApiError> {
    let now = chrono::Utc::now().timestamp_millis();
    sqlx::query_as::<_, RecoveryTokenRow>("SELECT id, user_id FROM recovery_tokens WHERE token_hash = ? AND kind = ? AND used_at IS NULL AND expires_at > ?")
        .bind(token_hash)
        .bind(kind)
        .bind(now)
        .fetch_optional(&mut **transaction)
        .await?
        .ok_or_else(ApiError::unauthorized)
}

#[derive(FromRow)]
struct RecoveryTokenRow {
    id: String,
    user_id: String,
}
