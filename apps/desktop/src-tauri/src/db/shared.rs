use crate::error::AppError;
use crate::models::*;
use chrono::Local;
use rusqlite::{params, Row, Transaction};
use std::collections::HashSet;
use uuid::Uuid;

pub const CARD_SELECT: &str = r#"
SELECT c.id, c.note_id, c.deck_id, d.name, n.kind, n.front, n.back, n.tags, n.answer_config, n.occlusions,
       c.cloze_index, c.due, c.stability, c.stability_fast, c.difficulty,
       c.elapsed_days, c.scheduled_days, c.learning_steps, c.reps, c.lapses,
       c.state, c.last_review, n.hint
FROM cards c
JOIN notes n ON n.id = c.note_id
JOIN decks d ON d.id = c.deck_id
"#;

pub fn validate_deck(input: &DeckInput) -> Result<(), AppError> {
    if input.name.trim().is_empty() {
        return Err(AppError::Message("Bitte gib einen Decknamen ein.".into()));
    }
    Ok(())
}

pub fn create_deck_tx(tx: &Transaction<'_>, input: &DeckInput) -> Result<String, AppError> {
    validate_deck(input)?;
    let id = Uuid::new_v4().to_string();
    let timestamp = now();
    let position: i64 = tx.query_row(
        "SELECT COALESCE(MAX(position), -1) + 1 FROM decks WHERE folder_id IS ?1 AND deleted_at IS NULL",
        [&input.folder_id],
        |row| row.get(0),
    )?;
    tx.execute(
        "INSERT INTO decks(id,name,description,favorite,new_cards_per_day,created_at,updated_at,folder_id,icon,position) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10)",
        params![id, input.name.trim(), input.description.clone().unwrap_or_default().trim().to_string(),
                input.favorite.unwrap_or(false) as i64, input.new_cards_per_day.unwrap_or(20).clamp(0, 9999), timestamp, timestamp,
                input.folder_id, input.icon.clone().unwrap_or_default(), position],
    )?;
    Ok(id)
}

pub fn validate_note(input: &NoteInput) -> Result<Vec<i64>, AppError> {
    if input.front.trim().is_empty() {
        return Err(AppError::Message(
            "Die Vorderseite darf nicht leer sein.".into(),
        ));
    }
    match input.kind.as_str() {
        "basic" | "typein" => Ok(vec![0]),
        "reversed" => Ok(vec![0, -1]),
        "cloze" => cloze_indices(&input.front),
        "image_occlusion" => {
            let occlusions = input.occlusions.clone().unwrap_or_default();
            if occlusions.is_empty() {
                return Err(AppError::Message(
                    "Füge mindestens eine Maske hinzu.".into(),
                ));
            }
            for occlusion in &occlusions {
                let valid = [occlusion.x, occlusion.y, occlusion.width, occlusion.height]
                    .iter()
                    .all(|value| (0.0..=1.0).contains(value))
                    && occlusion.width > 0.0
                    && occlusion.height > 0.0
                    && occlusion.x + occlusion.width <= 1.0
                    && occlusion.y + occlusion.height <= 1.0;
                if !valid {
                    return Err(AppError::Message(
                        "Masken müssen innerhalb des Bildes liegen.".into(),
                    ));
                }
            }
            Ok((1..=occlusions.len() as i64).collect())
        }
        _ => Err(AppError::Message("Unbekannter Kartentyp.".into())),
    }
}

pub fn cloze_indices(front: &str) -> Result<Vec<i64>, AppError> {
    let regex = regex::Regex::new(r"\{\{c(\d+)::")?;
    let mut indices = regex
        .captures_iter(front)
        .filter_map(|capture| capture[1].parse::<i64>().ok())
        .collect::<HashSet<_>>()
        .into_iter()
        .collect::<Vec<_>>();
    indices.sort_unstable();
    if indices.is_empty() {
        return Err(AppError::Message(
            "Lückentext-Karten brauchen mindestens eine Lücke, z. B. {{c1::answer}}.".into(),
        ));
    }
    Ok(indices)
}

pub fn insert_note_tx(
    tx: &Transaction<'_>,
    input: &NoteInput,
    cards: &[CardSeed],
) -> Result<String, AppError> {
    validate_note(input)?;
    let id = Uuid::new_v4().to_string();
    let timestamp = now();
    let answer_config = serde_json::to_string(&serde_json::json!({
        "case_sensitive": input.case_sensitive.unwrap_or(true),
        "ignore_whitespace": input.ignore_whitespace.unwrap_or(true),
    }))?;
    let occlusions = serde_json::to_string(&input.occlusions.clone().unwrap_or_default())?;
    tx.execute(
        "INSERT INTO notes(id,deck_id,kind,front,back,tags,answer_config,occlusions,hint,created_at,updated_at) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11)",
        params![id, input.deck_id, input.kind, input.front.trim(), input.back.trim(), input.tags.trim(), answer_config, occlusions, input.hint.trim(), timestamp, timestamp],
    )?;
    for card in cards {
        insert_card_tx(tx, &id, &input.deck_id, card)?;
    }
    Ok(id)
}

