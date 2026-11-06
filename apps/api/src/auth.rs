use crate::{
    config::Config,
    db,
    email::EmailSender,
    error::ApiError,
    models::{AuthenticatedDevice, CredentialsInput, DeviceListResponse, SessionResponse},
    recovery,
};
use argon2::password_hash::rand_core::OsRng;
use argon2::{
    password_hash::{PasswordHash, PasswordHasher, PasswordVerifier, SaltString},
    Argon2,
};
use axum::{
    http::{header::AUTHORIZATION, HeaderMap, StatusCode},
    Json,
};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
use rand::RngCore;
use sha2::{Digest, Sha256};
use sqlx::SqlitePool;
use std::{sync::Arc, time::Duration};

pub struct AuthTokens {
    pub access_token: String,
    pub access_token_hash: String,
    pub access_expires_at: i64,
    pub refresh_token: String,
    pub refresh_token_hash: String,
    pub refresh_expires_at: i64,
}

pub async fn register(
    pool: &SqlitePool,
    config: &Config,
    email_sender: &Arc<dyn EmailSender>,
    input: CredentialsInput,
) -> Result<axum::response::Response, ApiError> {
    let (email, device_name) = validate_credentials(&input)?;
    let password_hash = hash_password(input.password).await?;
    if config.email_verification_required {
        match db::create_unverified_user(pool, &email, &password_hash).await? {
            Some(user) => recovery::send_verification(pool, config, email_sender, &user).await?,
            None => {
                let user = db::find_user_by_email(pool, &email)
                    .await?
                    .ok_or_else(|| ApiError::internal("registered user is missing"))?;
                if user.email_verified_at.is_some() {
                    recovery::send_registration_notice(email_sender, &user);
                } else {
                    recovery::send_verification(pool, config, email_sender, &user).await?;
                }
            }
        }
        let response = crate::models::MessageResponse {
            message: "Check your email to verify the account".into(),
        };
        return Ok(axum::response::IntoResponse::into_response((
            StatusCode::ACCEPTED,
            Json(response),
        )));
    }
    let tokens = issue_tokens(config);
    let verified_at = Some(chrono::Utc::now().timestamp_millis());
    let session = db::create_registration(
        pool,
        &email,
        &password_hash,
        verified_at,
        &device_name,
        &tokens,
    )
    .await?;
    Ok(axum::response::IntoResponse::into_response((
        StatusCode::CREATED,
        Json(session),
    )))
}

pub async fn login(
    pool: &SqlitePool,
    config: &Config,
    input: CredentialsInput,
) -> Result<Json<SessionResponse>, ApiError> {
    let (email, device_name) = validate_credentials(&input)?;
    let Some(user) = db::find_user_by_email(pool, &email).await? else {
        // Spends the same hashing time as a real login so the response time
        // does not reveal whether the email is registered.
        let _ = verify_password(input.password, dummy_password_hash().await?).await;
        return Err(ApiError::unauthorized());
    };
    verify_password(input.password, user.password_hash.clone()).await?;
    if config.email_verification_required && user.email_verified_at.is_none() {
        return Err(ApiError::new(
            StatusCode::FORBIDDEN,
            "EMAIL_NOT_VERIFIED",
            "Email verification is required",
        ));
    }
    let tokens = issue_tokens(config);
    let session = db::create_session(pool, &user, &device_name, &tokens).await?;
    Ok(Json(session))
}

pub async fn refresh(
    pool: &SqlitePool,
    config: &Config,
    refresh_token: String,
) -> Result<Json<SessionResponse>, ApiError> {
    let tokens = issue_tokens(config);
    let session = db::refresh_session(pool, &token_hash(&refresh_token), &tokens).await?;
    Ok(Json(session))
}

pub async fn authenticate(
    pool: &SqlitePool,
    headers: &HeaderMap,
) -> Result<AuthenticatedDevice, ApiError> {
    let token = bearer_token(headers)?;
    db::authenticate_access(pool, &token_hash(token))
        .await?
        .ok_or_else(ApiError::unauthorized)
}

