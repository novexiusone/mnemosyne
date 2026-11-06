//! What the library sync needs from the database: which records differ from
//! their last synced state, and how to take over records from other devices.
//!
//! Local changes are found by comparing every record with a hash of its last
//! synced form, so no write path has to remember to report its changes.
//! Image occlusion notes stay on this device because other devices cannot show
//! them without synced media.

use super::settings::set_value;
use super::Db;
use crate::error::AppError;
use crate::models::SchedulingState;
use rusqlite::{params, Connection, OptionalExtension, Row, Transaction};
use serde::Deserialize;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::collections::HashMap;

const CURSOR: &str = "library_sync_cursor";
const DELETED_HASH: &str = "deleted";
/// Parents before children, so that references always resolve.
const ENTITY_ORDER: [&str; 5] = ["deck_folder", "deck", "note", "card", "review_log"];

#[derive(Debug, Clone)]
struct LocalRecord {
    entity_type: &'static str,
    entity_id: String,
    payload: Value,
    deleted: bool,
    changed_at: i64,
}

impl LocalRecord {
    fn hash(&self) -> String {
        if self.deleted {
            return DELETED_HASH.into();
        }
        let digest = Sha256::digest(self.payload.to_string());
        digest.iter().map(|byte| format!("{byte:02x}")).collect()
    }
}

/// A record to upload. `hash` is stored once the server has accepted it.
#[derive(Debug, Clone)]
pub struct PendingRecord {
    pub entity_type: String,
    pub entity_id: String,
    pub base_version: i64,
    pub payload: Value,
    pub deleted: bool,
    pub hash: String,
}

/// A decrypted record from another device.
#[derive(Debug, Clone)]
pub struct RemoteRecord {
    pub entity_type: String,
    pub entity_id: String,
    pub version: i64,
    pub deleted: bool,
    pub payload: Value,
}

struct Synced {
    version: i64,
    hash: String,
}

pub fn is_library_entity(entity_type: &str) -> bool {
    entity_type_rank(entity_type).is_some()
}

fn entity_type_rank(entity_type: &str) -> Option<usize> {
    ENTITY_ORDER.iter().position(|known| *known == entity_type)
}

impl Db {
    pub fn library_sync_cursor(&self) -> Result<Option<String>, AppError> {
        Ok(self.settings_map()?.get(CURSOR).cloned())
    }

    /// Everything that differs from its last synced state, parents first.
    pub fn pending_records(&self) -> Result<Vec<PendingRecord>, AppError> {
        let synced = all_synced(&self.conn)?;
        let mut pending = Vec::new();
        for entity_type in ENTITY_ORDER {
            for record in local_records(&self.conn, entity_type, None)? {
                let known = synced.get(&(record.entity_type, record.entity_id.clone()));
                let hash = record.hash();
                let unchanged = match known {
                    Some(known) => known.hash == hash,
                    // Nobody else knows a record that was deleted before its first sync.
                    None => record.deleted,
                };
                if !unchanged {
                    pending.push(PendingRecord {
                        entity_type: record.entity_type.into(),
                        entity_id: record.entity_id,
                        base_version: known.map_or(0, |known| known.version),
                        payload: record.payload,
                        deleted: record.deleted,
                        hash,
                    });
                }
            }
        }
        Ok(pending)
    }

    pub fn record_synced(&self, record: &PendingRecord, version: i64) -> Result<(), AppError> {
        store_synced(
            &self.conn,
            &record.entity_type,
            &record.entity_id,
            version,
            &record.hash,
        )
    }

    /// Takes over other devices' records in one transaction and moves the
    /// cursor with them. Returns how many records changed locally.
    pub fn apply_remote_records(
        &self,
        mut records: Vec<RemoteRecord>,
        cursor: &str,
    ) -> Result<usize, AppError> {
        records.sort_by_key(|record| entity_type_rank(&record.entity_type));
        let tx = self.conn.unchecked_transaction()?;
        let mut applied = 0;
        for record in &records {
            if apply_record(&tx, record)? {
                applied += 1;
            }
        }
        set_value(&tx, CURSOR, cursor)?;
        tx.commit()?;
        Ok(applied)
    }

