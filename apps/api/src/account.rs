use crate::{
    auth::{self, verify_password},
    db,
    error::ApiError,
    models::{
        AuthenticatedDevice, ChangePasswordInput, ContentKeyInput, ContentKeyResponse,
        PasswordInput,
    },
};
use axum::{http::StatusCode, Json};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
use sqlx::SqlitePool;

/// XChaCha20-Poly1305 nonce, 256-bit content key and authentication tag.
const WRAPPED_KEY_BYTES: usize = 24 + 32 + 16;

/// Changes the password and signs out every other device; the current
/// device stays signed in.
pub async fn change_password(
    pool: &SqlitePool,
    device: AuthenticatedDevice,
    input: ChangePasswordInput,
) -> Result<StatusCode, ApiError> {
    confirm_password(pool, &device, input.current_password).await?;
    auth::validate_password(&input.new_password)?;
    validate_wrapped_key(&input.wrapped_content_key)?;
    let password_hash = auth::hash_password(input.new_password).await?;
    db::change_password(pool, &device, &password_hash, &input.wrapped_content_key).await?;
    Ok(StatusCode::NO_CONTENT)
}

/// Deletes the account with all devices, sessions and encrypted sync data.
pub async fn delete(
    pool: &SqlitePool,
    device: AuthenticatedDevice,
    input: PasswordInput,
) -> Result<StatusCode, ApiError> {
    confirm_password(pool, &device, input.password).await?;
    db::delete_account(pool, &device.user_id).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn content_key(
    pool: &SqlitePool,
    device: AuthenticatedDevice,
) -> Result<Json<ContentKeyResponse>, ApiError> {
    Ok(Json(ContentKeyResponse {
        wrapped_content_key: db::wrapped_content_key(pool, &device.user_id).await?,
    }))
}

/// Stores the first wrapped key. A later one is refused, so two devices setting
/// up at once cannot replace each other's key; only a password change may.
pub async fn store_content_key(
    pool: &SqlitePool,
    device: AuthenticatedDevice,
    input: ContentKeyInput,
) -> Result<StatusCode, ApiError> {
    validate_wrapped_key(&input.wrapped_content_key)?;
    if db::store_wrapped_content_key(pool, &device.user_id, &input.wrapped_content_key).await? {
        Ok(StatusCode::NO_CONTENT)
    } else {
        Err(ApiError::new(
            StatusCode::CONFLICT,
            "CONTENT_KEY_EXISTS",
            "The account already has a content key",
        ))
    }
}

fn validate_wrapped_key(wrapped_key: &str) -> Result<(), ApiError> {
    let valid = URL_SAFE_NO_PAD
        .decode(wrapped_key)
        .is_ok_and(|bytes| bytes.len() == WRAPPED_KEY_BYTES);
    if valid {
        Ok(())
    } else {
        Err(ApiError::validation("Wrapped content key is invalid"))
    }
}

async fn confirm_password(
    pool: &SqlitePool,
    device: &AuthenticatedDevice,
    password: String,
) -> Result<(), ApiError> {
    let hash = db::password_hash(pool, &device.user_id).await?;
    verify_password(password, hash).await.map_err(|_| {
        ApiError::new(
            StatusCode::FORBIDDEN,
            "INVALID_PASSWORD",
            "The current password is not correct",
        )
    })
}
