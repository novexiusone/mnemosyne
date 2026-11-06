use crate::{
    auth::AuthTokens,
    error::ApiError,
    models::{AuthenticatedDevice, DeviceResponse, SessionResponse, UserResponse},
};
use axum::http::StatusCode;
use sqlx::{FromRow, Sqlite, SqlitePool, Transaction};
use uuid::Uuid;

#[derive(FromRow)]
pub struct UserRow {
    pub id: String,
    pub email: String,
    pub password_hash: String,
    pub email_verified_at: Option<i64>,
    pub created_at: i64,
}

impl UserRow {
    fn response(&self) -> UserResponse {
        UserResponse {
            id: self.id.clone(),
            email: self.email.clone(),
            email_verified: self.email_verified_at.is_some(),
        }
    }
}

pub async fn create_registration(
    pool: &SqlitePool,
    email: &str,
    password_hash: &str,
    verified_at: Option<i64>,
    device_name: &str,
    tokens: &AuthTokens,
) -> Result<SessionResponse, ApiError> {
    let mut transaction = pool.begin().await?;
    let now = chrono::Utc::now().timestamp_millis();
    let user = UserRow {
        id: Uuid::new_v4().to_string(),
        email: email.to_string(),
        password_hash: password_hash.to_string(),
        email_verified_at: verified_at,
        created_at: now,
    };
    let result = sqlx::query("INSERT INTO users (id, email, password_hash, email_verified_at, created_at) VALUES (?, ?, ?, ?, ?)")
        .bind(&user.id)
        .bind(&user.email)
        .bind(&user.password_hash)
        .bind(user.email_verified_at)
        .bind(user.created_at)
        .execute(&mut *transaction)
        .await;
    if let Err(error) = result {
        if is_unique_violation(&error) {
            return Err(ApiError::new(
                StatusCode::CONFLICT,
                "EMAIL_ALREADY_REGISTERED",
                "An account with this email already exists",
            ));
        }
        return Err(error.into());
    }
    sqlx::query("INSERT INTO sync_state (user_id, last_sequence) VALUES (?, 0)")
        .bind(&user.id)
        .execute(&mut *transaction)
        .await?;
    let device = insert_session(&mut transaction, &user, device_name, tokens).await?;
    transaction.commit().await?;
    Ok(session_response(&user, device, tokens))
}

pub async fn create_session(
    pool: &SqlitePool,
    user: &UserRow,
    device_name: &str,
    tokens: &AuthTokens,
) -> Result<SessionResponse, ApiError> {
    let mut transaction = pool.begin().await?;
    let device = insert_session(&mut transaction, user, device_name, tokens).await?;
    transaction.commit().await?;
    Ok(session_response(user, device, tokens))
}

async fn insert_session(
    transaction: &mut Transaction<'_, Sqlite>,
    user: &UserRow,
    device_name: &str,
    tokens: &AuthTokens,
) -> Result<DeviceResponse, ApiError> {
    let now = chrono::Utc::now().timestamp_millis();
    let device_id = Uuid::new_v4().to_string();
    let family_id = Uuid::new_v4().to_string();
    sqlx::query(
        "INSERT INTO devices (id, user_id, name, created_at, last_used_at) VALUES (?, ?, ?, ?, ?)",
    )
    .bind(&device_id)
    .bind(&user.id)
    .bind(device_name)
    .bind(now)
    .bind(now)
    .execute(&mut **transaction)
    .await?;
    sqlx::query(
        "INSERT INTO session_families (id, user_id, device_id, created_at) VALUES (?, ?, ?, ?)",
    )
    .bind(&family_id)
    .bind(&user.id)
    .bind(&device_id)
    .bind(now)
    .execute(&mut **transaction)
    .await?;
    insert_session_row(transaction, &family_id, &user.id, &device_id, tokens).await?;
    Ok(DeviceResponse {
        id: device_id,
        name: device_name.to_string(),
        created_at: now,
        last_used_at: now,
        is_current: true,
    })
}

