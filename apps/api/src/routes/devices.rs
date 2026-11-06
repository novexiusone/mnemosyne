use crate::{app::AppState, auth, error::ApiError, models::DeviceListResponse};
use axum::{
    extract::{Path, State},
    http::{HeaderMap, StatusCode},
    Json,
};

pub async fn list(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<DeviceListResponse>, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    auth::list_devices(&state.pool, device).await
}

pub async fn revoke(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(device_id): Path<String>,
) -> Result<StatusCode, ApiError> {
    let device = auth::authenticate(&state.pool, &headers).await?;
    auth::revoke_device(&state.pool, device, &device_id).await
}