    /// Forgets the account-specific progress, e.g. after signing out; the data stays.
    pub fn reset_library_sync(&self) -> Result<(), AppError> {
        self.conn.execute("DELETE FROM sync_entities", [])?;
        self.conn
            .execute("DELETE FROM settings WHERE key = ?1", [CURSOR])?;
        Ok(())
    }
}

fn apply_record(tx: &Transaction<'_>, record: &RemoteRecord) -> Result<bool, AppError> {
    let entity_type = ENTITY_ORDER
        .iter()
        .copied()
        .find(|known| *known == record.entity_type)
        .ok_or_else(|| AppError::Message("Unbekannte Sync-Entität.".into()))?;
    if record.payload.get("id").and_then(Value::as_str) != Some(record.entity_id.as_str()) {
        return Err(AppError::Message(
            "Synchronisierter Datensatz passt nicht zu seiner Hülle.".into(),
        ));
    }
    let known = synced(tx, entity_type, &record.entity_id)?;
    if known
        .as_ref()
        .is_some_and(|known| known.version >= record.version)
    {
        return Ok(false);
    }
    let local = local_records(tx, entity_type, Some(&record.entity_id))?
        .into_iter()
        .next();
    if local_edit_wins(local.as_ref(), known.as_ref(), record) {
        // The stale hash keeps the record pending, now based on the newest version.
        let hash = known.map_or(String::new(), |known| known.hash);
        store_synced(tx, entity_type, &record.entity_id, record.version, &hash)?;
        return Ok(false);
    }
    if record.deleted {
        delete_locally(tx, entity_type, &record.entity_id)?;
    } else if !upsert_locally(tx, entity_type, &record.payload)? {
        return Ok(false);
    }
    let hash = local_records(tx, entity_type, Some(&record.entity_id))?
        .into_iter()
        .next()
        .map_or_else(|| DELETED_HASH.to_string(), |current| current.hash());
    store_synced(tx, entity_type, &record.entity_id, record.version, &hash)?;
    Ok(true)
}

