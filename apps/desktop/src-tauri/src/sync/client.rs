use crate::error::AppError;
use serde::{de::DeserializeOwned, Deserialize, Serialize};
use serde_json::{json, Value};

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncChangeInput {
    pub entity_id: String,
    pub entity_type: String,
    pub base_version: i64,
    pub algorithm: String,
    pub ciphertext: String,
    pub nonce: String,
    pub key_version: i64,
    pub schema_version: i64,
    pub deleted: bool,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncChange {
    pub entity_id: String,
    pub entity_type: String,
    pub version: i64,
    pub algorithm: String,
    pub ciphertext: String,
    pub nonce: String,
    pub key_version: i64,
    pub schema_version: i64,
    pub deleted: bool,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PullPage {
    pub changes: Vec<SyncChange>,
    pub next_cursor: String,
    pub has_more: bool,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PushResult {
    #[serde(default)]
    pub entity_id: String,
    #[serde(default)]
    pub entity_type: String,
    pub status: String,
    pub change: Option<SyncChange>,
    pub current: Option<SyncChange>,
}

#[derive(Deserialize)]
struct PushResponse {
    results: Vec<PushResult>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ContentKeyResponse {
    wrapped_content_key: Option<String>,
}

/// Authenticated calls to the sync endpoints.
pub struct SyncClient {
    http: reqwest::Client,
    base_url: String,
    access_token: String,
}

impl SyncClient {
    pub fn new(base_url: &str, access_token: String) -> Self {
        Self {
            http: super::http::client(),
            base_url: base_url.trim_end_matches('/').into(),
            access_token,
        }
    }

    pub async fn pull(&self, cursor: Option<&str>) -> Result<PullPage, AppError> {
        self.post("pull", json!({ "cursor": cursor }), None).await
    }

    pub async fn push(&self, change: SyncChangeInput) -> Result<PushResult, AppError> {
        let response: PushResponse = self
            .post(
                "push",
                json!({ "changes": [change] }),
                Some(uuid::Uuid::new_v4().to_string()),
            )
            .await?;
        response
            .results
            .into_iter()
            .next()
            .ok_or_else(|| AppError::Message("Leere Antwort vom Sync-Server.".into()))
    }

    pub async fn push_batch(
        &self,
        changes: Vec<SyncChangeInput>,
    ) -> Result<Vec<PushResult>, AppError> {
        let response: PushResponse = self
            .post(
                "push",
                json!({ "changes": changes }),
                Some(uuid::Uuid::new_v4().to_string()),
            )
            .await?;
        Ok(response.results)
    }

    pub async fn wrapped_content_key(&self) -> Result<Option<String>, AppError> {
        let response = self
            .http
            .get(format!("{}/v1/account/content-key", self.base_url))
            .bearer_auth(&self.access_token)
            .send()
            .await?;
        let body: ContentKeyResponse = read(response).await?;
        Ok(body.wrapped_content_key)
    }

    /// Returns false when the account already has a wrapped key.
    pub async fn store_wrapped_content_key(&self, wrapped: &str) -> Result<bool, AppError> {
        let response = self
            .http
            .put(format!("{}/v1/account/content-key", self.base_url))
            .bearer_auth(&self.access_token)
            .json(&json!({ "wrappedContentKey": wrapped }))
            .send()
            .await?;
        if response.status() == reqwest::StatusCode::CONFLICT {
            return Ok(false);
        }
        if response.status().is_success() {
            return Ok(true);
        }
        Err(AppError::Message(format!(
            "Sync-Server: HTTP {}",
            response.status()
        )))
    }

    async fn post<T: DeserializeOwned>(
        &self,
        path: &str,
        body: Value,
        idempotency_key: Option<String>,
    ) -> Result<T, AppError> {
        let mut request = self
            .http
            .post(format!("{}/v1/sync/{path}", self.base_url))
            .bearer_auth(&self.access_token)
            .json(&body);
        if let Some(key) = idempotency_key {
            request = request.header("idempotency-key", key);
        }
        read(request.send().await?).await
    }
}

async fn read<T: DeserializeOwned>(response: reqwest::Response) -> Result<T, AppError> {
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
            .unwrap_or_else(|| format!("HTTP {status}"));
        return Err(AppError::Message(format!("Sync-Server: {message}")));
    }
    Ok(serde_json::from_str(&body)?)
}
