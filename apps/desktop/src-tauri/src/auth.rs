use crate::error::AppError;
use crate::secrets;
use crate::sync::client::SyncClient;
use crate::sync::content_key;
use crate::sync::crypto::ContentKey;
use crate::sync::http;
use crate::sync::password_keys::{self, PasswordKeys};
use serde::{Deserialize, Serialize};
use serde_json::Value;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AuthSession {
    pub user: SessionUser,
    pub device: SessionDevice,
    pub access_token: String,
    pub access_token_expires_at: i64,
    pub refresh_token: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SessionUser {
    pub id: String,
    pub email: String,
    pub email_verified: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SessionDevice {
    pub id: String,
    pub name: String,
    pub created_at: i64,
    pub last_used_at: i64,
    pub is_current: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AuthStatus {
    pub email: String,
    pub device_name: String,
    pub email_verified: bool,
    pub access_token_expires_at: i64,
}

pub async fn register(
    base_url: &str,
    email: &str,
    password: &str,
    device_name: &str,
) -> Result<Option<AuthStatus>, AppError> {
    validate_base_url(base_url)?;
    let keys = derive_keys(email, password).await?;
    let response = http::client()
        .post(format!("{}/v1/auth/register", base_url.trim_end_matches('/')))
        .json(&serde_json::json!({ "email": email.trim(), "password": keys.auth_key, "deviceName": device_name.trim() }))
        .send()
        .await?;
    if response.status() == reqwest::StatusCode::ACCEPTED {
        return Ok(None);
    }
    let session: AuthSession = read_session(response).await?;
    start_session(base_url, &session, &keys).await?;
    Ok(Some(to_status(&session)))
}

pub async fn login(
    base_url: &str,
    email: &str,
    password: &str,
    device_name: &str,
) -> Result<AuthStatus, AppError> {
    validate_base_url(base_url)?;
    let keys = derive_keys(email, password).await?;
    let response = http::client()
        .post(format!("{}/v1/auth/login", base_url.trim_end_matches('/')))
        .json(&serde_json::json!({ "email": email.trim(), "password": keys.auth_key, "deviceName": device_name.trim() }))
        .send()
        .await?;
    let session: AuthSession = read_session(response).await?;
    start_session(base_url, &session, &keys).await?;
    Ok(to_status(&session))
}

async fn derive_keys(email: &str, password: &str) -> Result<PasswordKeys, AppError> {
    let (email, password) = (email.to_string(), password.to_string());
    tauri::async_runtime::spawn_blocking(move || password_keys::derive(&email, &password))
        .await
        .map_err(|error| AppError::Message(error.to_string()))?
}

/// Unlocks the content key before keeping the session: a session without it
/// cannot sync, so it is ended again.
async fn start_session(
    base_url: &str,
    session: &AuthSession,
    keys: &PasswordKeys,
) -> Result<(), AppError> {
    store(session)?;
    let client = SyncClient::new(base_url, session.access_token.clone());
    if let Err(error) = content_key::set_up(&client, &keys.wrapping_key).await {
        let _ = logout(base_url).await;
        return Err(error);
    }
    Ok(())
}

pub fn status() -> Result<Option<AuthStatus>, AppError> {
    Ok(load_usable()?.as_ref().map(to_status))
}

pub async fn refresh_if_needed(base_url: &str) -> Result<Option<AuthStatus>, AppError> {
    let Some(session) = load_usable()? else {
        return Ok(None);
    };
    let now = chrono::Local::now().timestamp_millis();
    if session.access_token_expires_at > now + 60_000 {
        return Ok(Some(to_status(&session)));
    }
    validate_base_url(base_url)?;
    let response = http::client()
        .post(format!(
            "{}/v1/auth/refresh",
            base_url.trim_end_matches('/')
        ))
        .json(&serde_json::json!({ "refreshToken": session.refresh_token }))
        .send()
        .await?;
    let refreshed: AuthSession = read_session(response).await?;
    store(&refreshed)?;
    Ok(Some(to_status(&refreshed)))
}

/// A valid access token, refreshed when it is about to expire; `None` when
/// signed out.
pub async fn access_token(base_url: &str) -> Result<Option<String>, AppError> {
    refresh_if_needed(base_url).await?;
    Ok(load()?.map(|session| session.access_token))
}

/// Ends the session on this device even when the server cannot be reached;
/// the server then lets it expire on its own.
pub async fn logout(base_url: &str) -> Result<(), AppError> {
    if let Some(session) = load()? {
        if validate_base_url(base_url).is_ok() {
            let _ = http::client()
                .post(format!("{}/v1/auth/logout", base_url.trim_end_matches('/')))
                .bearer_auth(&session.access_token)
                .send()
                .await;
        }
    }
    secrets::delete(secrets::SESSION)
}

fn to_status(session: &AuthSession) -> AuthStatus {
    AuthStatus {
        email: session.user.email.clone(),
        device_name: session.device.name.clone(),
        email_verified: session.user.email_verified,
        access_token_expires_at: session.access_token_expires_at,
    }
}

fn store(session: &AuthSession) -> Result<(), AppError> {
    secrets::set(secrets::SESSION, &serde_json::to_string(session)?)
}

/// A session without the content key, e.g. from before keys came from the
/// password, is dropped so that signing in again unlocks the key.
fn load_usable() -> Result<Option<AuthSession>, AppError> {
    let Some(session) = load()? else {
        return Ok(None);
    };
    if ContentKey::stored()?.is_none() {
        secrets::delete(secrets::SESSION)?;
        return Ok(None);
    }
    Ok(Some(session))
}

fn load() -> Result<Option<AuthSession>, AppError> {
    secrets::get(secrets::SESSION)?
        .map(|value| serde_json::from_str(&value).map_err(Into::into))
        .transpose()
}

async fn read_session(response: reqwest::Response) -> Result<AuthSession, AppError> {
    let status = response.status();
    let body = response.text().await?;
    if !status.is_success() {
        let message = serde_json::from_str::<Value>(&body)
            .ok()
            .and_then(|value| {
                value
                    .pointer("/error/message")
                    .and_then(Value::as_str)
                    .map(str::to_string)
            })
            .unwrap_or_else(|| "Die Anmeldung ist fehlgeschlagen.".into());
        return Err(AppError::Message(match status.as_u16() {
            401 => "E-Mail oder Passwort ist falsch.".into(),
            403 => "Bitte bestätige zuerst deine E-Mail-Adresse.".into(),
            409 => "Für diese E-Mail gibt es schon ein Konto.".into(),
            429 => "Zu viele Versuche. Bitte warte einen Moment.".into(),
            _ => message,
        }));
    }
    serde_json::from_str(&body).map_err(Into::into)
}

fn validate_base_url(base_url: &str) -> Result<(), AppError> {
    let url = reqwest::Url::parse(base_url)
        .map_err(|_| AppError::Message("Die Server-Adresse ist ungültig.".into()))?;
    let private = url.host_str().is_some_and(is_private_network_host);
    if url.scheme() != "https" && !(url.scheme() == "http" && private) {
        return Err(AppError::Message(
            "Außerhalb deines Netzwerks braucht der Server eine HTTPS-Adresse.".into(),
        ));
    }
    Ok(())
}

/// This device or a private or link-local IP address.
fn is_private_network_host(host: &str) -> bool {
    matches!(host, "localhost" | "[::1]")
        || host
            .parse::<std::net::Ipv4Addr>()
            .is_ok_and(|ip| ip.is_loopback() || ip.is_private() || ip.is_link_local())
}

#[cfg(test)]
mod tests {
    use super::validate_base_url;

    #[test]
    fn plain_http_is_limited_to_private_networks() {
        for url in [
            "http://localhost:4100",
            "http://127.0.0.1:4100",
            "http://192.168.88.115:4100",
            "http://10.0.0.1",
            "https://example.com",
        ] {
            assert!(validate_base_url(url).is_ok(), "{url}");
        }
        for url in ["http://example.com", "http://8.8.8.8", "ftp://192.168.1.1"] {
            assert!(validate_base_url(url).is_err(), "{url}");
        }
    }
}
