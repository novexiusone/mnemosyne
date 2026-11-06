mod common;

use async_trait::async_trait;
use axum::http::StatusCode;
use common::{request, test_config};
use mnemosyne_api::{app::build_app_with_email, db, email::EmailSender, error::ApiError};
use serde_json::json;
use std::{
    sync::{Arc, Mutex},
    time::Duration,
};
use url::Url;

#[derive(Default)]
struct CaptureEmail {
    messages: Mutex<Vec<(String, String)>>,
}

#[async_trait]
impl EmailSender for CaptureEmail {
    async fn send(&self, to: &str, _subject: &str, body: &str) -> Result<(), ApiError> {
        self.messages
            .lock()
            .unwrap()
            .push((to.to_string(), body.to_string()));
        Ok(())
    }
}

impl CaptureEmail {
    /// Emails are sent in the background; waits until `count` have arrived.
    async fn wait_for(&self, count: usize) -> Vec<(String, String)> {
        for _ in 0..200 {
            let messages = self.messages.lock().unwrap().clone();
            if messages.len() >= count {
                return messages;
            }
            tokio::time::sleep(Duration::from_millis(5)).await;
        }
        panic!("expected {count} emails");
    }
}

fn reset_code(message: &str) -> String {
    message.split("\n\n").nth(1).unwrap().to_string()
}

fn token_from_message(message: &str) -> String {
    let url = message
        .split_whitespace()
        .find(|part| part.starts_with("https://api.example.com/"))
        .unwrap();
    Url::parse(url)
        .unwrap()
        .query_pairs()
        .find(|(key, _)| key == "token")
        .unwrap()
        .1
        .into_owned()
}

#[tokio::test]
async fn email_verification_and_password_reset_use_single_use_public_url_tokens() {
    let pool = db::connect("sqlite::memory:", Duration::from_secs(1))
        .await
        .unwrap();
    let email = Arc::new(CaptureEmail::default());
    let app = build_app_with_email(pool.clone(), test_config_with_verification(), email.clone());
    let (status, _) = request(
        &app,
        "POST",
        "/v1/auth/register",
        json!({"email": "recovery@example.com", "password": "correct-horse-42", "deviceName": "Desktop"}),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::ACCEPTED);
    let verification_token = token_from_message(&email.wait_for(1).await[0].1);
    assert!(verification_token.len() >= 40);

    let (unverified_status, _) = request(
        &app,
        "POST",
        "/v1/auth/login",
        json!({"email": "recovery@example.com", "password": "correct-horse-42", "deviceName": "Desktop"}),
        None,
    )
    .await;
    assert_eq!(unverified_status, StatusCode::FORBIDDEN);
    let (verify_status, _) = request(
        &app,
        "POST",
        "/v1/auth/email-verification/confirm",
        json!({"token": verification_token}),
        None,
    )
    .await;
    assert_eq!(verify_status, StatusCode::OK);
    let (verify_replay_status, _) = request(
        &app,
        "POST",
        "/v1/auth/email-verification/confirm",
        json!({"token": verification_token}),
        None,
    )
    .await;
    assert_eq!(verify_replay_status, StatusCode::UNAUTHORIZED);

    let (login_status, login) = request(
        &app,
        "POST",
        "/v1/auth/login",
        json!({"email": "recovery@example.com", "password": "correct-horse-42", "deviceName": "Desktop"}),
        None,
    )
    .await;
    assert_eq!(login_status, StatusCode::OK, "{login}");
    let (reset_request_status, _) = request(
        &app,
        "POST",
        "/v1/auth/password-reset/request",
        json!({"email": "recovery@example.com"}),
        None,
    )
    .await;
    assert_eq!(reset_request_status, StatusCode::ACCEPTED);
    let reset_token = reset_code(&email.wait_for(2).await[1].1);

    let (reset_status, reset) = request(
        &app,
        "POST",
        "/v1/auth/password-reset/confirm",
        json!({"token": reset_token, "newPassword": "new-correct-horse-42"}),
        None,
    )
    .await;
    assert_eq!(reset_status, StatusCode::OK, "{reset}");
    assert!(reset["message"]
        .as_str()
        .unwrap()
        .contains("still holds the content key"));
    let (old_session_status, _) = request(
        &app,
        "GET",
        "/v1/devices",
        json!(null),
        login["accessToken"].as_str(),
    )
    .await;
    assert_eq!(old_session_status, StatusCode::UNAUTHORIZED);
    let (reset_replay_status, _) = request(
        &app,
        "POST",
        "/v1/auth/password-reset/confirm",
        json!({"token": reset_token, "newPassword": "another-password-42"}),
        None,
    )
    .await;
    assert_eq!(reset_replay_status, StatusCode::UNAUTHORIZED);

    let (unknown_status, _) = request(
        &app,
        "POST",
        "/v1/auth/password-reset/request",
        json!({"email": "unknown@example.com"}),
        None,
    )
    .await;
    assert_eq!(unknown_status, StatusCode::ACCEPTED);
    tokio::time::sleep(Duration::from_millis(50)).await;
    assert_eq!(email.messages.lock().unwrap().len(), 2);
    pool.close().await;
}

