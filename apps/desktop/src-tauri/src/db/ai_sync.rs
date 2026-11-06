use super::settings::{set_value, AI_CONFIG_CHANGED_AT};
use super::{now, Db};
use crate::error::AppError;
use rusqlite::params;

const CURSOR: &str = "ai_sync_cursor";
const VERSION: &str = "ai_sync_version";

/// Where the AI configuration sync stands on this device. It runs apart from
/// the library sync and keeps its own pull cursor.
#[derive(Debug, Clone, PartialEq)]
pub struct AiSyncState {
    pub cursor: Option<String>,
    pub version: i64,
    pub changed_at: Option<i64>,
}

impl Db {
    pub fn ai_sync_state(&self) -> Result<AiSyncState, AppError> {
        let values = self.settings_map()?;
        Ok(AiSyncState {
            cursor: values.get(CURSOR).cloned(),
            version: values
                .get(VERSION)
                .and_then(|value| value.parse().ok())
                .unwrap_or(0),
            changed_at: values
                .get(AI_CONFIG_CHANGED_AT)
                .and_then(|value| value.parse().ok()),
        })
    }

    pub fn mark_ai_config_changed(&self) -> Result<(), AppError> {
        set_value(&self.conn, AI_CONFIG_CHANGED_AT, &now().to_string())
    }

    /// Stores the remote AI configuration. Only the non-secret fields live in
    /// SQLite; the API key goes to the keychain.
    pub fn apply_ai_config(
        &self,
        base_url: &str,
        model: &str,
        prompt: &str,
    ) -> Result<(), AppError> {
        let tx = self.conn.unchecked_transaction()?;
        set_value(&tx, "ai_base_url", base_url.trim_end_matches('/'))?;
        set_value(&tx, "ai_model", model)?;
        set_value(&tx, "ai_prompt", prompt)?;
        tx.commit()?;
        Ok(())
    }

    /// Saves the sync progress. The change marker is cleared only if it is still
    /// `uploaded`, so an edit made while syncing is uploaded next time.
    pub fn finish_ai_sync(
        &self,
        cursor: Option<&str>,
        version: i64,
        uploaded: Option<i64>,
    ) -> Result<(), AppError> {
        let tx = self.conn.unchecked_transaction()?;
        if let Some(cursor) = cursor {
            set_value(&tx, CURSOR, cursor)?;
        }
        set_value(&tx, VERSION, &version.to_string())?;
        if let Some(uploaded) = uploaded {
            tx.execute(
                "DELETE FROM settings WHERE key = ?1 AND value = ?2",
                params![AI_CONFIG_CHANGED_AT, uploaded.to_string()],
            )?;
        }
        tx.commit()?;
        Ok(())
    }

    /// Forgets the account-specific progress, e.g. after signing out.
    pub fn reset_ai_sync(&self) -> Result<(), AppError> {
        self.conn.execute(
            "DELETE FROM settings WHERE key IN (?1, ?2)",
            params![CURSOR, VERSION],
        )?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::Settings;

    fn db() -> (tempfile::TempDir, Db) {
        let directory = tempfile::tempdir().unwrap();
        let db = Db::new(
            directory.path().join("test.db"),
            directory.path().join("media"),
        )
        .unwrap();
        (directory, db)
    }

    fn with_model(settings: Settings, model: &str) -> Settings {
        Settings {
            ai_model: model.into(),
            ..settings
        }
    }

    #[test]
    fn the_connection_choice_is_remembered_and_can_be_cleared() {
        let (_directory, db) = db();
        assert_eq!(db.connection_mode().unwrap(), None);
        db.set_connection_mode(Some("offline")).unwrap();
        assert_eq!(db.connection_mode().unwrap().as_deref(), Some("offline"));
        assert!(db.set_connection_mode(Some("other")).is_err());
        db.set_connection_mode(None).unwrap();
        assert_eq!(db.connection_mode().unwrap(), None);
    }

    #[test]
    fn changing_ai_settings_marks_them_for_upload() {
        let (_directory, db) = db();
        let settings = db.settings().unwrap();
        db.update_settings(settings.clone()).unwrap();
        assert_eq!(db.ai_sync_state().unwrap().changed_at, None);

        db.update_settings(with_model(settings, "gpt-5")).unwrap();

        assert!(db.ai_sync_state().unwrap().changed_at.is_some());
    }

    #[test]
    fn an_edit_during_sync_stays_marked() {
        let (_directory, db) = db();
        db.mark_ai_config_changed().unwrap();
        let uploaded = db.ai_sync_state().unwrap().changed_at;
        set_value(&db.conn, AI_CONFIG_CHANGED_AT, "99999999999999").unwrap();

        db.finish_ai_sync(Some("cursor"), 3, uploaded).unwrap();

        let state = db.ai_sync_state().unwrap();
        assert_eq!(state.cursor.as_deref(), Some("cursor"));
        assert_eq!(state.version, 3);
        assert_eq!(state.changed_at, Some(99_999_999_999_999));
        db.finish_ai_sync(None, 4, state.changed_at).unwrap();
        assert_eq!(db.ai_sync_state().unwrap().changed_at, None);
    }
}
