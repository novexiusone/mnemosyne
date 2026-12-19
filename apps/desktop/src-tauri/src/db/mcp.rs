use super::settings::set_value;
use super::Db;
use crate::error::AppError;
use crate::models::{McpConfig, McpPermission};

const ENABLED: &str = "mcp_enabled";
const PORT: &str = "mcp_port";
const PERMISSIONS: &str = "mcp_permissions";
const DEFAULT_PORT: u16 = 4723;

/// Everything but deleting, until the user chooses otherwise.
pub const DEFAULT_PERMISSIONS: [McpPermission; 10] = [
    McpPermission::ReadDecks,
    McpPermission::CreateDecks,
    McpPermission::UpdateDecks,
    McpPermission::ReadFolders,
    McpPermission::CreateFolders,
    McpPermission::UpdateFolders,
    McpPermission::ReadCards,
    McpPermission::CreateCards,
    McpPermission::UpdateCards,
    McpPermission::ReadStatistics,
];

impl Db {
    pub fn mcp_config(&self) -> Result<McpConfig, AppError> {
        let values = self.settings_map()?;
        Ok(McpConfig {
            enabled: values.get(ENABLED).is_some_and(|value| value == "true"),
            port: values
                .get(PORT)
                .and_then(|value| value.parse().ok())
                .unwrap_or(DEFAULT_PORT),
            // An unreadable list allows nothing rather than falling back to the defaults.
            permissions: values
                .get(PERMISSIONS)
                .map_or(DEFAULT_PERMISSIONS.to_vec(), |value| {
                    serde_json::from_str(value).unwrap_or_default()
                }),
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
        set_value(
            &tx,
            PERMISSIONS,
            &serde_json::to_string(&config.permissions)?,
        )?;
        Ok(tx.commit()?)
    }
}
