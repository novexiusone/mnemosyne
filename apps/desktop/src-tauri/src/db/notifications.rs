use super::Db;
use crate::error::AppError;
use crate::models::{NotificationDigest, NotificationState};
use rusqlite::{params, OptionalExtension};

impl Db {
    pub fn notification_digest(&self, now: i64) -> Result<NotificationDigest, AppError> {
        let horizon = now + 86_400_000;
        let (due_count, deck_count) = self.conn.query_row(
            r#"SELECT COUNT(*), COUNT(DISTINCT c.deck_id) FROM cards c
               JOIN notes n ON n.id = c.note_id JOIN decks d ON d.id = c.deck_id
               WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL AND d.deleted_at IS NULL AND c.due <= ?1"#,
            [horizon],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )?;
        Ok(NotificationDigest {
            due_count,
            deck_count,
        })
    }

    pub fn notification_state(&self) -> Result<NotificationState, AppError> {
        self.conn
            .query_row(
                "SELECT scheduled_for, content_hash, request_id FROM notification_state WHERE id = 1",
                [],
                |row| Ok(NotificationState { scheduled_for: row.get(0)?, content_hash: row.get(1)?, request_id: row.get(2)? }),
            )
            .optional()
            .map(|state| state.unwrap_or(NotificationState { scheduled_for: None, content_hash: None, request_id: None }))
            .map_err(Into::into)
    }

    pub fn save_notification_state(
        &self,
        scheduled_for: Option<i64>,
        content_hash: Option<&str>,
        request_id: Option<&str>,
    ) -> Result<(), AppError> {
        self.conn.execute(
            "INSERT INTO notification_state(id, scheduled_for, content_hash, request_id) VALUES (1, ?1, ?2, ?3) ON CONFLICT(id) DO UPDATE SET scheduled_for=excluded.scheduled_for, content_hash=excluded.content_hash, request_id=excluded.request_id",
            params![scheduled_for, content_hash, request_id],
        )?;
        Ok(())
    }
}
