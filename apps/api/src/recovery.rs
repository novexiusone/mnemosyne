use crate::{
    auth, config::Config, db, email::EmailSender, error::ApiError, models::MessageResponse,
};
use axum::{http::StatusCode, Json};
use sqlx::SqlitePool;
use std::sync::Arc;
use url::Url;

pub async fn send_verification(
    pool: &SqlitePool,
    config: &Config,
    email: &Arc<dyn EmailSender>,
    user: &db::UserRow,
) -> Result<(), ApiError> {
    let token = auth::random_token();
    db::create_recovery_token(
        pool,
        &user.id,
        "email_verification",
        &auth::token_hash(&token),
        expires_at(config.email_verification_token_ttl),
    )
    .await?;
    let url = token_url(config, "/v1/auth/email-verification/confirm", &token)?;
    deliver(
        email,
        &user.email,
        "Verify your Mnemosyne email",
        format!("Verify your email using this link: {url}"),
    );
    Ok(())
}

/// Tells the owner of an already verified address that someone tried to
/// register it, so registration answers the same for new and known emails.
pub fn send_registration_notice(email: &Arc<dyn EmailSender>, user: &db::UserRow) {
    deliver(
        email,
        &user.email,
        "Your Mnemosyne account",
        "Someone tried to create a Mnemosyne account with this email address. \
         You already have an account; sign in or reset your password in the app. \
         If this was not you, you can ignore this email."
            .into(),
    );
}

/// Sends in the background so that response times and SMTP failures do not
/// reveal whether an account exists.
fn deliver(email: &Arc<dyn EmailSender>, to: &str, subject: &'static str, body: String) {
    let email = Arc::clone(email);
    let to = to.to_string();
    tokio::spawn(async move {
        if let Err(error) = email.send(&to, subject, &body).await {
            tracing::warn!(error = %error, "email delivery failed");
        }
    });
}

pub async fn resend_verification(
    pool: &SqlitePool,
    config: &Config,
    email: &Arc<dyn EmailSender>,
    address: String,
) -> Result<(StatusCode, Json<MessageResponse>), ApiError> {
    if let Some(user) = db::find_user_by_email(pool, &address.trim().to_lowercase()).await? {
        if user.email_verified_at.is_none() {
            send_verification(pool, config, email, &user).await?;
        }
    }
    Ok(accepted(
        "If the account can be verified, an email has been sent",
    ))
}

pub async fn confirm_verification(
    pool: &SqlitePool,
    token: String,
) -> Result<Json<MessageResponse>, ApiError> {
    db::consume_email_verification(pool, &auth::token_hash(&token)).await?;
    Ok(Json(MessageResponse {
        message: "Email verified".into(),
    }))
}

pub async fn request_password_reset(
    pool: &SqlitePool,
    config: &Config,
    email: &Arc<dyn EmailSender>,
    address: String,
) -> Result<(StatusCode, Json<MessageResponse>), ApiError> {
    if let Some(user) = db::find_user_by_email(pool, &address.trim().to_lowercase()).await? {
        let token = auth::random_token();
        db::create_recovery_token(
            pool,
            &user.id,
            "password_reset",
            &auth::token_hash(&token),
            expires_at(config.password_reset_token_ttl),
        )
        .await?;
        let minutes = config.password_reset_token_ttl.as_secs() / 60;
        deliver(
            email,
            &user.email,
            "Reset your Mnemosyne password",
            format!(
                "Your password reset code:\n\n{token}\n\nEnter it in the Mnemosyne app together with a new password. The code expires in {minutes} minutes."
            ),
        );
    }
    Ok(accepted(
        "If the account exists, a password reset email has been sent",
    ))
}

pub async fn confirm_password_reset(
    pool: &SqlitePool,
    token: String,
    new_password: String,
) -> Result<Json<MessageResponse>, ApiError> {
    auth::validate_password(&new_password)?;
    let password_hash = auth::hash_password(new_password).await?;
    db::consume_password_reset(pool, &auth::token_hash(&token), &password_hash).await?;
    Ok(Json(MessageResponse { message: "Password reset; existing sessions were revoked. Encrypted data opens again only after signing in on a device that still holds the content key.".into() }))
}

fn accepted(message: &str) -> (StatusCode, Json<MessageResponse>) {
    (
        StatusCode::ACCEPTED,
        Json(MessageResponse {
            message: message.into(),
        }),
    )
}

fn expires_at(ttl: std::time::Duration) -> i64 {
    chrono::Utc::now().timestamp_millis() + i64::try_from(ttl.as_millis()).unwrap_or(i64::MAX)
}

fn token_url(config: &Config, path: &str, token: &str) -> Result<Url, ApiError> {
    let mut url = config.public_url.join(path).map_err(ApiError::internal)?;
    url.query_pairs_mut().append_pair("token", token);
    Ok(url)
}
