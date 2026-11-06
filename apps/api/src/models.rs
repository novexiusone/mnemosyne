use serde::{Deserialize, Serialize};

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CredentialsInput {
    pub email: String,
    pub password: String,
    pub device_name: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RefreshInput {
    pub refresh_token: String,
}

#[derive(Deserialize)]
pub struct EmailInput {
    pub email: String,
}

#[derive(Deserialize)]
pub struct TokenInput {
    pub token: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ResetPasswordInput {
    pub token: String,
    pub new_password: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ChangePasswordInput {
    pub current_password: String,
    pub new_password: String,
    pub wrapped_content_key: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ContentKeyInput {
    pub wrapped_content_key: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ContentKeyResponse {
    pub wrapped_content_key: Option<String>,
}

#[derive(Deserialize)]
pub struct PasswordInput {
    pub password: String,
}

#[derive(Serialize)]
pub struct MessageResponse {
    pub message: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct UserResponse {
    pub id: String,
    pub email: String,
    pub email_verified: bool,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DeviceResponse {
    pub id: String,
    pub name: String,
    pub created_at: i64,
    pub last_used_at: i64,
    pub is_current: bool,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SessionResponse {
    pub user: UserResponse,
    pub device: DeviceResponse,
    pub access_token: String,
    pub access_token_expires_at: i64,
    pub refresh_token: String,
}

#[derive(Serialize)]
pub struct DeviceListResponse {
    pub devices: Vec<DeviceResponse>,
}

#[derive(Clone)]
pub struct AuthenticatedDevice {
    pub user_id: String,
    pub device_id: String,
    pub session_id: String,
}

#[derive(Clone, Deserialize, Serialize)]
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

#[derive(Deserialize, Serialize)]
pub struct PushInput {
    pub changes: Vec<SyncChangeInput>,
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncChange {
    pub entity_id: String,
    pub entity_type: String,
    pub version: i64,
    pub sequence: i64,
    pub algorithm: String,
    pub ciphertext: String,
    pub nonce: String,
    pub key_version: i64,
    pub schema_version: i64,
    pub deleted: bool,
    pub updated_at: i64,
}

#[derive(Clone, Copy, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum PushStatus {
    Applied,
    Conflict,
}

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PushResult {
    pub entity_id: String,
    pub entity_type: String,
    pub status: PushStatus,
    pub change: Option<SyncChange>,
    pub current: Option<SyncChange>,
}

#[derive(Deserialize, Serialize)]
pub struct PushResponse {
    pub results: Vec<PushResult>,
}

#[derive(Deserialize)]
pub struct PullInput {
    pub cursor: Option<String>,
    pub limit: Option<u32>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PullResponse {
    pub changes: Vec<SyncChange>,
    pub next_cursor: String,
    pub has_more: bool,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncLimitsResponse {
    pub max_batch_size: usize,
    pub max_ciphertext_bytes: usize,
    pub default_pull_limit: u32,
    pub max_pull_limit: u32,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncStatusResponse {
    pub latest_sequence: i64,
    pub limits: SyncLimitsResponse,
}

#[derive(Serialize)]
pub struct HealthResponse {
    pub status: &'static str,
}
