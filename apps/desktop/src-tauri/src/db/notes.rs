use super::shared::{create_deck_tx, insert_note_tx, map_note, new_scheduling, now, validate_note};
use super::Db;
use crate::error::AppError;
use crate::models::{CardSeed, Deck, DeckInput, NoteInput, NoteView};
use rusqlite::{params, OptionalExtension};
use std::collections::HashMap;

impl Db {
    pub fn list_notes(
        &self,
        deck_id: Option<String>,
        query: Option<String>,
    ) -> Result<Vec<NoteView>, AppError> {
        let mut statement = self.conn.prepare(
            r#"SELECT n.id, n.deck_id, d.name, n.kind, n.front, n.back, n.tags, n.created_at, n.updated_at, n.answer_config, n.occlusions,
                      (SELECT COUNT(*) FROM cards c WHERE c.note_id=n.id AND c.deleted_at IS NULL),
                      (SELECT COUNT(*) FROM cards c WHERE c.note_id=n.id AND c.deleted_at IS NULL AND c.due<=?1),
                      n.hint
               FROM notes n JOIN decks d ON d.id=n.deck_id
               WHERE n.deleted_at IS NULL AND d.deleted_at IS NULL ORDER BY n.updated_at DESC"#,
        )?;
        let notes = statement
            .query_map([now()], map_note)?
            .collect::<Result<Vec<_>, _>>()?;
        let needle = query.unwrap_or_default().to_lowercase();
        Ok(notes
            .into_iter()
            .filter(|note| deck_id.as_ref().is_none_or(|id| id == &note.deck_id))
            .filter(|note| {
                needle.trim().is_empty()
                    || note.front.to_lowercase().contains(&needle)
                    || note.back.to_lowercase().contains(&needle)
                    || note.tags.to_lowercase().contains(&needle)
            })
            .collect())
    }

    fn note(&self, id: &str) -> Result<NoteView, AppError> {
        self.list_notes(None, None)?
            .into_iter()
            .find(|note| note.id == id)
            .ok_or_else(|| AppError::Message("Karte wurde nicht gefunden.".into()))
    }

    pub fn create_note(&self, input: NoteInput) -> Result<NoteView, AppError> {
        let cards = validate_note(&input)?
            .into_iter()
            .map(|cloze_index| CardSeed {
                cloze_index,
                scheduling: new_scheduling(now()),
            })
            .collect::<Vec<_>>();
        let tx = self.conn.unchecked_transaction()?;
        let id = insert_note_tx(&tx, &input, &cards)?;
        tx.commit()?;
        self.note(&id)
    }

    pub fn create_notes(&self, inputs: Vec<NoteInput>) -> Result<usize, AppError> {
        let tx = self.conn.unchecked_transaction()?;
        for input in &inputs {
            insert_new_note_tx(&tx, input)?;
        }
        tx.commit()?;
        Ok(inputs.len())
    }

    /// Creates the deck only together with its notes, so a failed save leaves
    /// no empty deck behind.
    pub fn create_deck_with_notes(
        &self,
        deck: DeckInput,
        notes: Vec<NoteInput>,
    ) -> Result<Deck, AppError> {
        let tx = self.conn.unchecked_transaction()?;
        let deck_id = create_deck_tx(&tx, &deck)?;
        for note in notes {
            let note = NoteInput {
                deck_id: deck_id.clone(),
                ..note
            };
            insert_new_note_tx(&tx, &note)?;
        }
        tx.commit()?;
        self.deck(&deck_id)
    }

