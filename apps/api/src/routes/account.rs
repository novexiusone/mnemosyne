use crate::{
    account,
    app::AppState,
    auth,
    error::ApiError,
    json::ApiJson,
    models::{ChangePasswordInput, ContentKeyInput, ContentKeyResponse, PasswordInput},
};
use axum::{
    extract::State,
    http::{HeaderMap, StatusCode},
    Json,
};

pub async fn change_password(
    State(state): State<AppState>,
    headers: HeaderMap,
    ApiJson(input): ApiJson<ChangePasswordInput>,
) -> Result<StatusCode, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    account::change_password(&state.pool, device, input).await
}

pub async fn delete(
    State(state): State<AppState>,
    headers: HeaderMap,
    ApiJson(input): ApiJson<PasswordInput>,
) -> Result<StatusCode, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    account::delete(&state.pool, device, input).await
}

pub async fn content_key(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<ContentKeyResponse>, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    account::content_key(&state.pool, device).await
}

pub async fn store_content_key(
    State(state): State<AppState>,
    headers: HeaderMap,
    ApiJson(input): ApiJson<ContentKeyInput>,
) -> Result<StatusCode, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    account::store_content_key(&state.pool, device, input).await
}
