pub mod ai;
pub mod auth;
pub mod decks;
pub mod folders;
pub mod mcp;
pub mod media;
pub mod notes;
pub mod notifications;
pub mod reviews;
pub mod settings;
pub mod sync;
pub mod transfer;

use crate::error::AppError;

pub fn result<T>(value: Result<T, AppError>) -> Result<T, String> {
    value.map_err(|error| error.to_string())
}
