mod common;

use axum::http::StatusCode;
use common::{register, request, test_app};
use serde_json::json;

#[tokio::test]
async fn registration_login_and_device_listing_protect_credentials() {
    let (app, pool) = test_app().await;
    let registration = register(&app, "Person@Example.com", "Desktop").await;
    assert_eq!(registration["user"]["email"], "person@example.com");
    let access_token = registration["accessToken"].as_str().unwrap();
    let password_hash: String = sqlx::query_scalar("SELECT password_hash FROM users")
        .fetch_one(&pool)
        .await
        .unwrap();
    let stored_access_hash: String = sqlx::query_scalar("SELECT access_token_hash FROM sessions")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_ne!(password_hash, "correct-horse-42");
    assert!(password_hash.starts_with("$argon2id$"));
    assert_ne!(stored_access_hash, access_token);

    let (login_status, login) = request(
        &app,
        "POST",
        "/v1/auth/login",
        json!({"email": "person@example.com", "password": "correct-horse-42", "deviceName": "Laptop"}),
        None,
    )
    .await;
    assert_eq!(login_status, StatusCode::OK, "{login}");

    let (devices_status, devices) = request(
        &app,
        "GET",
        "/v1/devices",
        json!(null),
        login["accessToken"].as_str(),
    )
    .await;
    assert_eq!(devices_status, StatusCode::OK, "{devices}");
    assert_eq!(devices["devices"].as_array().unwrap().len(), 2);
    assert_eq!(devices["devices"][1]["isCurrent"], true);

    let (invalid_status, _) = request(
        &app,
        "POST",
        "/v1/auth/login",
        json!({"email": "person@example.com", "password": "wrong-password", "deviceName": "Laptop"}),
        None,
    )
    .await;
    assert_eq!(invalid_status, StatusCode::UNAUTHORIZED);
    pool.close().await;
}
