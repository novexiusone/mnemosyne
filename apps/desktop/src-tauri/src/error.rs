use thiserror::Error;

#[derive(Debug, Error)]
pub enum AppError {
    #[error("Datenbankfehler: {0}")]
    Database(#[from] rusqlite::Error),
    #[error("Dateifehler: {0}")]
    Io(#[from] std::io::Error),
    #[error("Ungültige Daten: {0}")]
    Json(#[from] serde_json::Error),
    #[error("APKG-Archivfehler: {0}")]
    Zip(#[from] zip::result::ZipError),
    #[error("CSV-Fehler: {0}")]
    Csv(#[from] csv::Error),
    #[error("{}", network_message(.0))]
    Network(#[from] reqwest::Error),
    #[error("Schlüsselbundfehler: {0}")]
    Keyring(#[from] keyring::Error),
    #[error("Interner Validierungsfehler: {0}")]
    Regex(#[from] regex::Error),
    #[error("{0}")]
    Message(String),
}

fn network_message(error: &reqwest::Error) -> String {
    if error.is_connect() || error.is_timeout() {
        "Der Server ist nicht erreichbar.".into()
    } else {
        format!("Netzwerkfehler: {error}")
    }
}

impl From<AppError> for String {
    fn from(value: AppError) -> Self {
        value.to_string()
    }
}

impl From<&str> for AppError {
    fn from(value: &str) -> Self {
        Self::Message(value.to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::AppError;
    use crate::sync::http;

    #[test]
    fn a_stopped_server_reads_as_unreachable() {
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let address = listener.local_addr().unwrap();
        drop(listener);
        let error = tauri::async_runtime::block_on(async move {
            http::client().get(format!("http://{address}")).send().await
        })
        .unwrap_err();
        assert_eq!(
            AppError::from(error).to_string(),
            "Der Server ist nicht erreichbar."
        );
    }
}