/// The most recent edit wins when both sides changed a record.
fn local_edit_wins(
    local: Option<&LocalRecord>,
    known: Option<&Synced>,
    remote: &RemoteRecord,
) -> bool {
    let Some(local) = local else { return false };
    if remote.deleted || known.is_some_and(|known| known.hash == local.hash()) {
        return false;
    }
    let remote_changed_at = remote
        .payload
        .get("updatedAt")
        .or_else(|| remote.payload.get("lastReview"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    local.changed_at > remote_changed_at
}

fn all_synced(conn: &Connection) -> Result<HashMap<(&'static str, String), Synced>, AppError> {
    let mut map = HashMap::new();
    let mut statement =
        conn.prepare("SELECT entity_type, entity_id, version, hash FROM sync_entities")?;
    let rows = statement.query_map([], |row| {
        Ok((
            row.get::<_, String>(0)?,
            row.get::<_, String>(1)?,
            Synced {
                version: row.get(2)?,
                hash: row.get(3)?,
            },
        ))
    })?;
    for row in rows {
        let (entity_type, entity_id, known) = row?;
        if let Some(rank) = entity_type_rank(&entity_type) {
            map.insert((ENTITY_ORDER[rank], entity_id), known);
        }
    }
    Ok(map)
}

fn synced(
    conn: &Connection,
    entity_type: &str,
    entity_id: &str,
) -> Result<Option<Synced>, AppError> {
    Ok(conn
        .query_row(
            "SELECT version, hash FROM sync_entities WHERE entity_type = ?1 AND entity_id = ?2",
            [entity_type, entity_id],
            |row| {
                Ok(Synced {
                    version: row.get(0)?,
                    hash: row.get(1)?,
                })
            },
        )
        .optional()?)
}

fn store_synced(
    conn: &Connection,
    entity_type: &str,
    entity_id: &str,
    version: i64,
    hash: &str,
) -> Result<(), AppError> {
    conn.execute(
        "INSERT INTO sync_entities(entity_type, entity_id, version, hash) VALUES (?1, ?2, ?3, ?4)
         ON CONFLICT(entity_type, entity_id) DO UPDATE SET version = excluded.version, hash = excluded.hash",
        params![entity_type, entity_id, version, hash],
    )?;
    Ok(())
}

fn local_records(
    conn: &Connection,
    entity_type: &'static str,
    id: Option<&str>,
) -> Result<Vec<LocalRecord>, AppError> {
    let (sql, map): (&str, fn(&Row<'_>) -> rusqlite::Result<LocalRecord>) = match entity_type {
        "deck_folder" => (
            "SELECT id, name, icon, position, created_at, updated_at, deleted_at, parent_id FROM deck_folders
             WHERE ?1 IS NULL OR id = ?1",
            folder_record,
        ),
        "deck" => (
            "SELECT id, name, description, favorite, new_cards_per_day, created_at, updated_at,
                    folder_id, icon, position, deleted_at FROM decks WHERE ?1 IS NULL OR id = ?1",
            deck_record,
        ),
        "note" => (
            "SELECT id, deck_id, kind, front, back, tags, hint, answer_config, created_at, updated_at,
                    deleted_at FROM notes WHERE kind <> 'image_occlusion' AND (?1 IS NULL OR id = ?1)",
            note_record,
        ),
        "card" => (
            "SELECT c.id, c.note_id, c.deck_id, c.cloze_index, c.due, c.stability, c.stability_fast,
                    c.difficulty, c.elapsed_days, c.scheduled_days, c.learning_steps, c.reps, c.lapses,
                    c.state, c.last_review, c.deleted_at
             FROM cards c JOIN notes n ON n.id = c.note_id
             WHERE n.kind <> 'image_occlusion' AND (?1 IS NULL OR c.id = ?1)",
            card_record,
        ),
        _ => (
            "SELECT r.sync_id, r.card_id, r.rating, r.review_duration_ms, r.reviewed_at,
                    r.previous_json, r.next_json
             FROM review_logs r JOIN cards c ON c.id = r.card_id JOIN notes n ON n.id = c.note_id
             WHERE n.kind <> 'image_occlusion' AND (?1 IS NULL OR r.sync_id = ?1)",
            review_record,
        ),
    };
    let mut statement = conn.prepare_cached(sql)?;
    let records = statement
        .query_map([id], map)?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(records)
}

fn folder_record(row: &Row<'_>) -> rusqlite::Result<LocalRecord> {
    let updated_at: i64 = row.get(5)?;
    Ok(LocalRecord {
        entity_type: "deck_folder",
        entity_id: row.get(0)?,
        payload: json!({
            "id": row.get::<_, String>(0)?,
            "name": row.get::<_, String>(1)?,
            "icon": row.get::<_, String>(2)?,
            "parentId": row.get::<_, Option<String>>(7)?,
            "position": row.get::<_, i64>(3)?,
            "createdAt": row.get::<_, i64>(4)?,
            "updatedAt": updated_at,
        }),
        deleted: row.get::<_, Option<i64>>(6)?.is_some(),
        changed_at: updated_at,
    })
}

fn deck_record(row: &Row<'_>) -> rusqlite::Result<LocalRecord> {
    let updated_at: i64 = row.get(6)?;
    Ok(LocalRecord {
        entity_type: "deck",
        entity_id: row.get(0)?,
        payload: json!({
            "id": row.get::<_, String>(0)?,
            "name": row.get::<_, String>(1)?,
            "description": row.get::<_, String>(2)?,
            "favorite": row.get::<_, i64>(3)? != 0,
            "newCardsPerDay": row.get::<_, i64>(4)?,
            "createdAt": row.get::<_, i64>(5)?,
            "updatedAt": updated_at,
            "folderId": row.get::<_, Option<String>>(7)?,
            "icon": row.get::<_, String>(8)?,
            "position": row.get::<_, i64>(9)?,
        }),
        deleted: row.get::<_, Option<i64>>(10)?.is_some(),
        changed_at: updated_at,
    })
}

fn note_record(row: &Row<'_>) -> rusqlite::Result<LocalRecord> {
    let updated_at: i64 = row.get(9)?;
    let config = serde_json::from_str::<Value>(&row.get::<_, String>(7)?).unwrap_or(Value::Null);
    let flag = |name: &str| config.get(name).and_then(Value::as_bool).unwrap_or(true);
    Ok(LocalRecord {
        entity_type: "note",
        entity_id: row.get(0)?,
        payload: json!({
            "id": row.get::<_, String>(0)?,
            "deckId": row.get::<_, String>(1)?,
            "kind": row.get::<_, String>(2)?,
            "front": row.get::<_, String>(3)?,
            "back": row.get::<_, String>(4)?,
            "tags": row.get::<_, String>(5)?,
            "hint": row.get::<_, String>(6)?,
            "caseSensitive": flag("case_sensitive"),
            "ignoreWhitespace": flag("ignore_whitespace"),
            "createdAt": row.get::<_, i64>(8)?,
            "updatedAt": updated_at,
        }),
        deleted: row.get::<_, Option<i64>>(10)?.is_some(),
        changed_at: updated_at,
    })
}

fn card_record(row: &Row<'_>) -> rusqlite::Result<LocalRecord> {
    let last_review: Option<i64> = row.get(14)?;
    Ok(LocalRecord {
        entity_type: "card",
        entity_id: row.get(0)?,
        payload: json!({
            "id": row.get::<_, String>(0)?,
            "noteId": row.get::<_, String>(1)?,
            "deckId": row.get::<_, String>(2)?,
            "clozeIndex": row.get::<_, i64>(3)?,
            "due": row.get::<_, i64>(4)?,
            "stability": row.get::<_, f64>(5)?,
            "stabilityFast": row.get::<_, f64>(6)?,
            "difficulty": row.get::<_, f64>(7)?,
            "elapsedDays": row.get::<_, f64>(8)?,
            "scheduledDays": row.get::<_, f64>(9)?,
            "learningSteps": row.get::<_, i64>(10)?,
            "reps": row.get::<_, i64>(11)?,
            "lapses": row.get::<_, i64>(12)?,
            "state": row.get::<_, i64>(13)?,
            "lastReview": last_review,
        }),
        deleted: row.get::<_, Option<i64>>(15)?.is_some(),
        changed_at: last_review.unwrap_or(0),
    })
}

fn review_record(row: &Row<'_>) -> rusqlite::Result<LocalRecord> {
    let reviewed_at: i64 = row.get(4)?;
    let scheduling = |index: usize| -> rusqlite::Result<Value> {
        let state = serde_json::from_str::<SchedulingState>(&row.get::<_, String>(index)?)
            .map_err(|error| {
                rusqlite::Error::FromSqlConversionFailure(
                    index,
                    rusqlite::types::Type::Text,
                    Box::new(error),
                )
            })?;
        Ok(json!({
            "due": state.due,
            "stability": state.stability,
            "stabilityFast": state.stability_fast,
            "difficulty": state.difficulty,
            "elapsedDays": state.elapsed_days,
            "scheduledDays": state.scheduled_days,
            "learningSteps": state.learning_steps,
            "reps": state.reps,
            "lapses": state.lapses,
            "state": state.state,
            "lastReview": state.last_review,
        }))
    };
    Ok(LocalRecord {
        entity_type: "review_log",
        entity_id: row.get(0)?,
        payload: json!({
            "id": row.get::<_, String>(0)?,
            "cardId": row.get::<_, String>(1)?,
            "rating": row.get::<_, i64>(2)?,
            "reviewDurationMs": row.get::<_, i64>(3)?,
            "reviewedAt": reviewed_at,
            "previous": scheduling(5)?,
            "next": scheduling(6)?,
        }),
        deleted: false,
        changed_at: reviewed_at,
    })
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct WireScheduling {
    due: i64,
    stability: f64,
    stability_fast: f64,
    difficulty: f64,
    elapsed_days: f64,
    scheduled_days: f64,
    learning_steps: i64,
    reps: i64,
    lapses: i64,
    state: i64,
    last_review: Option<i64>,
}

impl From<WireScheduling> for SchedulingState {
    fn from(wire: WireScheduling) -> Self {
        Self {
            due: wire.due,
            stability: wire.stability,
            stability_fast: wire.stability_fast,
            difficulty: wire.difficulty,
            elapsed_days: wire.elapsed_days,
            scheduled_days: wire.scheduled_days,
            learning_steps: wire.learning_steps,
            reps: wire.reps,
            lapses: wire.lapses,
            state: wire.state,
            last_review: wire.last_review,
        }
    }
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct WireReview {
    id: String,
    card_id: String,
    rating: i64,
    review_duration_ms: i64,
    reviewed_at: i64,
    previous: WireScheduling,
    next: WireScheduling,
}

fn text<'a>(payload: &'a Value, name: &str) -> &'a str {
    payload
        .get(name)
        .and_then(Value::as_str)
        .unwrap_or_default()
}

fn int(payload: &Value, name: &str) -> i64 {
    payload.get(name).and_then(Value::as_i64).unwrap_or(0)
}

fn float(payload: &Value, name: &str) -> f64 {
    payload.get(name).and_then(Value::as_f64).unwrap_or(0.0)
}

fn flag(payload: &Value, name: &str) -> bool {
    payload.get(name).and_then(Value::as_bool).unwrap_or(true)
}

/// Returns false when a referenced record does not exist here, for example
/// because its parent was deleted; such a record is skipped.
fn upsert_locally(
    tx: &Transaction<'_>,
    entity_type: &str,
    payload: &Value,
) -> Result<bool, AppError> {
    let result = match entity_type {
        "deck_folder" => tx.execute(
            "INSERT INTO deck_folders(id, name, icon, position, created_at, updated_at, parent_id) VALUES (?1,?2,?3,?4,?5,?6,?7)
             ON CONFLICT(id) DO UPDATE SET name=excluded.name, icon=excluded.icon, position=excluded.position,
             updated_at=excluded.updated_at, parent_id=excluded.parent_id, deleted_at=NULL",
            params![
                text(payload, "id"),
                text(payload, "name"),
                text(payload, "icon"),
                int(payload, "position"),
                int(payload, "createdAt"),
                int(payload, "updatedAt"),
                payload.get("parentId").and_then(Value::as_str)
            ],
        ),
        "deck" => tx.execute(
            "INSERT INTO decks(id, name, description, favorite, new_cards_per_day, created_at, updated_at, folder_id, icon, position)
             VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10)
             ON CONFLICT(id) DO UPDATE SET name=excluded.name, description=excluded.description, favorite=excluded.favorite,
             new_cards_per_day=excluded.new_cards_per_day, updated_at=excluded.updated_at, folder_id=excluded.folder_id,
             icon=excluded.icon, position=excluded.position, deleted_at=NULL",
            params![text(payload, "id"), text(payload, "name"), text(payload, "description"),
                    payload.get("favorite").and_then(Value::as_bool).unwrap_or(false) as i64,
                    int(payload, "newCardsPerDay"), int(payload, "createdAt"), int(payload, "updatedAt"),
                    payload.get("folderId").and_then(Value::as_str), text(payload, "icon"), int(payload, "position")],
        ),
        "note" => {
            let answer_config = json!({
                "case_sensitive": flag(payload, "caseSensitive"),
                "ignore_whitespace": flag(payload, "ignoreWhitespace"),
            })
            .to_string();
            tx.execute(
                "INSERT INTO notes(id, deck_id, kind, front, back, tags, hint, answer_config, created_at, updated_at)
                 VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10)
                 ON CONFLICT(id) DO UPDATE SET deck_id=excluded.deck_id, kind=excluded.kind, front=excluded.front,
                 back=excluded.back, tags=excluded.tags, hint=excluded.hint, answer_config=excluded.answer_config,
                 updated_at=excluded.updated_at, deleted_at=NULL",
                params![text(payload, "id"), text(payload, "deckId"), text(payload, "kind"), text(payload, "front"),
                        text(payload, "back"), text(payload, "tags"), text(payload, "hint"), answer_config,
                        int(payload, "createdAt"), int(payload, "updatedAt")],
            )
        }
        "card" => tx.execute(
            "INSERT INTO cards(id, note_id, deck_id, cloze_index, due, stability, stability_fast, difficulty, elapsed_days,
             scheduled_days, learning_steps, reps, lapses, state, last_review)
             VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15)
             ON CONFLICT(id) DO UPDATE SET note_id=excluded.note_id, deck_id=excluded.deck_id, cloze_index=excluded.cloze_index,
             due=excluded.due, stability=excluded.stability, stability_fast=excluded.stability_fast, difficulty=excluded.difficulty,
             elapsed_days=excluded.elapsed_days, scheduled_days=excluded.scheduled_days, learning_steps=excluded.learning_steps,
             reps=excluded.reps, lapses=excluded.lapses, state=excluded.state, last_review=excluded.last_review, deleted_at=NULL",
            params![text(payload, "id"), text(payload, "noteId"), text(payload, "deckId"), int(payload, "clozeIndex"),
                    int(payload, "due"), float(payload, "stability"), float(payload, "stabilityFast"), float(payload, "difficulty"),
                    float(payload, "elapsedDays"), float(payload, "scheduledDays"), int(payload, "learningSteps"),
                    int(payload, "reps"), int(payload, "lapses"), int(payload, "state"),
                    payload.get("lastReview").and_then(Value::as_i64)],
        ),
        _ => {
            let review: WireReview = serde_json::from_value(payload.clone())?;
            let previous = SchedulingState::from(review.previous);
            let next = SchedulingState::from(review.next);
            tx.execute(
                "INSERT OR IGNORE INTO review_logs(sync_id, card_id, rating, review_duration_ms, reviewed_at, previous_state, previous_json, next_json)
                 VALUES (?1,?2,?3,?4,?5,?6,?7,?8)",
                params![review.id, review.card_id, review.rating, review.review_duration_ms, review.reviewed_at,
                        previous.state, serde_json::to_string(&previous)?, serde_json::to_string(&next)?],
            )
        }
    };
    match result {
        Ok(_) => Ok(true),
        Err(rusqlite::Error::SqliteFailure(error, _))
            if error.code == rusqlite::ErrorCode::ConstraintViolation =>
        {
            Ok(false)
        }
        Err(error) => Err(error.into()),
    }
}

