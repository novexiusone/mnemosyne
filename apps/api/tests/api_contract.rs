mod common;

use axum::{
    body::Body,
    http::{Request, StatusCode},
    Router,
};
use common::test_config;
use http_body_util::BodyExt;
use mnemosyne_api::{app::build_app_with_email, db, email::NoopEmail};
use serde_json::Value;
use std::{sync::Arc, time::Duration};

async fn app_with_body_limit(limit: usize) -> Router {
    let pool = db::connect("sqlite::memory:", Duration::from_secs(1))
        .await
        .unwrap();
    let mut config = test_config();
    config.request_body_limit_bytes = limit;
    build_app_with_email(pool, config, Arc::new(NoopEmail))
}

async fn raw_login(app: &Router, body: String) -> (StatusCode, Value) {
    let response = tower::ServiceExt::oneshot(
        app.clone(),
        Request::builder()
            .method("POST")
            .uri("/v1/auth/login")
            .header("content-type", "application/json")
            .body(Body::from(body))
            .unwrap(),
    )
    .await
    .unwrap();
    let status = response.status();
    let bytes = response.into_body().collect().await.unwrap().to_bytes();
    (status, serde_json::from_slice(&bytes).unwrap())
}

#[tokio::test]
async fn malformed_and_oversized_json_use_the_standard_error_shape() {
    let app = app_with_body_limit(128).await;
    let (malformed_status, malformed) = raw_login(&app, "{".into()).await;
    assert_eq!(malformed_status, StatusCode::BAD_REQUEST);
    assert_eq!(malformed["error"]["code"], "INVALID_JSON");

    let (oversized_status, oversized) =
        raw_login(&app, format!("{{\"email\":\"{}\"}}", "a".repeat(256))).await;
    assert_eq!(oversized_status, StatusCode::PAYLOAD_TOO_LARGE);
    assert_eq!(oversized["error"]["code"], "PAYLOAD_TOO_LARGE");
}

#[tokio::test]
async fn responses_include_security_headers() {
    let app = app_with_body_limit(1024).await;
    let response = tower::ServiceExt::oneshot(
        app,
        Request::builder()
            .method("GET")
            .uri("/health/live")
            .body(Body::empty())
            .unwrap(),
    )
    .await
    .unwrap();
    assert_eq!(
        response.headers().get("x-content-type-options").unwrap(),
        "nosniff"
    );
    assert_eq!(response.headers().get("x-frame-options").unwrap(), "DENY");
    assert!(response.headers().contains_key("strict-transport-security"));
    assert!(response.headers().contains_key("content-security-policy"));
}
