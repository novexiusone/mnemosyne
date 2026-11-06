use super::{now, Db};
use crate::error::AppError;
use crate::models::Settings;
use rusqlite::{params, Connection};
use std::collections::HashMap;

/// When the AI configuration last changed on this device and still has to be
/// uploaded; see `db::ai_sync`.
pub(super) const AI_CONFIG_CHANGED_AT: &str = "ai_config_changed_at";
const MAX_AI_PROMPT_CHARS: usize = 4000;
const CONNECTION_MODE: &str = "connection_mode";

impl Db {
    pub fn settings(&self) -> Result<Settings, AppError> {
        let values = self.settings_map()?;
        Ok(Settings {
            new_cards_per_day: number(&values, "new_cards_per_day", 20),
            desired_retention: values
                .get("desired_retention")
                .and_then(|v| v.parse().ok())
                .unwrap_or(0.9),
            theme: values
                .get("theme")
                .cloned()
                .unwrap_or_else(|| "light".into()),
            language: values
                .get("language")
                .cloned()
                .unwrap_or_else(|| "de".into()),
            ai_base_url: values
                .get("ai_base_url")
                .cloned()
                .unwrap_or_else(|| "https://api.openai.com/v1".into()),
            ai_model: values
                .get("ai_model")
                .cloned()
                .unwrap_or_else(|| "gpt-4o-mini".into()),
            ai_prompt: values.get("ai_prompt").cloned().unwrap_or_default(),
            sync_base_url: values
                .get("sync_base_url")
                .cloned()
                .unwrap_or_else(|| "http://127.0.0.1:4100".into()),
            notifications_enabled: boolean(&values, "notifications_enabled"),
            notification_hour: number(&values, "notification_hour", 18),
            notification_minute: number(&values, "notification_minute", 0),
            notification_skip_weekends: boolean(&values, "notification_skip_weekends"),
        })
    }

    pub fn update_settings(&self, settings: Settings) -> Result<Settings, AppError> {
        if !(0.5..=0.99).contains(&settings.desired_retention) {
            return Err(AppError::Message(
                "Ziel-Retention muss zwischen 50 und 99 Prozent liegen.".into(),
            ));
        }
        if !["de", "en"].contains(&settings.language.as_str()) {
            return Err(AppError::Message("Nicht unterstützte Sprache.".into()));
        }
        if !(0..=23).contains(&settings.notification_hour)
            || !(0..=59).contains(&settings.notification_minute)
        {
            return Err(AppError::Message("Ungültige Erinnerungszeit.".into()));
        }
        if settings.ai_prompt.chars().count() > MAX_AI_PROMPT_CHARS {
            return Err(AppError::Message(
                "Die eigenen KI-Anweisungen dürfen höchstens 4000 Zeichen lang sein.".into(),
            ));
        }
        let previous = self.settings()?;
        let ai_changed = previous.ai_base_url != settings.ai_base_url.trim_end_matches('/')
            || previous.ai_model != settings.ai_model
            || previous.ai_prompt != settings.ai_prompt.trim();
        let values = [
            (
                "new_cards_per_day",
                settings.new_cards_per_day.clamp(0, 9999).to_string(),
            ),
            ("desired_retention", settings.desired_retention.to_string()),
            ("theme", settings.theme),
            ("language", settings.language),
            (
                "ai_base_url",
                settings.ai_base_url.trim_end_matches('/').to_string(),
            ),
            ("ai_model", settings.ai_model),
            ("ai_prompt", settings.ai_prompt.trim().to_string()),
            ("sync_base_url", settings.sync_base_url),
            (
                "notifications_enabled",
                settings.notifications_enabled.to_string(),
            ),
            ("notification_hour", settings.notification_hour.to_string()),
            (
                "notification_minute",
                settings.notification_minute.to_string(),
            ),
            (
                "notification_skip_weekends",
                settings.notification_skip_weekends.to_string(),
            ),
        ];
        let tx = self.conn.unchecked_transaction()?;
        for (key, value) in values {
            set_value(&tx, key, &value)?;
        }
        if ai_changed {
            set_value(&tx, AI_CONFIG_CHANGED_AT, &now().to_string())?;
        }
        tx.commit()?;
        self.settings()
    }

    /// How the user chose to use the app: `account`, `offline`, or `None`
    /// until they have decided on the welcome screen.
    pub fn connection_mode(&self) -> Result<Option<String>, AppError> {
        Ok(self.settings_map()?.remove(CONNECTION_MODE))
    }

    pub fn set_connection_mode(&self, mode: Option<&str>) -> Result<(), AppError> {
        match mode {
            Some(mode @ ("account" | "offline")) => set_value(&self.conn, CONNECTION_MODE, mode),
            Some(_) => Err(AppError::Message(
                "Nicht unterstützter Verbindungsmodus.".into(),
            )),
            None => {
                self.conn.execute(
                    "DELETE FROM settings WHERE key = ?1",
                    params![CONNECTION_MODE],
                )?;
                Ok(())
            }
        }
    }

    pub(super) fn settings_map(&self) -> Result<HashMap<String, String>, AppError> {
        let mut statement = self.conn.prepare("SELECT key,value FROM settings")?;
        let values = statement
            .query_map([], |row| {
                Ok((row.get::<_, String>(0)?, row.get::<_, String>(1)?))
            })?
            .collect::<Result<HashMap<_, _>, _>>()?;
        Ok(values)
    }
}

fn number(values: &HashMap<String, String>, key: &str, fallback: i64) -> i64 {
    values
        .get(key)
        .and_then(|value| value.parse().ok())
        .unwrap_or(fallback)
}

fn boolean(values: &HashMap<String, String>, key: &str) -> bool {
    values.get(key).is_some_and(|value| value == "true")
}

pub(super) fn set_value(conn: &Connection, key: &str, value: &str) -> Result<(), AppError> {
    conn.execute(
        "INSERT INTO settings(key,value) VALUES(?1,?2) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
        params![key, value],
    )?;
    Ok(())
}