#[tokio::test]
async fn registering_a_known_email_answers_like_a_new_one() {
    let pool = db::connect("sqlite::memory:", Duration::from_secs(1))
        .await
        .unwrap();
    let email = Arc::new(CaptureEmail::default());
    let app = build_app_with_email(pool.clone(), test_config_with_verification(), email.clone());
    let credentials = json!({"email": "twice@example.com", "password": "correct-horse-42", "deviceName": "Phone"});

    let (first, first_body) =
        request(&app, "POST", "/v1/auth/register", credentials.clone(), None).await;
    let (second, second_body) =
        request(&app, "POST", "/v1/auth/register", credentials.clone(), None).await;

    assert_eq!(first, StatusCode::ACCEPTED);
    assert_eq!(second, StatusCode::ACCEPTED);
    assert_eq!(first_body, second_body);
    let messages = email.wait_for(2).await;
    let latest_token = token_from_message(&messages[1].1);
    let (verified, _) = request(
        &app,
        "POST",
        "/v1/auth/email-verification/confirm",
        json!({"token": latest_token}),
        None,
    )
    .await;
    assert_eq!(verified, StatusCode::OK);

    let (third, _) = request(&app, "POST", "/v1/auth/register", credentials, None).await;
    assert_eq!(third, StatusCode::ACCEPTED);
    assert!(email.wait_for(3).await[2]
        .1
        .contains("already have an account"));
    pool.close().await;
}

#[tokio::test]
async fn the_verification_link_works_in_a_browser() {
    let pool = db::connect("sqlite::memory:", Duration::from_secs(1))
        .await
        .unwrap();
    let email = Arc::new(CaptureEmail::default());
    let app = build_app_with_email(pool.clone(), test_config_with_verification(), email.clone());
    request(
        &app,
        "POST",
        "/v1/auth/register",
        json!({"email": "link@example.com", "password": "correct-horse-42", "deviceName": "Phone"}),
        None,
    )
    .await;
    let link = email.wait_for(1).await[0]
        .1
        .split_whitespace()
        .find(|part| part.starts_with("https://api.example.com/"))
        .unwrap()
        .replace("https://api.example.com", "");

    let (status, body) = get_text(&app, &link).await;
    assert_eq!(status, StatusCode::OK);
    assert!(body.contains("verified"));
    let (replay, _) = get_text(&app, &link).await;
    assert_eq!(replay, StatusCode::BAD_REQUEST);
    pool.close().await;
}

async fn get_text(app: &axum::Router, path: &str) -> (StatusCode, String) {
    let response = tower::ServiceExt::oneshot(
        app.clone(),
        axum::http::Request::builder()
            .uri(path)
            .body(axum::body::Body::empty())
            .unwrap(),
    )
    .await
    .unwrap();
    let status = response.status();
    let bytes = http_body_util::BodyExt::collect(response.into_body())
        .await
        .unwrap()
        .to_bytes();
    (status, String::from_utf8(bytes.to_vec()).unwrap())
}

fn test_config_with_verification() -> mnemosyne_api::config::Config {
    let mut config = test_config();
    config.email_verification_required = true;
    config
}
