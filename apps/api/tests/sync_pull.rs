mod common;

use axum::{
    body::Body,
    http::{Request, StatusCode},
    Router,
};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
use common::{register, request, test_app};
use serde_json::{json, Value};

fn change(id: &str, deleted: bool) -> Value {
    json!({
        "entityId": id,
        "entityType": "note",
        "baseVersion": 0,
        "algorithm": "XChaCha20-Poly1305",
        "ciphertext": "ZW5jcnlwdGVk",
        "nonce": URL_SAFE_NO_PAD.encode([7_u8; 24]),
        "keyVersion": 1,
        "schemaVersion": 1,
        "deleted": deleted
    })
}

async fn push(app: &Router, token: &str, changes: Value) {
    let response = tower::ServiceExt::oneshot(
        app.clone(),
        Request::builder()
            .method("POST")
            .uri("/v1/sync/push")
            .header("content-type", "application/json")
            .header("authorization", format!("Bearer {token}"))
            .header("idempotency-key", "initial-pull-data")
            .body(Body::from(json!({"changes": changes}).to_string()))
            .unwrap(),
    )
    .await
    .unwrap();
    assert_eq!(response.status(), StatusCode::OK);
}

#[tokio::test]
async fn pull_paginates_with_user_bound_cursors_and_health_checks() {
    let (app, pool) = test_app().await;
    let owner = register(&app, "owner@example.com", "Desktop").await;
    let other = register(&app, "other@example.com", "Other").await;
    let owner_token = owner["accessToken"].as_str().unwrap();
    push(
        &app,
        owner_token,
        json!([
            change("note-1", false),
            change("note-2", false),
            change("note-3", true)
        ]),
    )
    .await;

    let (first_status, first) = request(
        &app,
        "POST",
        "/v1/sync/pull",
        json!({"cursor": null}),
        owner_token.into(),
    )
    .await;
    assert_eq!(first_status, StatusCode::OK, "{first}");
    assert_eq!(first["changes"].as_array().unwrap().len(), 2);
    assert_eq!(first["hasMore"], true);
    let cursor = first["nextCursor"].as_str().unwrap();
    assert!(!cursor.contains("owner"));

    let (second_status, second) = request(
        &app,
        "POST",
        "/v1/sync/pull",
        json!({"cursor": cursor}),
        owner_token.into(),
    )
    .await;
    assert_eq!(second_status, StatusCode::OK, "{second}");
    assert_eq!(second["changes"].as_array().unwrap().len(), 1);
    assert_eq!(second["changes"][0]["deleted"], true);
    assert_eq!(second["hasMore"], false);

    let other_token = other["accessToken"].as_str().unwrap();
    let (cross_user_status, _) = request(
        &app,
        "POST",
        "/v1/sync/pull",
        json!({"cursor": cursor}),
        other_token.into(),
    )
    .await;
    assert_eq!(cross_user_status, StatusCode::BAD_REQUEST);
    let (isolated_status, isolated) = request(
        &app,
        "POST",
        "/v1/sync/pull",
        json!({"cursor": null}),
        other_token.into(),
    )
    .await;
    assert_eq!(isolated_status, StatusCode::OK);
    assert_eq!(isolated["changes"].as_array().unwrap().len(), 0);

    let (status_status, status) = request(
        &app,
        "GET",
        "/v1/sync/status",
        json!(null),
        owner_token.into(),
    )
    .await;
    assert_eq!(status_status, StatusCode::OK);
    assert_eq!(status["latestSequence"], 3);
    assert_eq!(status["limits"]["defaultPullLimit"], 2);
    let (live_status, _) = request(&app, "GET", "/health/live", json!(null), None).await;
    let (ready_status, _) = request(&app, "GET", "/health/ready", json!(null), None).await;
    assert_eq!(live_status, StatusCode::OK);
    assert_eq!(ready_status, StatusCode::OK);
    pool.close().await;
}
