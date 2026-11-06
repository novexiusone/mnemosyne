use super::shared::{cloze_indices, create_deck_tx, insert_note_tx};
use super::Db;
use crate::error::AppError;
use crate::models::{DeckInput, ImportSummary, ImportedNote, NoteInput};
use rusqlite::OptionalExtension;
use std::collections::{HashMap, HashSet};
use std::path::Path;

impl Db {
    pub fn export_csv(&self, deck_id: Option<String>, path: &str) -> Result<usize, AppError> {
        let notes = self.list_notes(deck_id, None)?;
        let mut writer = csv::Writer::from_path(Path::new(path))?;
        writer.write_record([
            "deck",
            "kind",
            "front",
            "back",
            "cloze_index",
            "tags",
            "answer_config",
            "occlusions",
        ])?;
        let mut count = 0;
        for note in notes {
            let indices = match note.kind.as_str() {
                "cloze" => cloze_indices(&note.front)?,
                "reversed" => vec![0, -1],
                "image_occlusion" => {
                    (1..=note.occlusions.clone().unwrap_or_default().len() as i64).collect()
                }
                _ => vec![0],
            };
            let answer_config = serde_json::to_string(&serde_json::json!({
                "case_sensitive": note.case_sensitive.unwrap_or(true),
                "ignore_whitespace": note.ignore_whitespace.unwrap_or(true),
            }))?;
            let occlusions = serde_json::to_string(&note.occlusions.unwrap_or_default())?;
            for index in indices {
                let cloze_index = if index == 0 {
                    String::new()
                } else {
                    index.to_string()
                };
                writer.write_record([
                    note.deck_name.as_str(),
                    note.kind.as_str(),
                    note.front.as_str(),
                    note.back.as_str(),
                    cloze_index.as_str(),
                    note.tags.as_str(),
                    &answer_config,
                    &occlusions,
                ])?;
                count += 1;
            }
        }
        writer.flush()?;
        Ok(count)
    }

    pub fn import_batch(
        &self,
        notes: Vec<ImportedNote>,
        target_deck_id: Option<String>,
    ) -> Result<ImportSummary, AppError> {
        let tx = self.conn.unchecked_transaction()?;
        let mut deck_ids = HashMap::<String, String>::new();
        let mut cards = 0;
        let deck_count = notes
            .iter()
            .map(|note| &note.deck_name)
            .collect::<HashSet<_>>()
            .len();
        let note_count = notes.len();
        for imported in notes {
            let deck_id = if let Some(target) = &target_deck_id {
                target.clone()
            } else if let Some(id) = deck_ids.get(&imported.deck_name) {
                id.clone()
            } else {
                let existing: Option<String> = tx
                    .query_row(
                        "SELECT id FROM decks WHERE name=?1 AND deleted_at IS NULL",
                        [&imported.deck_name],
                        |row| row.get(0),
                    )
                    .optional()?;
                let id = match existing {
                    Some(id) => id,
                    None => create_deck_tx(
                        &tx,
                        &DeckInput {
                            name: imported.deck_name.clone(),
                            description: Some("Imported from Anki".into()),
                            favorite: Some(false),
                            new_cards_per_day: Some(20),
                            folder_id: None,
                            icon: None,
                        },
                    )?,
                };
                deck_ids.insert(imported.deck_name, id.clone());
                id
            };
            let note = NoteInput {
                deck_id,
                ..imported.note
            };
            insert_note_tx(&tx, &note, &imported.cards)?;
            cards += imported.cards.len();
        }
        tx.commit()?;
        Ok(ImportSummary {
            decks: deck_count,
            notes: note_count,
            cards,
            media: 0,
            warnings: Vec::new(),
        })
    }
}
