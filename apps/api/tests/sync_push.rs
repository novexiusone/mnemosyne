mod common;

use axum::{
    body::Body,
    http::{Request, StatusCode},
    Router,
};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
use common::{register, test_app};
use http_body_util::BodyExt;
use serde_json::{json, Value};

fn change(base_version: i64, ciphertext: &str) -> Value {
    json!({
        "entityId": "6b6a2a10-32b4-4dd4-9f68-cf1bda3f89ea",
        "entityType": "note",
        "baseVersion": base_version,
        "algorithm": "XChaCha20-Poly1305",
        "ciphertext": ciphertext,
        "nonce": URL_SAFE_NO_PAD.encode([7_u8; 24]),
        "keyVersion": 1,
        "schemaVersion": 1,
        "deleted": false
    })
}

async fn push(app: &Router, token: &str, key: &str, changes: Value) -> (StatusCode, Value) {
    let response = tower::ServiceExt::oneshot(
        app.clone(),
        Request::builder()
            .method("POST")
            .uri("/v1/sync/push")
            .header("content-type", "application/json")
            .header("authorization", format!("Bearer {token}"))
            .header("idempotency-key", key)
            .body(Body::from(json!({"changes": changes}).to_string()))
            .unwrap(),
    )
    .await
    .unwrap();
    let status = response.status();
    let bytes = response.into_body().collect().await.unwrap().to_bytes();
    (status, serde_json::from_slice(&bytes).unwrap())
}

#[tokio::test]
async fn push_is_idempotent_and_detects_stale_versions() {
    let (app, pool) = test_app().await;
    let first = register(&app, "sync@example.com", "Desktop").await;
    let (login_status, second) = common::request(
        &app,
        "POST",
        "/v1/auth/login",
        json!({"email": "sync@example.com", "password": "correct-horse-42", "deviceName": "Laptop"}),
        None,
    )
    .await;
    assert_eq!(login_status, StatusCode::OK);
    let first_token = first["accessToken"].as_str().unwrap();
    let second_token = second["accessToken"].as_str().unwrap();

    let (created_status, created) = push(
        &app,
        first_token,
        "create-note",
        json!([change(0, "ZW5jcnlwdGVk")]),
    )
    .await;
    assert_eq!(created_status, StatusCode::OK, "{created}");
    assert_eq!(created["results"][0]["status"], "applied");
    assert_eq!(created["results"][0]["change"]["version"], 1);
    assert_eq!(created["results"][0]["change"]["sequence"], 1);

    let (retry_status, retry) = push(
        &app,
        first_token,
        "create-note",
        json!([change(0, "ZW5jcnlwdGVk")]),
    )
    .await;
    assert_eq!(retry_status, StatusCode::OK);
    assert_eq!(retry, created);
    let (mismatch_status, _) = push(
        &app,
        first_token,
        "create-note",
        json!([change(0, "ZGlmZmVyZW50")]),
    )
    .await;
    assert_eq!(mismatch_status, StatusCode::CONFLICT);

    let (stale_status, stale) = push(
        &app,
        second_token,
        "stale-create",
        json!([change(0, "bGF0ZXN0")]),
    )
    .await;
    assert_eq!(stale_status, StatusCode::OK, "{stale}");
    assert_eq!(stale["results"][0]["status"], "conflict");
    assert_eq!(stale["results"][0]["current"]["version"], 1);

    let (updated_status, updated) = push(
        &app,
        second_token,
        "update-note",
        json!([change(1, "bGF0ZXN0")]),
    )
    .await;
    assert_eq!(updated_status, StatusCode::OK, "{updated}");
    assert_eq!(updated["results"][0]["change"]["version"], 2);
    assert_eq!(updated["results"][0]["change"]["sequence"], 2);
    let count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM sync_changes")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(count, 1);

    let mut deleted_change = change(2, "dG9tYnN0b25l");
    deleted_change["deleted"] = json!(true);
    let (deleted_status, deleted) =
        push(&app, second_token, "delete-note", json!([deleted_change])).await;
    assert_eq!(deleted_status, StatusCode::OK, "{deleted}");
    assert_eq!(deleted["results"][0]["change"]["deleted"], true);
    assert_eq!(deleted["results"][0]["change"]["version"], 3);

    let mut missing_change = change(1, "bWlzc2luZw");
    missing_change["entityId"] = json!("missing-note");
    let (missing_status, missing) =
        push(&app, second_token, "missing-note", json!([missing_change])).await;
    assert_eq!(missing_status, StatusCode::OK, "{missing}");
    assert_eq!(missing["results"][0]["status"], "conflict");
    assert!(missing["results"][0]["current"].is_null());

    let (invalid_status, _) = push(
        &app,
        second_token,
        "invalid-base64",
        json!([change(3, "not base64!")]),
    )
    .await;
    assert_eq!(invalid_status, StatusCode::UNPROCESSABLE_ENTITY);
    pool.close().await;
}

#[tokio::test]
async fn concurrent_identical_pushes_share_one_receipt() {
    let (app, pool) = test_app().await;
    let registration = register(&app, "concurrent-sync@example.com", "Desktop").await;
    let token = registration["accessToken"].as_str().unwrap();
    let (first, second) = tokio::join!(
        push(
            &app,
            token,
            "same-intent",
            json!([change(0, "ZW5jcnlwdGVk")])
        ),
        push(
            &app,
            token,
            "same-intent",
            json!([change(0, "ZW5jcnlwdGVk")])
        )
    );
    assert_eq!(first.0, StatusCode::OK);
    assert_eq!(second.0, StatusCode::OK);
    assert_eq!(first.1, second.1);
    let receipts: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM mutation_receipts")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(receipts, 1);
    pool.close().await;
}