pub fn insert_card_tx(
    tx: &Transaction<'_>,
    note_id: &str,
    deck_id: &str,
    card: &CardSeed,
) -> Result<(), AppError> {
    let s = &card.scheduling;
    tx.execute(
        r#"INSERT INTO cards(id,note_id,deck_id,cloze_index,due,stability,stability_fast,difficulty,
           elapsed_days,scheduled_days,learning_steps,reps,lapses,state,last_review)
           VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15)"#,
        params![
            Uuid::new_v4().to_string(),
            note_id,
            deck_id,
            card.cloze_index,
            s.due,
            s.stability,
            s.stability_fast,
            s.difficulty,
            s.elapsed_days,
            s.scheduled_days,
            s.learning_steps,
            s.reps,
            s.lapses,
            s.state,
            s.last_review
        ],
    )?;
    Ok(())
}

pub fn new_scheduling(timestamp: i64) -> SchedulingState {
    SchedulingState {
        due: timestamp,
        stability: 0.0,
        stability_fast: 0.0,
        difficulty: 0.0,
        elapsed_days: 0.0,
        scheduled_days: 0.0,
        learning_steps: 0,
        reps: 0,
        lapses: 0,
        state: 0,
        last_review: None,
    }
}

pub fn now() -> i64 {
    Local::now().timestamp_millis()
}

pub fn map_deck(row: &Row<'_>) -> rusqlite::Result<Deck> {
    Ok(Deck {
        id: row.get(0)?,
        name: row.get(1)?,
        description: row.get(2)?,
        favorite: row.get::<_, i64>(3)? != 0,
        new_cards_per_day: row.get(4)?,
        created_at: row.get(5)?,
        updated_at: row.get(6)?,
        new_count: row.get(7)?,
        learning_count: row.get(8)?,
        due_count: row.get(9)?,
        total_count: row.get(10)?,
        folder_id: row.get(11)?,
        icon: row.get(12)?,
        position: row.get(13)?,
    })
}

pub fn map_note(row: &Row<'_>) -> rusqlite::Result<NoteView> {
    Ok(NoteView {
        id: row.get(0)?,
        deck_id: row.get(1)?,
        deck_name: row.get(2)?,
        kind: row.get(3)?,
        front: row.get(4)?,
        back: row.get(5)?,
        tags: row.get(6)?,
        created_at: row.get(7)?,
        updated_at: row.get(8)?,
        card_count: row.get(11)?,
        due_count: row.get(12)?,
        case_sensitive: serde_json::from_str::<serde_json::Value>(&row.get::<_, String>(9)?)
            .ok()
            .and_then(|value| value.get("case_sensitive").and_then(|v| v.as_bool())),
        ignore_whitespace: serde_json::from_str::<serde_json::Value>(&row.get::<_, String>(9)?)
            .ok()
            .and_then(|value| value.get("ignore_whitespace").and_then(|v| v.as_bool())),
        occlusions: serde_json::from_str(&row.get::<_, String>(10)?).unwrap_or_default(),
        hint: row.get(13)?,
    })
}

pub fn map_card(row: &Row<'_>) -> rusqlite::Result<CardView> {
    Ok(CardView {
        id: row.get(0)?,
        note_id: row.get(1)?,
        deck_id: row.get(2)?,
        deck_name: row.get(3)?,
        kind: row.get(4)?,
        front: row.get(5)?,
        back: row.get(6)?,
        tags: row.get(7)?,
        case_sensitive: serde_json::from_str::<serde_json::Value>(&row.get::<_, String>(8)?)
            .ok()
            .and_then(|value| value.get("case_sensitive").and_then(|v| v.as_bool())),
        ignore_whitespace: serde_json::from_str::<serde_json::Value>(&row.get::<_, String>(8)?)
            .ok()
            .and_then(|value| value.get("ignore_whitespace").and_then(|v| v.as_bool())),
        occlusions: serde_json::from_str(&row.get::<_, String>(9)?).unwrap_or_default(),
        hint: row.get(22)?,
        cloze_index: row.get(10)?,
        scheduling: SchedulingState {
            due: row.get(11)?,
            stability: row.get(12)?,
            stability_fast: row.get(13)?,
            difficulty: row.get(14)?,
            elapsed_days: row.get(15)?,
            scheduled_days: row.get(16)?,
            learning_steps: row.get(17)?,
            reps: row.get(18)?,
            lapses: row.get(19)?,
            state: row.get(20)?,
            last_review: row.get(21)?,
        },
    })
}
