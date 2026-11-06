#![allow(dead_code)]

use axum::{
    body::Body,
    http::{Request, StatusCode},
    Router,
};
use http_body_util::BodyExt;
use mnemosyne_api::{app::build_app_with_email, config::Config, db, email::NoopEmail};
use serde_json::Value;
use sqlx::SqlitePool;
use std::time::Duration;

pub fn test_config() -> Config {
    let values = [
        ("DATABASE_URL", "sqlite::memory:"),
        ("HOST", "127.0.0.1"),
        ("PORT", "4100"),
        ("PUBLIC_URL", "https://api.example.com"),
        ("DATABASE_BUSY_TIMEOUT_MS", "5000"),
        ("ACCESS_TOKEN_TTL_SECONDS", "900"),
        ("REFRESH_TOKEN_TTL_SECONDS", "2592000"),
        ("EMAIL_VERIFICATION_TOKEN_TTL_SECONDS", "86400"),
        ("PASSWORD_RESET_TOKEN_TTL_SECONDS", "3600"),
        ("EMAIL_VERIFICATION_REQUIRED", "false"),
        ("SMTP_HOST", "smtp.example.com"),
        ("SMTP_PORT", "465"),
        ("SMTP_USERNAME", "mailer@example.com"),
        ("SMTP_PASSWORD", "secret"),
        ("SMTP_FROM_EMAIL", "mailer@example.com"),
        ("SMTP_FROM_NAME", "Mnemosyne"),
        ("SMTP_SECURITY", "tls"),
        ("REQUEST_BODY_LIMIT_BYTES", "1048576"),
        ("SYNC_MAX_BATCH_SIZE", "100"),
        ("SYNC_MAX_CIPHERTEXT_BYTES", "524288"),
        ("SYNC_DEFAULT_PULL_LIMIT", "2"),
        ("SYNC_MAX_PULL_LIMIT", "500"),
        ("AUTH_RATE_LIMIT_REQUESTS", "1000"),
        ("AUTH_RATE_LIMIT_WINDOW_SECONDS", "60"),
        ("SYNC_RATE_LIMIT_REQUESTS", "1000"),
        ("SYNC_RATE_LIMIT_WINDOW_SECONDS", "60"),
        ("RUST_LOG", "info"),
    ];
    Config::from_lookup(|key| {
        values
            .iter()
            .find(|(name, _)| *name == key)
            .map(|(_, value)| value.to_string())
    })
    .unwrap()
}

pub async fn test_app() -> (Router, SqlitePool) {
    let pool = db::connect("sqlite::memory:", Duration::from_secs(1))
        .await
        .unwrap();
    (
        build_app_with_email(pool.clone(), test_config(), std::sync::Arc::new(NoopEmail)),
        pool,
    )
}

pub async fn request(
    app: &Router,
    method: &str,
    path: &str,
    body: Value,
    token: Option<&str>,
) -> (StatusCode, Value) {
    let mut builder = Request::builder()
        .method(method)
        .uri(path)
        .header("content-type", "application/json");
    if let Some(token) = token {
        builder = builder.header("authorization", format!("Bearer {token}"));
    }
    let response = tower::ServiceExt::oneshot(
        app.clone(),
        builder.body(Body::from(body.to_string())).unwrap(),
    )
    .await
    .unwrap();
    let status = response.status();
    let bytes = response.into_body().collect().await.unwrap().to_bytes();
    let json = if bytes.is_empty() {
        Value::Null
    } else {
        serde_json::from_slice(&bytes).unwrap()
    };
    (status, json)
}

pub async fn register(app: &Router, email: &str, device_name: &str) -> Value {
    let (status, body) = request(
        app,
        "POST",
        "/v1/auth/register",
        serde_json::json!({"email": email, "password": "correct-horse-42", "deviceName": device_name}),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::CREATED, "{body}");
    body
}
