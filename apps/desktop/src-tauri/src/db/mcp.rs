use super::settings::set_value;
use super::Db;
use crate::error::AppError;
use crate::models::McpConfig;

const ENABLED: &str = "mcp_enabled";
const PORT: &str = "mcp_port";
const ALLOW_DELETE: &str = "mcp_allow_delete";
const DEFAULT_PORT: u16 = 4723;

impl Db {
    pub fn mcp_config(&self) -> Result<McpConfig, AppError> {
        let values = self.settings_map()?;
        Ok(McpConfig {
            enabled: values.get(ENABLED).is_some_and(|value| value == "true"),
            port: values
                .get(PORT)
                .and_then(|value| value.parse().ok())
                .unwrap_or(DEFAULT_PORT),
            allow_delete: values
                .get(ALLOW_DELETE)
                .is_some_and(|value| value == "true"),
        })
    }

    pub fn set_mcp_config(&self, config: &McpConfig) -> Result<(), AppError> {
        if config.port < 1024 {
            return Err(AppError::Message(
                "Der Port muss zwischen 1024 und 65535 liegen.".into(),
            ));
        }
        let tx = self.conn.unchecked_transaction()?;
        set_value(&tx, ENABLED, &config.enabled.to_string())?;
        set_value(&tx, PORT, &config.port.to_string())?;
        set_value(&tx, ALLOW_DELETE, &config.allow_delete.to_string())?;
        Ok(tx.commit()?)
    }
}
