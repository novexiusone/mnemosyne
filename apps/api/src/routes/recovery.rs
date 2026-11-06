use crate::{
    app::AppState,
    error::ApiError,
    models::{EmailInput, MessageResponse, ResetPasswordInput, TokenInput},
    recovery,
};
use axum::{
    extract::{Query, State},
    http::{header::CONTENT_TYPE, StatusCode},
    response::{IntoResponse, Response},
    Json,
};

pub async fn resend_verification(
    State(state): State<AppState>,
    crate::json::ApiJson(input): crate::json::ApiJson<EmailInput>,
) -> Result<Response, ApiError> {
    Ok(
        recovery::resend_verification(&state.pool, &state.config, &state.email, input.email)
            .await?
            .into_response(),
    )
}

pub async fn confirm_verification(
    State(state): State<AppState>,
    crate::json::ApiJson(input): crate::json::ApiJson<TokenInput>,
) -> Result<Json<MessageResponse>, ApiError> {
    recovery::confirm_verification(&state.pool, input.token).await
}

/// The link from the verification email; answers in plain text because the
/// API serves no web pages.
pub async fn confirm_verification_link(
    State(state): State<AppState>,
    Query(input): Query<TokenInput>,
) -> Response {
    let (status, message) = match recovery::confirm_verification(&state.pool, input.token).await {
        Ok(_) => (
            StatusCode::OK,
            "Your email is verified. You can now sign in in the Mnemosyne app.",
        ),
        Err(error) if error.status == StatusCode::UNAUTHORIZED => (
            StatusCode::BAD_REQUEST,
            "This verification link is invalid or has expired. Request a new one in the app.",
        ),
        Err(_) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            "Your email could not be verified. Please try again later.",
        ),
    };
    (
        status,
        [(CONTENT_TYPE, "text/plain; charset=utf-8")],
        message,
    )
        .into_response()
}

pub async fn request_password_reset(
    State(state): State<AppState>,
    crate::json::ApiJson(input): crate::json::ApiJson<EmailInput>,
) -> Result<Response, ApiError> {
    Ok(
        recovery::request_password_reset(&state.pool, &state.config, &state.email, input.email)
            .await?
            .into_response(),
    )
}

pub async fn confirm_password_reset(
    State(state): State<AppState>,
    crate::json::ApiJson(input): crate::json::ApiJson<ResetPasswordInput>,
) -> Result<Json<MessageResponse>, ApiError> {
    recovery::confirm_password_reset(&state.pool, input.token, input.new_password).await
}
