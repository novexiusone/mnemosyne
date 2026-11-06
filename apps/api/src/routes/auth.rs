use crate::{
    app::AppState,
    auth,
    error::ApiError,
    models::{CredentialsInput, RefreshInput, SessionResponse},
};
use axum::{
    extract::State,
    http::{HeaderMap, StatusCode},
    response::Response,
    Json,
};

pub async fn register(
    State(state): State<AppState>,
    crate::json::ApiJson(input): crate::json::ApiJson<CredentialsInput>,
) -> Result<Response, ApiError> {
    auth::register(&state.pool, &state.config, &state.email, input).await
}

pub async fn login(
    State(state): State<AppState>,
    crate::json::ApiJson(input): crate::json::ApiJson<CredentialsInput>,
) -> Result<Json<SessionResponse>, ApiError> {
    auth::login(&state.pool, &state.config, input).await
}

pub async fn refresh(
    State(state): State<AppState>,
    crate::json::ApiJson(input): crate::json::ApiJson<RefreshInput>,
) -> Result<Json<SessionResponse>, ApiError> {
    auth::refresh(&state.pool, &state.config, input.refresh_token).await
}

pub async fn logout(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<StatusCode, ApiError> {
    auth::logout(&state.pool, &headers).await
}
