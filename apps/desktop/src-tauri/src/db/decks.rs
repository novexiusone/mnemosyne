use super::shared::{create_deck_tx, map_deck, now, validate_deck};
use super::Db;
use crate::error::AppError;
use crate::models::{Deck, DeckInput};
use rusqlite::{params, OptionalExtension};

impl Db {
    pub fn list_decks(&self) -> Result<Vec<Deck>, AppError> {
        let mut statement = self.conn.prepare(
            r#"SELECT d.id, d.name, d.description, d.favorite, d.new_cards_per_day,
                      d.created_at, d.updated_at,
                      COALESCE(SUM(CASE WHEN c.state = 0 AND c.due <= ?1 THEN 1 ELSE 0 END), 0),
                      COALESCE(SUM(CASE WHEN c.state IN (1, 3) AND c.due <= ?1 THEN 1 ELSE 0 END), 0),
                      COALESCE(SUM(CASE WHEN c.state = 2 AND c.due <= ?1 THEN 1 ELSE 0 END), 0),
                      COUNT(c.id), d.folder_id, d.icon, d.position
               FROM decks d
               LEFT JOIN cards c ON c.deck_id = d.id AND c.deleted_at IS NULL
               LEFT JOIN notes n ON n.id = c.note_id AND n.deleted_at IS NULL
               WHERE d.deleted_at IS NULL AND (c.id IS NULL OR n.id IS NOT NULL)
               GROUP BY d.id
               ORDER BY d.favorite DESC, d.position, d.name COLLATE NOCASE"#,
        )?;
        let decks = statement
            .query_map([now()], map_deck)?
            .collect::<Result<Vec<_>, _>>()?;
        Ok(decks)
    }

    pub fn create_deck(&self, input: DeckInput) -> Result<Deck, AppError> {
        let tx = self.conn.unchecked_transaction()?;
        let id = create_deck_tx(&tx, &input)?;
        tx.commit()?;
        self.deck(&id)
    }

    pub fn update_deck(&self, id: &str, input: DeckInput) -> Result<Deck, AppError> {
        validate_deck(&input)?;
        let current_folder: Option<String> = self
            .conn
            .query_row(
                "SELECT folder_id FROM decks WHERE id=?1 AND deleted_at IS NULL",
                [id],
                |row| row.get(0),
            )
            .optional()?
            .flatten();
        let current_position: i64 = self
            .conn
            .query_row(
                "SELECT position FROM decks WHERE id=?1 AND deleted_at IS NULL",
                [id],
                |row| row.get(0),
            )
            .optional()?
            .unwrap_or(0);
        let position = if current_folder == input.folder_id {
            current_position
        } else {
            self.conn.query_row(
                "SELECT COALESCE(MAX(position), -1) + 1 FROM decks WHERE folder_id IS ?1 AND deleted_at IS NULL",
                [&input.folder_id],
                |row| row.get(0),
            )?
        };
        self.conn.execute(
            "UPDATE decks SET name=?1, description=?2, favorite=?3, new_cards_per_day=?4, updated_at=?5, folder_id=?6, icon=?7, position=?8 WHERE id=?9 AND deleted_at IS NULL",
            params![input.name.trim(), input.description.unwrap_or_default().trim(), input.favorite.unwrap_or(false) as i64,
                    input.new_cards_per_day.unwrap_or(20).clamp(0, 9999), now(), input.folder_id,
                    input.icon.unwrap_or_default(), position, id],
        )?;
        self.deck(id)
    }

    pub fn delete_deck(&self, id: &str) -> Result<(), AppError> {
        let timestamp = now();
        let tx = self.conn.unchecked_transaction()?;
        tx.execute(
            "UPDATE decks SET deleted_at=?1 WHERE id=?2",
            params![timestamp, id],
        )?;
        tx.execute(
            "UPDATE notes SET deleted_at=?1 WHERE deck_id=?2",
            params![timestamp, id],
        )?;
        tx.execute(
            "UPDATE cards SET deleted_at=?1 WHERE deck_id=?2",
            params![timestamp, id],
        )?;
        tx.commit()?;
        Ok(())
    }

    pub fn reorder_decks(
        &self,
        folder_id: Option<String>,
        ids: Vec<String>,
    ) -> Result<(), AppError> {
        let tx = self.conn.unchecked_transaction()?;
        for (position, id) in ids.iter().enumerate() {
            tx.execute(
                "UPDATE decks SET position=?1, updated_at=?2 WHERE id=?3 AND folder_id IS ?4 AND deleted_at IS NULL",
                params![position as i64, now(), id, folder_id],
            )?;
        }
        tx.commit()?;
        Ok(())
    }

    pub(super) fn deck(&self, id: &str) -> Result<Deck, AppError> {
        self.list_decks()?
            .into_iter()
            .find(|deck| deck.id == id)
            .ok_or_else(|| AppError::Message("Deck nicht gefunden.".into()))
    }
}
