use rusqlite::Connection;

const SCHEMA: &str = r#"
CREATE TABLE IF NOT EXISTS deck_folders (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    icon TEXT NOT NULL DEFAULT '',
    position INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER
);
CREATE TABLE IF NOT EXISTS decks (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    favorite INTEGER NOT NULL DEFAULT 0,
    new_cards_per_day INTEGER NOT NULL DEFAULT 20,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER
);
CREATE TABLE IF NOT EXISTS notes (
    id TEXT PRIMARY KEY,
    deck_id TEXT NOT NULL REFERENCES decks(id),
    kind TEXT NOT NULL CHECK(kind IN ('basic', 'cloze', 'reversed', 'typein', 'image_occlusion')),
    front TEXT NOT NULL,
    back TEXT NOT NULL DEFAULT '',
    tags TEXT NOT NULL DEFAULT '',
    answer_config TEXT NOT NULL DEFAULT '{}',
    occlusions TEXT NOT NULL DEFAULT '[]',
    hint TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER
);
CREATE TABLE IF NOT EXISTS cards (
    id TEXT PRIMARY KEY,
    note_id TEXT NOT NULL REFERENCES notes(id),
    deck_id TEXT NOT NULL REFERENCES decks(id),
    cloze_index INTEGER NOT NULL DEFAULT 0,
    due INTEGER NOT NULL,
    stability REAL NOT NULL DEFAULT 0,
    stability_fast REAL NOT NULL DEFAULT 0,
    difficulty REAL NOT NULL DEFAULT 0,
    elapsed_days REAL NOT NULL DEFAULT 0,
    scheduled_days REAL NOT NULL DEFAULT 0,
    learning_steps INTEGER NOT NULL DEFAULT 0,
    reps INTEGER NOT NULL DEFAULT 0,
    lapses INTEGER NOT NULL DEFAULT 0,
    state INTEGER NOT NULL DEFAULT 0,
    last_review INTEGER,
    deleted_at INTEGER
);
CREATE TABLE IF NOT EXISTS review_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    card_id TEXT NOT NULL REFERENCES cards(id),
    rating INTEGER NOT NULL,
    review_duration_ms INTEGER NOT NULL DEFAULT 0,
    reviewed_at INTEGER NOT NULL,
    previous_state INTEGER NOT NULL,
    previous_json TEXT NOT NULL,
    next_json TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS sync_entities (
    entity_type TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    version INTEGER NOT NULL,
    hash TEXT NOT NULL,
    PRIMARY KEY (entity_type, entity_id)
);
CREATE TABLE IF NOT EXISTS notification_state (
    id INTEGER PRIMARY KEY CHECK(id = 1),
    scheduled_for INTEGER,
    content_hash TEXT,
    request_id TEXT
);
INSERT OR IGNORE INTO notification_state(id) VALUES (1);
CREATE TABLE IF NOT EXISTS score_snapshots (
    day TEXT PRIMARY KEY,
    value INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_notes_deck ON notes(deck_id, deleted_at);
CREATE INDEX IF NOT EXISTS idx_cards_queue ON cards(deck_id, state, due, deleted_at);
CREATE INDEX IF NOT EXISTS idx_cards_note ON cards(note_id, cloze_index);
CREATE INDEX IF NOT EXISTS idx_review_logs_date ON review_logs(reviewed_at);
CREATE INDEX IF NOT EXISTS idx_review_logs_card ON review_logs(card_id, reviewed_at);
INSERT OR IGNORE INTO settings(key, value) VALUES
    ('new_cards_per_day', '20'),
    ('desired_retention', '0.9'),
    ('theme', 'light'),
    ('language', 'de'),
    ('notifications_enabled', 'false'),
    ('notification_hour', '18'),
    ('notification_minute', '0'),
    ('notification_skip_weekends', 'false'),
    ('ai_base_url', 'https://api.openai.com/v1'),
    ('ai_model', 'gpt-4o-mini'),
    ('sync_base_url', 'http://127.0.0.1:4100');
"#;

pub fn migrate(connection: &Connection) -> Result<(), rusqlite::Error> {
    connection.execute_batch(SCHEMA)?;
    ensure_column(connection, "decks", "folder_id", "TEXT")?;
    ensure_column(connection, "decks", "icon", "TEXT NOT NULL DEFAULT ''")?;
    ensure_column(
        connection,
        "decks",
        "position",
        "INTEGER NOT NULL DEFAULT 0",
    )?;
    ensure_column(
        connection,
        "notes",
        "answer_config",
        "TEXT NOT NULL DEFAULT '{}'",
    )?;
    ensure_column(
        connection,
        "notes",
        "occlusions",
        "TEXT NOT NULL DEFAULT '[]'",
    )?;
    migrate_note_kinds(connection)?;
    ensure_column(connection, "notes", "hint", "TEXT NOT NULL DEFAULT ''")?;
    ensure_column(connection, "deck_folders", "parent_id", "TEXT")?;
    ensure_column(connection, "review_logs", "sync_id", "TEXT")?;
    connection.execute_batch(
        "UPDATE review_logs SET sync_id = lower(hex(randomblob(16))) WHERE sync_id IS NULL;
         CREATE UNIQUE INDEX IF NOT EXISTS idx_review_logs_sync_id ON review_logs(sync_id);",
    )?;
    Ok(())
}

fn ensure_column(
    connection: &Connection,
    table: &str,
    column: &str,
    definition: &str,
) -> Result<(), rusqlite::Error> {
    let exists = connection
        .prepare(&format!("PRAGMA table_info({table})"))?
        .query_map([], |row| row.get::<_, String>(1))?
        .any(|name| name.as_deref() == Ok(column));
    if !exists {
        connection.execute(
            &format!("ALTER TABLE {table} ADD COLUMN {column} {definition}"),
            [],
        )?;
    }
    Ok(())
}

fn migrate_note_kinds(connection: &Connection) -> Result<(), rusqlite::Error> {
    let definition: String = connection.query_row(
        "SELECT sql FROM sqlite_master WHERE type='table' AND name='notes'",
        [],
        |row| row.get(0),
    )?;
    if !definition.contains("CHECK(kind IN ('basic', 'cloze'))") {
        return Ok(());
    }
    connection.execute_batch(
        r#"PRAGMA foreign_keys=OFF;
        PRAGMA legacy_alter_table=ON;
        ALTER TABLE notes RENAME TO notes_legacy;
        CREATE TABLE notes (
            id TEXT PRIMARY KEY,
            deck_id TEXT NOT NULL REFERENCES decks(id),
            kind TEXT NOT NULL CHECK(kind IN ('basic', 'cloze', 'reversed', 'typein', 'image_occlusion')),
            front TEXT NOT NULL,
            back TEXT NOT NULL DEFAULT '',
            tags TEXT NOT NULL DEFAULT '',
            answer_config TEXT NOT NULL DEFAULT '{}',
            occlusions TEXT NOT NULL DEFAULT '[]',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER
        );
        INSERT INTO notes (id, deck_id, kind, front, back, tags, answer_config, occlusions, created_at, updated_at, deleted_at)
            SELECT id, deck_id, kind, front, back, tags, answer_config, occlusions, created_at, updated_at, deleted_at FROM notes_legacy;
        DROP TABLE notes_legacy;
        CREATE INDEX IF NOT EXISTS idx_notes_deck ON notes(deck_id, deleted_at);
        PRAGMA foreign_keys=ON;"#,
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn legacy_notes_keep_their_values_when_kinds_are_widened() {
        let connection = Connection::open_in_memory().unwrap();
        connection
            .execute_batch(
                r#"CREATE TABLE decks (
                    id TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    description TEXT NOT NULL DEFAULT '',
                    favorite INTEGER NOT NULL DEFAULT 0,
                    new_cards_per_day INTEGER NOT NULL DEFAULT 20,
                    created_at INTEGER NOT NULL,
                    updated_at INTEGER NOT NULL,
                    deleted_at INTEGER
                );
                CREATE TABLE notes (
                    id TEXT PRIMARY KEY,
                    deck_id TEXT NOT NULL REFERENCES decks(id),
                    kind TEXT NOT NULL CHECK(kind IN ('basic', 'cloze')),
                    front TEXT NOT NULL,
                    back TEXT NOT NULL DEFAULT '',
                    tags TEXT NOT NULL DEFAULT '',
                    created_at INTEGER NOT NULL,
                    updated_at INTEGER NOT NULL,
                    deleted_at INTEGER
                );
                INSERT INTO decks(id, name, created_at, updated_at) VALUES('deck', 'Deck', 1, 1);
                INSERT INTO notes(id, deck_id, kind, front, created_at, updated_at)
                    VALUES('note', 'deck', 'basic', 'Front', 10, 20);"#,
            )
            .unwrap();

        migrate(&connection).unwrap();

        let row: (String, String, i64, i64, Option<i64>) = connection
            .query_row(
                "SELECT answer_config, occlusions, created_at, updated_at, deleted_at FROM notes WHERE id = 'note'",
                [],
                |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?, row.get(4)?)),
            )
            .unwrap();
        assert_eq!(row, ("{}".into(), "[]".into(), 10, 20, None));
        connection
            .execute(
                "INSERT INTO notes(id, deck_id, kind, front, created_at, updated_at) VALUES('typed', 'deck', 'typein', 'Q', 1, 1)",
                [],
            )
            .unwrap();
    }
}
