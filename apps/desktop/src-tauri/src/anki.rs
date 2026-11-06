use crate::db::{cloze_indices, new_scheduling, now};
use crate::error::AppError;
use crate::models::{CardSeed, ImportSummary, ImportedNote, NoteInput};
use rusqlite::{Connection, OpenFlags};
use serde_json::Value;
use std::collections::HashMap;
use std::fs::File;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use zip::ZipArchive;

pub struct ParsedApkg {
    pub notes: Vec<ImportedNote>,
    media: Vec<MediaFile>,
    summary: ImportSummary,
}

struct MediaFile {
    name: String,
    bytes: Vec<u8>,
}

#[derive(Clone)]
struct SourceCard {
    deck_id: i64,
    ordinal: i64,
    queue: i64,
    due: i64,
    interval: i64,
}

pub fn inspect(path: &str) -> Result<ImportSummary, AppError> {
    Ok(parse(path)?.summary)
}

pub fn parse(path: &str) -> Result<ParsedApkg, AppError> {
    let file = File::open(path)?;
    let mut archive = ZipArchive::new(file)?;
    let mut collection_name = None;
    for candidate in [
        "collection.anki21b",
        "collection.anki21",
        "collection.anki2",
    ] {
        if archive.by_name(candidate).is_ok() {
            collection_name = Some(candidate);
            break;
        }
    }
    let collection_name = collection_name.ok_or_else(|| {
        AppError::Message("Das Archiv enthält keine unterstützte Anki-Sammlung.".into())
    })?;
    let mut compressed = Vec::new();
    archive
        .by_name(collection_name)?
        .read_to_end(&mut compressed)?;
    let sqlite = if collection_name == "collection.anki21b" {
        zstd::decode_all(compressed.as_slice())?
    } else {
        compressed
    };
    let directory = tempfile::tempdir()?;
    let collection_path = directory.path().join("collection.sqlite");
    File::create(&collection_path)?.write_all(&sqlite)?;
    let connection =
        Connection::open_with_flags(&collection_path, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    let (models_json, decks_json, created): (String, String, i64) =
        connection.query_row("SELECT models,decks,crt FROM col", [], |row| {
            Ok((row.get(0)?, row.get(1)?, row.get(2)?))
        })?;
    let models: HashMap<String, Value> = serde_json::from_str(&models_json)?;
    let decks: HashMap<String, Value> = serde_json::from_str(&decks_json)?;
    let deck_names = decks
        .iter()
        .filter_map(|(id, deck)| {
            Some((
                id.parse::<i64>().ok()?,
                deck.get("name")?.as_str()?.to_string(),
            ))
        })
        .collect::<HashMap<_, _>>();
    let mut source_cards = HashMap::<i64, Vec<SourceCard>>::new();
    let mut statement = connection.prepare("SELECT nid,did,ord,queue,due,ivl FROM cards")?;
    let rows = statement.query_map([], |row| {
        Ok((
            row.get::<_, i64>(0)?,
            SourceCard {
                deck_id: row.get(1)?,
                ordinal: row.get(2)?,
                queue: row.get(3)?,
                due: row.get(4)?,
                interval: row.get(5)?,
            },
        ))
    })?;
    for row in rows {
        let (note_id, card) = row?;
        source_cards.entry(note_id).or_default().push(card);
    }
    let media = read_media(&mut archive)?;
    let media_count = media.len();
    let mut warnings = Vec::new();
    if models_json.trim() == "{}" || decks_json.trim() == "{}" {
        warnings.push("Diese Sammlung verwendet ein neueres Anki-Schema. Inhalte werden soweit möglich importiert.".into());
    }
    let mut notes = Vec::new();
    let mut statement = connection.prepare("SELECT id,mid,flds,tags FROM notes")?;
    let rows = statement.query_map([], |row| {
        Ok((
            row.get::<_, i64>(0)?,
            row.get::<_, i64>(1)?,
            row.get::<_, String>(2)?,
            row.get::<_, String>(3)?,
        ))
    })?;
    for row in rows {
        let (note_id, model_id, fields, tags) = row?;
        let model = models.get(&model_id.to_string());
        let is_cloze = model
            .and_then(|value| value.get("type"))
            .and_then(Value::as_i64)
            == Some(1)
            || model
                .and_then(|value| value.get("name"))
                .and_then(Value::as_str)
                .is_some_and(|name| name.to_lowercase().contains("cloze"));
        let mut fields = fields
            .split('\u{1f}')
            .map(html_to_markdown)
            .collect::<Vec<_>>();
        if fields.is_empty() {
            continue;
        }
        let front = fields.remove(0);
        let back = fields.join("\n\n");
        let active_cards = source_cards
            .get(&note_id)
            .cloned()
            .unwrap_or_default()
            .into_iter()
            .filter(|card| card.queue >= 0)
            .collect::<Vec<_>>();
        let deck_name = active_cards
            .first()
            .and_then(|card| deck_names.get(&card.deck_id))
            .cloned()
            .unwrap_or_else(|| "Anki-Import".into());
        if is_cloze {
            let kind = "cloze".to_string();
            let indices = cloze_indices(&front).unwrap_or_else(|_| vec![1]);
            let mut cards = active_cards
                .iter()
                .map(|card| CardSeed {
                    cloze_index: card.ordinal + 1,
                    scheduling: scheduling_from_anki(card, created),
                })
                .collect::<Vec<_>>();
            if cards.is_empty() {
                cards = indices
                    .into_iter()
                    .map(|index| CardSeed {
                        cloze_index: index,
                        scheduling: new_scheduling(now()),
                    })
                    .collect();
            }
            notes.push(ImportedNote {
                deck_name,
                note: NoteInput {
                    deck_id: String::new(),
                    kind,
                    front,
                    back,
                    tags: clean_tags(&tags),
                    case_sensitive: None,
                    ignore_whitespace: None,
                    occlusions: None,
                    hint: String::new(),
                },
                cards,
            });
        } else {
            let selected = if active_cards.is_empty() {
                vec![SourceCard {
                    deck_id: 0,
                    ordinal: 0,
                    queue: 0,
                    due: 0,
                    interval: 0,
                }]
            } else {
                active_cards
            };
            for card in selected {
                let reverse = card.ordinal > 0;
                notes.push(ImportedNote {
                    deck_name: deck_names
                        .get(&card.deck_id)
                        .cloned()
                        .unwrap_or_else(|| deck_name.clone()),
                    note: NoteInput {
                        deck_id: String::new(),
                        kind: "basic".into(),
                        front: if reverse { back.clone() } else { front.clone() },
                        back: if reverse { front.clone() } else { back.clone() },
                        tags: clean_tags(&tags),
                        case_sensitive: None,
                        ignore_whitespace: None,
                        occlusions: None,
                        hint: String::new(),
                    },
                    cards: vec![CardSeed {
                        cloze_index: 0,
                        scheduling: scheduling_from_anki(&card, created),
                    }],
                });
            }
        }
    }
    if notes.is_empty() {
        warnings.push("Es wurden keine importierbaren Notizen gefunden.".into());
    }
    let summary = ImportSummary {
        decks: notes
            .iter()
            .map(|note| &note.deck_name)
            .collect::<std::collections::HashSet<_>>()
            .len(),
        notes: notes.len(),
        cards: notes.iter().map(|note| note.cards.len()).sum(),
        media: media_count,
        warnings: warnings.clone(),
    };
    Ok(ParsedApkg {
        notes,
        media,
        summary,
    })
}

pub fn extract_media(parsed: &ParsedApkg, media_dir: &Path) -> Result<usize, AppError> {
    std::fs::create_dir_all(media_dir)?;
    let mut count = 0;
    for media in &parsed.media {
        let safe_name = Path::new(&media.name)
            .file_name()
            .and_then(|name| name.to_str())
            .ok_or_else(|| AppError::Message("Ungültiger Mediendateiname im APKG.".into()))?;
        let mut target = PathBuf::from(media_dir);
        target.push(safe_name);
        std::fs::write(target, &media.bytes)?;
        count += 1;
    }
    Ok(count)
}

fn read_media(archive: &mut ZipArchive<File>) -> Result<Vec<MediaFile>, AppError> {
    let mut mapping = String::new();
    match archive.by_name("media") {
        Ok(mut file) => {
            file.read_to_string(&mut mapping)?;
        }
        Err(_) => return Ok(Vec::new()),
    }
    let mapping: HashMap<String, String> = match serde_json::from_str(&mapping) {
        Ok(mapping) => mapping,
        Err(_) => return Ok(Vec::new()),
    };
    let mut media = Vec::new();
    for (index, name) in mapping {
        if let Ok(mut file) = archive.by_name(&index) {
            let mut bytes = Vec::new();
            file.read_to_end(&mut bytes)?;
            media.push(MediaFile { name, bytes });
        }
    }
    Ok(media)
}

fn scheduling_from_anki(
    card: &SourceCard,
    collection_created: i64,
) -> crate::models::SchedulingState {
    let timestamp = now();
    let state = match card.queue {
        1 => 1,
        2 => 2,
        3 => 3,
        _ => 0,
    };
    let due = match card.queue {
        1 | 3 if card.due > 1_000_000_000 => card.due * 1000,
        2 => (collection_created + card.due * 86_400) * 1000,
        _ => timestamp,
    };
    let stability = (card.interval.max(0) as f64).max(if state == 2 { 0.1 } else { 0.0 });
    crate::models::SchedulingState {
        due,
        stability,
        stability_fast: stability,
        difficulty: if state == 0 { 0.0 } else { 5.0 },
        elapsed_days: 0.0,
        scheduled_days: card.interval.max(0) as f64,
        learning_steps: 0,
        reps: 0,
        lapses: 0,
        state,
        last_review: if state == 0 { None } else { Some(timestamp) },
    }
}

fn html_to_markdown(html: &str) -> String {
    htmd::convert(html)
        .unwrap_or_else(|_| html.to_string())
        .replace("<br>", "\n")
        .trim()
        .to_string()
}

fn clean_tags(tags: &str) -> String {
    tags.split_whitespace()
        .filter(|tag| !tag.starts_with("marked"))
        .collect::<Vec<_>>()
        .join(" ")
}