    pub fn update_note(&self, id: &str, input: NoteInput) -> Result<NoteView, AppError> {
        let indices = validate_note(&input)?;
        let timestamp = now();
        let tx = self.conn.unchecked_transaction()?;
        let exists: Option<i64> = tx
            .query_row(
                "SELECT 1 FROM notes WHERE id=?1 AND deleted_at IS NULL",
                [id],
                |row| row.get(0),
            )
            .optional()?;
        if exists.is_none() {
            return Err(AppError::Message("Karte wurde nicht gefunden.".into()));
        }
        let answer_config = serde_json::to_string(&serde_json::json!({
            "case_sensitive": input.case_sensitive.unwrap_or(true),
            "ignore_whitespace": input.ignore_whitespace.unwrap_or(true),
        }))?;
        let occlusions = serde_json::to_string(&input.occlusions.clone().unwrap_or_default())?;
        tx.execute("UPDATE notes SET deck_id=?1, kind=?2, front=?3, back=?4, tags=?5, answer_config=?6, occlusions=?7, hint=?8, updated_at=?9 WHERE id=?10",
            params![input.deck_id, input.kind, input.front.trim(), input.back.trim(), input.tags.trim(), answer_config, occlusions, input.hint.trim(), timestamp, id])?;
        tx.execute(
            "UPDATE cards SET deck_id=?1 WHERE note_id=?2",
            params![input.deck_id, id],
        )?;
        let mut statement = tx
            .prepare("SELECT id, cloze_index FROM cards WHERE note_id=?1 AND deleted_at IS NULL")?;
        let existing = statement
            .query_map([id], |row| {
                Ok((row.get::<_, String>(0)?, row.get::<_, i64>(1)?))
            })?
            .collect::<Result<HashMap<_, _>, _>>()?;
        drop(statement);
        for (card_id, index) in &existing {
            if !indices.contains(index) {
                tx.execute(
                    "UPDATE cards SET deleted_at=?1 WHERE id=?2",
                    params![timestamp, card_id],
                )?;
            }
        }
        for index in indices {
            if !existing
                .values()
                .any(|existing_index| existing_index == &index)
            {
                super::shared::insert_card_tx(
                    &tx,
                    id,
                    &input.deck_id,
                    &CardSeed {
                        cloze_index: index,
                        scheduling: new_scheduling(timestamp),
                    },
                )?;
            }
        }
        tx.commit()?;
        self.note(id)
    }

    pub fn delete_note(&self, id: &str) -> Result<(), AppError> {
        let timestamp = now();
        let tx = self.conn.unchecked_transaction()?;
        tx.execute(
            "UPDATE notes SET deleted_at=?1 WHERE id=?2",
            params![timestamp, id],
        )?;
        tx.execute(
            "UPDATE cards SET deleted_at=?1 WHERE note_id=?2",
            params![timestamp, id],
        )?;
        tx.commit()?;
        Ok(())
    }
}

fn insert_new_note_tx(tx: &rusqlite::Transaction<'_>, input: &NoteInput) -> Result<(), AppError> {
    let cards = validate_note(input)?
        .into_iter()
        .map(|cloze_index| CardSeed {
            cloze_index,
            scheduling: new_scheduling(now()),
        })
        .collect::<Vec<_>>();
    insert_note_tx(tx, input, &cards)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn db() -> (tempfile::TempDir, Db) {
        let directory = tempfile::tempdir().unwrap();
        let db = Db::new(
            directory.path().join("test.db"),
            directory.path().join("media"),
        )
        .unwrap();
        (directory, db)
    }

    fn note(deck_id: &str, front: &str, hint: &str) -> NoteInput {
        NoteInput {
            deck_id: deck_id.into(),
            kind: "cloze".into(),
            front: front.into(),
            back: String::new(),
            tags: "a b".into(),
            case_sensitive: Some(false),
            ignore_whitespace: Some(true),
            occlusions: None,
            hint: hint.into(),
        }
    }

    fn deck(name: &str) -> DeckInput {
        DeckInput {
            name: name.into(),
            description: None,
            favorite: None,
            new_cards_per_day: None,
            folder_id: None,
            icon: None,
        }
    }

    #[test]
    fn notes_keep_their_hint_counts_and_answer_config() {
        let (_directory, db) = db();
        let deck = db.create_deck(deck("Netzwerke")).unwrap();
        let created = db
            .create_note(note(
                &deck.id,
                "{{c1::Routing}} und {{c2::IP}}",
                " Schicht 3 ",
            ))
            .unwrap();
        assert_eq!(created.hint, "Schicht 3");
        assert_eq!(created.card_count, 2);
        assert_eq!(created.case_sensitive, Some(false));
        assert_eq!(created.tags, "a b");

        let updated = db
            .update_note(&created.id, note(&deck.id, "{{c1::Routing}}", ""))
            .unwrap();
        assert_eq!(updated.hint, "");
        assert_eq!(updated.card_count, 1);
    }

    #[test]
    fn a_failed_note_does_not_leave_an_empty_deck() {
        let (_directory, db) = db();
        let result = db.create_deck_with_notes(deck("Neu"), vec![note("", "ohne Lücke", "")]);
        assert!(result.is_err());
        assert!(db.list_decks().unwrap().is_empty());

        let created = db
            .create_deck_with_notes(deck("Neu"), vec![note("", "{{c1::Routing}}", "Tipp")])
            .unwrap();
        assert_eq!(created.total_count, 1);
    }
}