async fn insert_session_row(
    transaction: &mut Transaction<'_, Sqlite>,
    family_id: &str,
    user_id: &str,
    device_id: &str,
    tokens: &AuthTokens,
) -> Result<(), ApiError> {
    sqlx::query("INSERT INTO sessions (id, family_id, user_id, device_id, access_token_hash, refresh_token_hash, access_expires_at, refresh_expires_at, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)")
        .bind(Uuid::new_v4().to_string())
        .bind(family_id)
        .bind(user_id)
        .bind(device_id)
        .bind(&tokens.access_token_hash)
        .bind(&tokens.refresh_token_hash)
        .bind(tokens.access_expires_at)
        .bind(tokens.refresh_expires_at)
        .bind(chrono::Utc::now().timestamp_millis())
        .execute(&mut **transaction)
        .await?;
    Ok(())
}

pub async fn find_user_by_email(
    pool: &SqlitePool,
    email: &str,
) -> Result<Option<UserRow>, sqlx::Error> {
    sqlx::query_as::<_, UserRow>("SELECT id, email, password_hash, email_verified_at, created_at FROM users WHERE email = ? COLLATE NOCASE")
        .bind(email)
        .fetch_optional(pool)
        .await
}

/// Limits `last_used_at` writes to one per minute and device instead of one
/// per request.
const LAST_USED_RESOLUTION_MS: i64 = 60_000;

pub async fn authenticate_access(
    pool: &SqlitePool,
    access_hash: &str,
) -> Result<Option<AuthenticatedDevice>, sqlx::Error> {
    let now = chrono::Utc::now().timestamp_millis();
    let device = sqlx::query_as::<_, AuthenticatedDeviceRow>(
        "SELECT s.id AS session_id, s.user_id, s.device_id FROM sessions s JOIN devices d ON d.id = s.device_id JOIN session_families f ON f.id = s.family_id WHERE s.access_token_hash = ? AND s.access_expires_at > ? AND s.revoked_at IS NULL AND d.revoked_at IS NULL AND f.revoked_at IS NULL",
    )
    .bind(access_hash)
    .bind(now)
    .fetch_optional(pool)
    .await?
    .map(|row| AuthenticatedDevice { user_id: row.user_id, device_id: row.device_id, session_id: row.session_id });
    if let Some(device) = &device {
        sqlx::query("UPDATE devices SET last_used_at = ? WHERE id = ? AND last_used_at < ?")
            .bind(now)
            .bind(&device.device_id)
            .bind(now - LAST_USED_RESOLUTION_MS)
            .execute(pool)
            .await?;
    }
    Ok(device)
}

#[derive(FromRow)]
struct AuthenticatedDeviceRow {
    session_id: String,
    user_id: String,
    device_id: String,
}

pub async fn list_devices(
    pool: &SqlitePool,
    user_id: &str,
    current_device_id: &str,
) -> Result<Vec<DeviceResponse>, sqlx::Error> {
    let rows = sqlx::query_as::<_, DeviceRow>("SELECT id, name, created_at, last_used_at FROM devices WHERE user_id = ? AND revoked_at IS NULL ORDER BY created_at, id")
        .bind(user_id)
        .fetch_all(pool)
        .await?;
    Ok(rows
        .into_iter()
        .map(|row| DeviceResponse {
            is_current: row.id == current_device_id,
            id: row.id,
            name: row.name,
            created_at: row.created_at,
            last_used_at: row.last_used_at,
        })
        .collect())
}