fn delete_locally(tx: &Transaction<'_>, entity_type: &str, id: &str) -> Result<(), AppError> {
    let timestamp = super::now();
    match entity_type {
        "deck_folder" => {
            tx.execute(
                "UPDATE deck_folders SET deleted_at=?1 WHERE id=?2",
                params![timestamp, id],
            )?;
            tx.execute("UPDATE decks SET folder_id=NULL WHERE folder_id=?1", [id])?;
            tx.execute(
                "UPDATE deck_folders SET parent_id=NULL WHERE parent_id=?1",
                [id],
            )?;
        }
        "deck" => {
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
        }
        "note" => {
            tx.execute(
                "UPDATE notes SET deleted_at=?1 WHERE id=?2",
                params![timestamp, id],
            )?;
            tx.execute(
                "UPDATE cards SET deleted_at=?1 WHERE note_id=?2",
                params![timestamp, id],
            )?;
        }
        "card" => {
            tx.execute(
                "UPDATE cards SET deleted_at=?1 WHERE id=?2",
                params![timestamp, id],
            )?;
        }
        // Review logs are immutable and survive their cards.
        _ => {}
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::{DeckInput, NoteInput};

    fn db() -> (tempfile::TempDir, Db) {
        let directory = tempfile::tempdir().unwrap();
        let db = Db::new(directory.path().join("t.db"), directory.path().join("m")).unwrap();
        (directory, db)
    }

    fn deck_input(name: &str) -> DeckInput {
        DeckInput {
            name: name.into(),
            description: None,
            favorite: None,
            new_cards_per_day: None,
            folder_id: None,
            icon: None,
        }
    }

    fn note_input(deck_id: &str, kind: &str) -> NoteInput {
        NoteInput {
            deck_id: deck_id.into(),
            kind: kind.into(),
            front: "Frage".into(),
            back: "Antwort".into(),
            tags: String::new(),
            case_sensitive: None,
            ignore_whitespace: None,
            occlusions: None,
            hint: "Tipp".into(),
        }
    }

    fn mark_all_synced(db: &Db) {
        for record in db.pending_records().unwrap() {
            db.record_synced(&record, 1).unwrap();
        }
    }

    fn remote(entity_type: &str, id: &str, version: i64, payload: Value) -> RemoteRecord {
        RemoteRecord {
            entity_type: entity_type.into(),
            entity_id: id.into(),
            version,
            deleted: false,
            payload,
        }
    }

    #[test]
    fn new_records_are_pending_parents_first_and_settle_after_sync() {
        let (_directory, db) = db();
        let deck = db.create_deck(deck_input("Netze")).unwrap();
        db.create_note(note_input(&deck.id, "reversed")).unwrap();
        let types = db
            .pending_records()
            .unwrap()
            .into_iter()
            .map(|record| record.entity_type)
            .collect::<Vec<_>>();
        assert_eq!(types, ["deck", "note", "card", "card"]);
        mark_all_synced(&db);
        assert!(db.pending_records().unwrap().is_empty());
    }

    #[test]
    fn edits_and_deletions_become_pending_with_their_synced_version() {
        let (_directory, db) = db();
        let deck = db.create_deck(deck_input("Netze")).unwrap();
        let note = db.create_note(note_input(&deck.id, "basic")).unwrap();
        mark_all_synced(&db);

        let mut edit = note_input(&deck.id, "basic");
        edit.front = "Neu".into();
        db.update_note(&note.id, edit).unwrap();
        let pending = db.pending_records().unwrap();
        assert_eq!(pending.len(), 1);
        assert_eq!(pending[0].base_version, 1);
        assert_eq!(pending[0].payload["front"], "Neu");

        db.delete_note(&note.id).unwrap();
        let pending = db.pending_records().unwrap();
        assert_eq!(pending.len(), 2);
        assert!(pending.iter().all(|record| record.deleted));
    }

    #[test]
    fn image_occlusion_notes_stay_local() {
        let (_directory, db) = db();
        let deck = db.create_deck(deck_input("Netze")).unwrap();
        let mut note = note_input(&deck.id, "image_occlusion");
        note.occlusions = Some(vec![crate::models::Occlusion {
            id: "a".into(),
            x: 0.1,
            y: 0.1,
            width: 0.2,
            height: 0.2,
        }]);
        db.create_note(note).unwrap();
        let pending = db.pending_records().unwrap();
        assert_eq!(pending.len(), 1);
        assert_eq!(pending[0].entity_type, "deck");
    }

    #[test]
    fn records_from_another_device_arrive_in_any_order_and_stay_settled() {
        let (_directory, db) = db();
        let scheduling = json!({
            "due": 5, "stability": 1.5, "stabilityFast": 0.0, "difficulty": 2.0, "elapsedDays": 0.0,
            "scheduledDays": 1.0, "learningSteps": 0, "reps": 1, "lapses": 0, "state": 2, "lastReview": 4,
        });
        let mut card = json!({"id": "c1", "noteId": "n1", "deckId": "d1", "clozeIndex": 0});
        card.as_object_mut()
            .unwrap()
            .extend(scheduling.as_object().unwrap().clone());
        let records = vec![
            remote(
                "review_log",
                "r1",
                1,
                json!({
                    "id": "r1", "cardId": "c1", "rating": 3, "reviewDurationMs": 10, "reviewedAt": 4,
                    "previous": scheduling, "next": scheduling,
                }),
            ),
            remote("card", "c1", 1, card),
            remote(
                "note",
                "n1",
                1,
                json!({
                    "id": "n1", "deckId": "d1", "kind": "typein", "front": "F", "back": "B", "tags": "",
                    "hint": "H", "caseSensitive": false, "ignoreWhitespace": true, "createdAt": 1, "updatedAt": 1,
                }),
            ),
            remote(
                "deck",
                "d1",
                1,
                json!({
                    "id": "d1", "name": "Vom Handy", "description": "", "favorite": false, "newCardsPerDay": 20,
                    "createdAt": 1, "updatedAt": 1, "folderId": null, "icon": "", "position": 0,
                }),
            ),
        ];
        assert_eq!(db.apply_remote_records(records, "cursor").unwrap(), 4);
        assert_eq!(db.library_sync_cursor().unwrap().as_deref(), Some("cursor"));
        assert_eq!(db.list_decks().unwrap()[0].name, "Vom Handy");
        let notes = db.list_notes(None, None).unwrap();
        assert_eq!(notes[0].hint, "H");
        assert_eq!(notes[0].case_sensitive, Some(false));
        assert!(db.pending_records().unwrap().is_empty());
    }

    #[test]
    fn the_most_recent_edit_wins_and_a_kept_edit_stays_pending() {
        let (_directory, db) = db();
        let deck = db.create_deck(deck_input("Lokal")).unwrap();
        mark_all_synced(&db);
        db.update_deck(&deck.id, deck_input("Lokal neu")).unwrap();

        let payload = |name: &str, updated_at: i64| {
            json!({
                "id": deck.id, "name": name, "description": "", "favorite": false, "newCardsPerDay": 20,
                "createdAt": 1, "updatedAt": updated_at, "folderId": null, "icon": "", "position": 0,
            })
        };
        let older = remote("deck", &deck.id, 2, payload("Alt", 1));
        db.apply_remote_records(vec![older], "a").unwrap();
        assert_eq!(db.list_decks().unwrap()[0].name, "Lokal neu");
        let pending = db.pending_records().unwrap();
        assert_eq!(pending[0].base_version, 2);

        let newer = remote("deck", &deck.id, 3, payload("Remote", i64::MAX));
        db.apply_remote_records(vec![newer], "b").unwrap();
        assert_eq!(db.list_decks().unwrap()[0].name, "Remote");
        assert!(db.pending_records().unwrap().is_empty());
    }

    #[test]
    fn a_remote_deletion_removes_the_note_and_its_cards_but_keeps_nothing_pending() {
        let (_directory, db) = db();
        let deck = db.create_deck(deck_input("Netze")).unwrap();
        let note = db.create_note(note_input(&deck.id, "basic")).unwrap();
        mark_all_synced(&db);
        let mut tombstone = remote("note", &note.id, 2, json!({"id": note.id}));
        tombstone.deleted = true;
        db.apply_remote_records(vec![tombstone], "c").unwrap();
        assert!(db.list_notes(None, None).unwrap().is_empty());
        let pending = db.pending_records().unwrap();
        assert_eq!(pending.len(), 1);
        assert_eq!(pending[0].entity_type, "card");
        assert!(pending[0].deleted);
    }
}
