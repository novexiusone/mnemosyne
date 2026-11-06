mod common;

use axum::{
    body::Body,
    http::{Request, StatusCode},
    Router,
};
use common::test_config;
use mnemosyne_api::{app::build_app_with_email, db, email::NoopEmail};
use serde_json::json;
use std::{sync::Arc, time::Duration};

async fn app_with_auth_limit(limit: u32) -> Router {
    let pool = db::connect("sqlite::memory:", Duration::from_secs(1))
        .await
        .unwrap();
    let mut config = test_config();
    config.auth_rate_limit_requests = limit;
    build_app_with_email(pool, config, Arc::new(NoopEmail))
}

async fn login(app: &Router) -> axum::response::Response {
    tower::ServiceExt::oneshot(
        app.clone(),
        Request::builder()
            .method("POST")
            .uri("/v1/auth/login")
            .header("content-type", "application/json")
            .body(Body::from(json!({"email": "missing@example.com", "password": "correct-horse-42", "deviceName": "Desktop"}).to_string()))
            .unwrap(),
    )
    .await
    .unwrap()
}

#[tokio::test]
async fn auth_rate_limit_returns_json_and_retry_after() {
    let app = app_with_auth_limit(2).await;
    assert_eq!(login(&app).await.status(), StatusCode::UNAUTHORIZED);
    assert_eq!(login(&app).await.status(), StatusCode::UNAUTHORIZED);
    let response = login(&app).await;
    assert_eq!(response.status(), StatusCode::TOO_MANY_REQUESTS);
    assert!(response.headers().contains_key("retry-after"));
    assert_eq!(
        response.headers().get("content-type").unwrap(),
        "application/json"
    );
}

async fn login_from(app: &Router, peer: &str, forwarded: &str) -> StatusCode {
    let mut request = Request::builder()
        .method("POST")
        .uri("/v1/auth/login")
        .header("content-type", "application/json")
        .header("cf-connecting-ip", forwarded)
        .body(Body::from(json!({"email": "missing@example.com", "password": "correct-horse-42", "deviceName": "Desktop"}).to_string()))
        .unwrap();
    request.extensions_mut().insert(axum::extract::ConnectInfo(
        peer.parse::<std::net::SocketAddr>().unwrap(),
    ));
    tower::ServiceExt::oneshot(app.clone(), request)
        .await
        .unwrap()
        .status()
}

#[tokio::test]
async fn forwarded_client_ips_are_only_trusted_from_configured_proxies() {
    let pool = db::connect("sqlite::memory:", Duration::from_secs(1))
        .await
        .unwrap();
    let mut config = test_config();
    config.auth_rate_limit_requests = 1;
    config.trusted_proxy_cidrs = vec!["10.0.0.0/8".parse().unwrap()];
    let trusted_app = build_app_with_email(pool, config, Arc::new(NoopEmail));
    assert_eq!(
        login_from(&trusted_app, "10.1.2.3:1234", "203.0.113.1").await,
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        login_from(&trusted_app, "10.1.2.3:1234", "203.0.113.2").await,
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        login_from(&trusted_app, "10.1.2.3:1234", "203.0.113.1").await,
        StatusCode::TOO_MANY_REQUESTS
    );

    let untrusted_app = app_with_auth_limit(1).await;
    assert_eq!(
        login_from(&untrusted_app, "192.168.1.2:1234", "203.0.113.1").await,
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        login_from(&untrusted_app, "192.168.1.2:1234", "203.0.113.2").await,
        StatusCode::TOO_MANY_REQUESTS
    );
}