pub async fn logout(pool: &SqlitePool, headers: &HeaderMap) -> Result<StatusCode, ApiError> {
    let token = bearer_token(headers)?;
    db::revoke_access_device(pool, &token_hash(token)).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn revoke_device(
    pool: &SqlitePool,
    device: AuthenticatedDevice,
    device_id: &str,
) -> Result<StatusCode, ApiError> {
    db::revoke_device(pool, &device.user_id, device_id).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn list_devices(
    pool: &SqlitePool,
    device: AuthenticatedDevice,
) -> Result<Json<DeviceListResponse>, ApiError> {
    let devices = db::list_devices(pool, &device.user_id, &device.device_id).await?;
    Ok(Json(DeviceListResponse { devices }))
}

fn bearer_token(headers: &HeaderMap) -> Result<&str, ApiError> {
    headers
        .get(AUTHORIZATION)
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.strip_prefix("Bearer "))
        .filter(|value| !value.is_empty())
        .ok_or_else(ApiError::unauthorized)
}

pub fn issue_tokens(config: &Config) -> AuthTokens {
    let access_token = random_token();
    let refresh_token = random_token();
    let now = chrono::Utc::now().timestamp_millis();
    AuthTokens {
        access_token_hash: token_hash(&access_token),
        access_expires_at: now + milliseconds(config.access_token_ttl),
        refresh_token_hash: token_hash(&refresh_token),
        refresh_expires_at: now + milliseconds(config.refresh_token_ttl),
        access_token,
        refresh_token,
    }
}

pub fn token_hash(token: &str) -> String {
    hex::encode(Sha256::digest(token.as_bytes()))
}

pub fn random_token() -> String {
    let mut bytes = [0_u8; 32];
    OsRng.fill_bytes(&mut bytes);
    URL_SAFE_NO_PAD.encode(bytes)
}

fn milliseconds(duration: Duration) -> i64 {
    i64::try_from(duration.as_millis()).unwrap_or(i64::MAX)
}

fn validate_credentials(input: &CredentialsInput) -> Result<(String, String), ApiError> {
    let email = input.email.trim().to_lowercase();
    email
        .parse::<lettre::Address>()
        .map_err(|_| ApiError::validation("A valid email is required"))?;
    validate_password(&input.password)?;
    let device_name = input.device_name.trim().to_string();
    if device_name.is_empty() || device_name.len() > 100 {
        return Err(ApiError::validation(
            "Device name must contain between 1 and 100 bytes",
        ));
    }
    Ok((email, device_name))
}

pub fn validate_password(password: &str) -> Result<(), ApiError> {
    if password.len() < 12 || password.len() > 128 {
        return Err(ApiError::validation(
            "Password must contain between 12 and 128 bytes",
        ));
    }
    Ok(())
}

pub async fn hash_password(password: String) -> Result<String, ApiError> {
    tokio::task::spawn_blocking(move || {
        let salt = SaltString::generate(&mut OsRng);
        Argon2::default()
            .hash_password(password.as_bytes(), &salt)
            .map(|hash| hash.to_string())
            .map_err(|error| ApiError::internal(error.to_string()))
    })
    .await
    .map_err(ApiError::internal)?
}

async fn dummy_password_hash() -> Result<String, ApiError> {
    static HASH: tokio::sync::OnceCell<String> = tokio::sync::OnceCell::const_new();
    HASH.get_or_try_init(|| hash_password(random_token()))
        .await
        .cloned()
}

pub async fn verify_password(password: String, hash: String) -> Result<(), ApiError> {
    tokio::task::spawn_blocking(move || {
        let hash = PasswordHash::new(&hash).map_err(|_| ApiError::unauthorized())?;
        Argon2::default()
            .verify_password(password.as_bytes(), &hash)
            .map_err(|_| ApiError::unauthorized())
    })
    .await
    .map_err(ApiError::internal)?
}
