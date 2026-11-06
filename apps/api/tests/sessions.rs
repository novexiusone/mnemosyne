mod common;

use axum::http::StatusCode;
use common::{register, request, test_app};
use serde_json::json;

#[tokio::test]
async fn refresh_rotation_rejects_replay_and_revokes_the_family() {
    let (app, pool) = test_app().await;
    let registration = register(&app, "refresh@example.com", "Desktop").await;
    let old_refresh = registration["refreshToken"].as_str().unwrap();
    let (status, rotated) = request(
        &app,
        "POST",
        "/v1/auth/refresh",
        json!({"refreshToken": old_refresh}),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{rotated}");
    assert_ne!(rotated["refreshToken"], old_refresh);

    let (replay_status, _) = request(
        &app,
        "POST",
        "/v1/auth/refresh",
        json!({"refreshToken": old_refresh}),
        None,
    )
    .await;
    assert_eq!(replay_status, StatusCode::UNAUTHORIZED);
    let (new_access_status, _) = request(
        &app,
        "GET",
        "/v1/devices",
        json!(null),
        rotated["accessToken"].as_str(),
    )
    .await;
    assert_eq!(new_access_status, StatusCode::UNAUTHORIZED);
    pool.close().await;
}

#[tokio::test]
async fn logout_is_idempotent_and_device_revocation_is_scoped() {
    let (app, pool) = test_app().await;
    let first = register(&app, "devices@example.com", "Desktop").await;
    let (login_status, second) = request(
        &app,
        "POST",
        "/v1/auth/login",
        json!({"email": "devices@example.com", "password": "correct-horse-42", "deviceName": "Laptop"}),
        None,
    )
    .await;
    assert_eq!(login_status, StatusCode::OK);

    let path = format!("/v1/devices/{}", second["device"]["id"].as_str().unwrap());
    let (revoke_status, _) = request(
        &app,
        "DELETE",
        &path,
        json!(null),
        first["accessToken"].as_str(),
    )
    .await;
    assert_eq!(revoke_status, StatusCode::NO_CONTENT);
    let (repeat_status, _) = request(
        &app,
        "DELETE",
        &path,
        json!(null),
        first["accessToken"].as_str(),
    )
    .await;
    assert_eq!(repeat_status, StatusCode::NO_CONTENT);
    let (revoked_status, _) = request(
        &app,
        "GET",
        "/v1/devices",
        json!(null),
        second["accessToken"].as_str(),
    )
    .await;
    assert_eq!(revoked_status, StatusCode::UNAUTHORIZED);
    let (current_status, _) = request(
        &app,
        "GET",
        "/v1/devices",
        json!(null),
        first["accessToken"].as_str(),
    )
    .await;
    assert_eq!(current_status, StatusCode::OK);

    let (logout_status, _) = request(
        &app,
        "POST",
        "/v1/auth/logout",
        json!(null),
        first["accessToken"].as_str(),
    )
    .await;
    assert_eq!(logout_status, StatusCode::NO_CONTENT);
    let (logout_repeat_status, _) = request(
        &app,
        "POST",
        "/v1/auth/logout",
        json!(null),
        first["accessToken"].as_str(),
    )
    .await;
    assert_eq!(logout_repeat_status, StatusCode::NO_CONTENT);
    pool.close().await;
}

#[tokio::test]
async fn concurrent_refresh_requests_succeed_only_once() {
    let (app, pool) = test_app().await;
    let registration = register(&app, "concurrent@example.com", "Desktop").await;
    let refresh_token = registration["refreshToken"].as_str().unwrap();
    let (first, second) = tokio::join!(
        request(
            &app,
            "POST",
            "/v1/auth/refresh",
            json!({"refreshToken": refresh_token}),
            None
        ),
        request(
            &app,
            "POST",
            "/v1/auth/refresh",
            json!({"refreshToken": refresh_token}),
            None
        ),
    );
    let mut statuses = [first.0, second.0];
    statuses.sort();
    assert_eq!(statuses, [StatusCode::OK, StatusCode::UNAUTHORIZED]);
    pool.close().await;
}
