use crate::{
    config::Config,
    email::EmailSender,
    rate_limit::{rate_limit, RateLimiter},
    routes,
};
use axum::{
    extract::DefaultBodyLimit,
    middleware,
    routing::{delete, get, post},
    Router,
};
use sqlx::SqlitePool;
use std::sync::Arc;
use tower_http::trace::TraceLayer;

#[derive(Clone)]
pub struct AppState {
    pub pool: SqlitePool,
    pub config: Arc<Config>,
    pub email: Arc<dyn EmailSender>,
}

pub fn build_app_with_email(
    pool: SqlitePool,
    config: Config,
    email: Arc<dyn EmailSender>,
) -> Router {
    let body_limit = config.request_body_limit_bytes;
    let rate_limiter = Arc::new(RateLimiter::new(&config));
    Router::new()
        .route("/v1/auth/register", post(routes::auth::register))
        .route("/v1/auth/login", post(routes::auth::login))
        .route("/v1/auth/refresh", post(routes::auth::refresh))
        .route("/v1/auth/logout", post(routes::auth::logout))
        .route(
            "/v1/auth/email-verification/confirm",
            get(routes::recovery::confirm_verification_link)
                .post(routes::recovery::confirm_verification),
        )
        .route(
            "/v1/auth/email-verification/resend",
            post(routes::recovery::resend_verification),
        )
        .route(
            "/v1/auth/password-reset/request",
            post(routes::recovery::request_password_reset),
        )
        .route(
            "/v1/auth/password-reset/confirm",
            post(routes::recovery::confirm_password_reset),
        )
        .route(
            "/v1/account/password",
            post(routes::account::change_password),
        )
        .route("/v1/account/delete", post(routes::account::delete))
        .route(
            "/v1/account/content-key",
            get(routes::account::content_key).put(routes::account::store_content_key),
        )
        .route("/v1/devices", get(routes::devices::list))
        .route("/v1/devices/{deviceId}", delete(routes::devices::revoke))
        .route("/v1/sync/push", post(routes::sync::push))
        .route("/v1/sync/pull", post(routes::sync::pull))
        .route("/v1/sync/status", get(routes::sync::status))
        .route("/health/live", get(routes::health::live))
        .route("/health/ready", get(routes::health::ready))
        .with_state(AppState {
            pool,
            config: Arc::new(config),
            email,
        })
        .layer(middleware::from_fn_with_state(rate_limiter, rate_limit))
        .layer(DefaultBodyLimit::max(body_limit))
        .layer(TraceLayer::new_for_http())
        .layer(middleware::from_fn(security_headers))
}

async fn security_headers(
    request: axum::extract::Request,
    next: middleware::Next,
) -> axum::response::Response {
    let mut response = next.run(request).await;
    let headers = response.headers_mut();
    for (name, value) in [
        ("x-content-type-options", "nosniff"),
        ("x-frame-options", "DENY"),
        (
            "strict-transport-security",
            "max-age=31536000; includeSubDomains",
        ),
        (
            "content-security-policy",
            "default-src 'none'; frame-ancestors 'none'",
        ),
        ("referrer-policy", "no-referrer"),
    ] {
        headers.insert(
            axum::http::HeaderName::from_static(name),
            axum::http::HeaderValue::from_static(value),
        );
    }
    response
}
