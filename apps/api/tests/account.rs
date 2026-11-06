mod common;

use axum::http::StatusCode;
use common::{register, request, test_app};
use mnemosyne_api::db;
use serde_json::{json, Value};

async fn login(app: &axum::Router, password: &str, device: &str) -> (StatusCode, Value) {
    request(
        app,
        "POST",
        "/v1/auth/login",
        json!({"email": "account@example.com", "password": password, "deviceName": device}),
        None,
    )
    .await
}

async fn device_count(app: &axum::Router, token: &str) -> usize {
    let (_, devices) = request(app, "GET", "/v1/devices", json!(null), Some(token)).await;
    devices["devices"].as_array().unwrap().len()
}

/// Unpadded base64url of the 72 bytes a wrapped key has.
fn wrapped_key(character: char) -> String {
    character.to_string().repeat(96)
}

async fn stored_key(app: &axum::Router, token: &str) -> Value {
    let (status, body) = request(
        app,
        "GET",
        "/v1/account/content-key",
        json!(null),
        Some(token),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    body["wrappedContentKey"].clone()
}

#[tokio::test]
async fn the_wrapped_key_is_stored_once_and_replaced_by_a_password_change() {
    let (app, pool) = test_app().await;
    let first = register(&app, "account@example.com", "Desktop").await;
    let token = first["accessToken"].as_str().unwrap();
    assert_eq!(stored_key(&app, token).await, Value::Null);
    let store = |value: String| {
        let app = app.clone();
        async move {
            request(
                &app,
                "PUT",
                "/v1/account/content-key",
                json!({"wrappedContentKey": value}),
                Some(token),
            )
            .await
            .0
        }
    };

    assert_eq!(
        store("short".into()).await,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(store(wrapped_key('a')).await, StatusCode::NO_CONTENT);
    assert_eq!(store(wrapped_key('b')).await, StatusCode::CONFLICT);
    assert_eq!(stored_key(&app, token).await, json!(wrapped_key('a')));

    let (changed, _) = request(
        &app,
        "POST",
        "/v1/account/password",
        json!({"currentPassword": "correct-horse-42", "newPassword": "new-correct-horse-42", "wrappedContentKey": wrapped_key('c')}),
        Some(token),
    )
    .await;
    assert_eq!(changed, StatusCode::NO_CONTENT);
    assert_eq!(stored_key(&app, token).await, json!(wrapped_key('c')));
    pool.close().await;
}

#[tokio::test]
async fn logging_out_removes_the_device_from_the_list() {
    let (app, pool) = test_app().await;
    let first = register(&app, "account@example.com", "Desktop").await;
    let first_token = first["accessToken"].as_str().unwrap();
    let (_, second) = login(&app, "correct-horse-42", "Phone").await;
    assert_eq!(device_count(&app, first_token).await, 2);

    let (status, _) = request(
        &app,
        "POST",
        "/v1/auth/logout",
        json!(null),
        second["accessToken"].as_str(),
    )
    .await;

    assert_eq!(status, StatusCode::NO_CONTENT);
    assert_eq!(device_count(&app, first_token).await, 1);
    let (unknown, body) = request(
        &app,
        "DELETE",
        "/v1/devices/unknown",
        json!(null),
        Some(first_token),
    )
    .await;
    assert_eq!(unknown, StatusCode::NOT_FOUND);
    assert_eq!(body["error"]["code"], "DEVICE_NOT_FOUND");
    pool.close().await;
}

#[tokio::test]
async fn changing_the_password_signs_out_other_devices() {
    let (app, pool) = test_app().await;
    let first = register(&app, "account@example.com", "Desktop").await;
    let first_token = first["accessToken"].as_str().unwrap();
    let (_, second) = login(&app, "correct-horse-42", "Phone").await;

    let (wrong, _) = request(
        &app,
        "POST",
        "/v1/account/password",
        json!({"currentPassword": "not-the-password", "newPassword": "new-correct-horse-42", "wrappedContentKey": wrapped_key('a')}),
        Some(first_token),
    )
    .await;
    assert_eq!(wrong, StatusCode::FORBIDDEN);
    let (changed, _) = request(
        &app,
        "POST",
        "/v1/account/password",
        json!({"currentPassword": "correct-horse-42", "newPassword": "new-correct-horse-42", "wrappedContentKey": wrapped_key('b')}),
        Some(first_token),
    )
    .await;

    assert_eq!(changed, StatusCode::NO_CONTENT);
    assert_eq!(device_count(&app, first_token).await, 2);
    let (other, _) = request(
        &app,
        "GET",
        "/v1/devices",
        json!(null),
        second["accessToken"].as_str(),
    )
    .await;
    assert_eq!(other, StatusCode::UNAUTHORIZED);
    assert_eq!(
        login(&app, "correct-horse-42", "Laptop").await.0,
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        login(&app, "new-correct-horse-42", "Laptop").await.0,
        StatusCode::OK
    );
    pool.close().await;
}

#[tokio::test]
async fn deleting_the_account_removes_all_of_its_data() {
    let (app, pool) = test_app().await;
    let first = register(&app, "account@example.com", "Desktop").await;
    let token = first["accessToken"].as_str().unwrap();
    register(&app, "other@example.com", "Desktop").await;

    let (status, _) = request(
        &app,
        "POST",
        "/v1/account/delete",
        json!({"password": "correct-horse-42"}),
        Some(token),
    )
    .await;

    assert_eq!(status, StatusCode::NO_CONTENT);
    let users: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(users, 1);
    assert_eq!(
        login(&app, "correct-horse-42", "Laptop").await.0,
        StatusCode::UNAUTHORIZED
    );
    pool.close().await;
}

#[tokio::test]
async fn purging_removes_expired_sessions_and_their_devices() {
    let (app, pool) = test_app().await;
    let first = register(&app, "account@example.com", "Desktop").await;
    let token = first["accessToken"].as_str().unwrap();
    let far_future = chrono::Utc::now().timestamp_millis() + 365 * 24 * 60 * 60 * 1000;

    let deleted = db::purge_expired(&pool, far_future, 0).await.unwrap();

    assert!(deleted >= 3);
    let devices: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM devices")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(devices, 0);
    let (status, _) = request(&app, "GET", "/v1/devices", json!(null), Some(token)).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
    pool.close().await;
}