pub async fn refresh_session(
    pool: &SqlitePool,
    refresh_hash: &str,
    tokens: &AuthTokens,
) -> Result<SessionResponse, ApiError> {
    let mut transaction = pool.begin_with("BEGIN IMMEDIATE").await?;
    let session = sqlx::query_as::<_, RefreshSessionRow>(
        "SELECT s.id, s.family_id, s.user_id, s.device_id, s.refresh_expires_at, s.consumed_at, s.revoked_at, f.revoked_at AS family_revoked_at, d.revoked_at AS device_revoked_at FROM sessions s JOIN session_families f ON f.id = s.family_id JOIN devices d ON d.id = s.device_id WHERE s.refresh_token_hash = ?",
    )
    .bind(refresh_hash)
    .fetch_optional(&mut *transaction)
    .await?
    .ok_or_else(ApiError::unauthorized)?;
    let now = chrono::Utc::now().timestamp_millis();
    if session.consumed_at.is_some() || session.revoked_at.is_some() {
        sqlx::query(
            "UPDATE session_families SET revoked_at = ? WHERE id = ? AND revoked_at IS NULL",
        )
        .bind(now)
        .bind(&session.family_id)
        .execute(&mut *transaction)
        .await?;
        transaction.commit().await?;
        return Err(ApiError::unauthorized());
    }
    if session.family_revoked_at.is_some()
        || session.device_revoked_at.is_some()
        || session.refresh_expires_at <= now
    {
        return Err(ApiError::unauthorized());
    }
    sqlx::query("UPDATE sessions SET consumed_at = ? WHERE id = ? AND consumed_at IS NULL")
        .bind(now)
        .bind(&session.id)
        .execute(&mut *transaction)
        .await?;
    let user = sqlx::query_as::<_, UserRow>(
        "SELECT id, email, password_hash, email_verified_at, created_at FROM users WHERE id = ?",
    )
    .bind(&session.user_id)
    .fetch_one(&mut *transaction)
    .await?;
    let device = sqlx::query_as::<_, DeviceRow>(
        "SELECT id, name, created_at, last_used_at FROM devices WHERE id = ?",
    )
    .bind(&session.device_id)
    .fetch_one(&mut *transaction)
    .await?;
    insert_session_row(
        &mut transaction,
        &session.family_id,
        &session.user_id,
        &session.device_id,
        tokens,
    )
    .await?;
    transaction.commit().await?;
    let device = DeviceResponse {
        id: device.id,
        name: device.name,
        created_at: device.created_at,
        last_used_at: device.last_used_at,
        is_current: true,
    };
    Ok(session_response(&user, device, tokens))
}

/// Signing out ends the device: every login creates its own device, so
/// keeping it would only grow the device list.
pub async fn revoke_access_device(pool: &SqlitePool, access_hash: &str) -> Result<(), ApiError> {
    let session = sqlx::query_as::<_, AccessOwnerRow>(
        "SELECT user_id, device_id FROM sessions WHERE access_token_hash = ?",
    )
    .bind(access_hash)
    .fetch_optional(pool)
    .await?
    .ok_or_else(ApiError::unauthorized)?;
    revoke_device(pool, &session.user_id, &session.device_id).await
}

#[derive(FromRow)]
struct AccessOwnerRow {
    user_id: String,
    device_id: String,
}

pub async fn revoke_device(
    pool: &SqlitePool,
    user_id: &str,
    device_id: &str,
) -> Result<(), ApiError> {
    let mut transaction = pool.begin().await?;
    let now = chrono::Utc::now().timestamp_millis();
    let updated = sqlx::query(
        "UPDATE devices SET revoked_at = COALESCE(revoked_at, ?) WHERE id = ? AND user_id = ?",
    )
    .bind(now)
    .bind(device_id)
    .bind(user_id)
    .execute(&mut *transaction)
    .await?;
    if updated.rows_affected() == 0 {
        return Err(ApiError::new(
            StatusCode::NOT_FOUND,
            "DEVICE_NOT_FOUND",
            "Device does not exist",
        ));
    }
    sqlx::query("UPDATE sessions SET revoked_at = COALESCE(revoked_at, ?) WHERE device_id = ? AND user_id = ?")
        .bind(now)
        .bind(device_id)
        .bind(user_id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query("UPDATE session_families SET revoked_at = COALESCE(revoked_at, ?) WHERE device_id = ? AND user_id = ?")
        .bind(now)
        .bind(device_id)
        .bind(user_id)
        .execute(&mut *transaction)
        .await?;
    transaction.commit().await?;
    Ok(())
}

#[derive(FromRow)]
struct RefreshSessionRow {
    id: String,
    family_id: String,
    user_id: String,
    device_id: String,
    refresh_expires_at: i64,
    consumed_at: Option<i64>,
    revoked_at: Option<i64>,
    family_revoked_at: Option<i64>,
    device_revoked_at: Option<i64>,
}

#[derive(FromRow)]
struct DeviceRow {
    id: String,
    name: String,
    created_at: i64,
    last_used_at: i64,
}

fn session_response(
    user: &UserRow,
    device: DeviceResponse,
    tokens: &AuthTokens,
) -> SessionResponse {
    SessionResponse {
        user: user.response(),
        device,
        access_token: tokens.access_token.clone(),
        access_token_expires_at: tokens.access_expires_at,
        refresh_token: tokens.refresh_token.clone(),
    }
}

pub(super) fn is_unique_violation(error: &sqlx::Error) -> bool {
    error
        .as_database_error()
        .and_then(|error| error.code())
        .is_some_and(|code| code == "2067" || code == "1555")
}
