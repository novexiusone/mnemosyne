use crate::{
    app::AppState,
    auth,
    error::ApiError,
    models::{PullInput, PullResponse, PushInput, PushResponse, SyncStatusResponse},
    sync,
};
use axum::{
    extract::State,
    http::{HeaderMap, StatusCode},
    Json,
};

pub async fn push(
    State(state): State<AppState>,
    headers: HeaderMap,
    crate::json::ApiJson(input): crate::json::ApiJson<PushInput>,
) -> Result<Json<PushResponse>, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    let key = headers
        .get("idempotency-key")
        .and_then(|value| value.to_str().ok())
        .ok_or_else(|| {
            ApiError::new(
                StatusCode::BAD_REQUEST,
                "IDEMPOTENCY_KEY_REQUIRED",
                "Idempotency-Key header is required",
            )
        })?;
    let response = sync::push(&state.pool, &state.config, device, key, input).await?;
    Ok(Json(response))
}

pub async fn pull(
    State(state): State<AppState>,
    headers: HeaderMap,
    crate::json::ApiJson(input): crate::json::ApiJson<PullInput>,
) -> Result<Json<PullResponse>, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    Ok(Json(
        sync::pull(&state.pool, &state.config, device, input).await?,
    ))
}

pub async fn status(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<SyncStatusResponse>, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    Ok(Json(
        sync::status(&state.pool, &state.config, device).await?,
    ))
}
