import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

typedef Clock = int Function();
typedef IdGenerator = String Function();

final class AppDatabase {
  AppDatabase._(this.db, this.clock, this.idGenerator);

  final Database db;
  final Clock clock;
  final IdGenerator idGenerator;

  static Future<AppDatabase> open({
    String path = 'mnemosyne.db',
    DatabaseFactory? factory,
    Clock? clock,
    IdGenerator? idGenerator,
  }) async {
    const uuid = Uuid();
    final database = await (factory ?? databaseFactory).openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 5,
        onConfigure: (db) async {
          await _migrateNoteKinds(db);
          await db.execute('PRAGMA foreign_keys = ON');
          await db.execute('PRAGMA busy_timeout = 5000');
        },
        onCreate: (db, version) async {
          final batch = db.batch();
          for (final statement in _schema) {
            batch.execute(statement);
          }
          await batch.commit(noResult: true);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await db.execute(_scoreSnapshotsTable);
          if (oldVersion < 3) await _addNoteHints(db);
          if (oldVersion < 4) {
            await db.execute(
              'ALTER TABLE deck_folders ADD COLUMN parent_id TEXT',
            );
          }
          if (oldVersion < 5) await _dropReviewLogCardKey(db);
        },
      ),
    );
    return AppDatabase._(
      database,
      clock ?? () => DateTime.now().millisecondsSinceEpoch,
      idGenerator ?? uuid.v4,
    );
  }

  Future<void> close() => db.close();
}

const _notesTable = '''CREATE TABLE notes (
    id TEXT PRIMARY KEY,
    deck_id TEXT NOT NULL REFERENCES decks(id),
    kind TEXT NOT NULL CHECK(kind IN ('basic', 'reversed', 'typein', 'cloze')),
    front TEXT NOT NULL,
    back TEXT NOT NULL DEFAULT '',
    tags TEXT NOT NULL DEFAULT '',
    answer_config TEXT NOT NULL DEFAULT '{}',
    hint TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER
  )''';

/// Widens the notes' kind constraint of databases created before reversed
/// and type-in cards. SQLite cannot change a CHECK constraint in place, so the
/// table is rebuilt; this runs before foreign keys are switched on, because
/// the cards' references cannot survive the rebuild while they are enforced.
Future<void> _migrateNoteKinds(Database db) async {
  final legacy =
      Sqflite.firstIntValue(
        await db.rawQuery("""SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'notes'
                AND sql LIKE '%CHECK(kind IN (''basic'', ''cloze''))%'"""),
      ) ==
      1;
  if (!legacy) return;
  await db.transaction((txn) async {
    await txn.execute(
      _notesTable.replaceFirst('TABLE notes', 'TABLE notes_new'),
    );
    await txn.execute(
      '''INSERT INTO notes_new (id, deck_id, kind, front, back, tags, created_at, updated_at, deleted_at)
        SELECT id, deck_id, kind, front, back, tags, created_at, updated_at, deleted_at FROM notes''',
    );
    await txn.execute('DROP TABLE notes');
    await txn.execute('ALTER TABLE notes_new RENAME TO notes');
    await txn.execute(
      'CREATE INDEX idx_notes_deck ON notes(deck_id, deleted_at)',
    );
  });
}

Future<void> _dropReviewLogCardKey(Database db) async {
  await db.execute(
    _reviewLogsTable.replaceFirst('TABLE review_logs', 'TABLE review_logs_new'),
  );
  await db.execute('INSERT INTO review_logs_new SELECT * FROM review_logs');
  await db.execute('DROP TABLE review_logs');
  await db.execute('ALTER TABLE review_logs_new RENAME TO review_logs');
  await db.execute(
    'CREATE INDEX idx_review_logs_date ON review_logs(reviewed_at)',
  );
  await db.execute(
    'CREATE INDEX idx_review_logs_card ON review_logs(card_id, reviewed_at)',
  );
}

/// A rebuild by [_migrateNoteKinds] already created the column.
Future<void> _addNoteHints(Database db) async {
  final columns = await db.rawQuery('PRAGMA table_info(notes)');
  if (columns.any((column) => column['name'] == 'hint')) return;
  await db.execute(
    "ALTER TABLE notes ADD COLUMN hint TEXT NOT NULL DEFAULT ''",
  );
}

// Local-only history for the weekly score change; derived data, never synced.
const _scoreSnapshotsTable = '''CREATE TABLE score_snapshots (
    day TEXT PRIMARY KEY,
    value INTEGER NOT NULL
  )''';

// Logs outlive their cards: another device may sync a log whose card was deleted
// before it ever synced, so card_id deliberately has no foreign key.
const _reviewLogsTable = '''CREATE TABLE review_logs (
    id TEXT PRIMARY KEY,
    card_id TEXT NOT NULL,
    rating INTEGER NOT NULL,
    review_duration_ms INTEGER NOT NULL DEFAULT 0,
    reviewed_at INTEGER NOT NULL,
    previous_state INTEGER NOT NULL,
    previous_json TEXT NOT NULL,
    next_json TEXT NOT NULL
  )''';

const _schema = <String>[
  '''CREATE TABLE deck_folders (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    icon TEXT NOT NULL DEFAULT '',
    position INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER,
    parent_id TEXT
  )''',
  '''CREATE TABLE decks (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    favorite INTEGER NOT NULL DEFAULT 0,
    new_cards_per_day INTEGER NOT NULL DEFAULT 20,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER,
    folder_id TEXT REFERENCES deck_folders(id),
    icon TEXT NOT NULL DEFAULT '',
    position INTEGER NOT NULL DEFAULT 0
  )''',
  _notesTable,
  '''CREATE TABLE cards (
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
  )''',
  _reviewLogsTable,
  '''CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)''',
  '''CREATE TABLE sync_entities (
    entity_type TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    version INTEGER NOT NULL,
    sequence INTEGER NOT NULL,
    PRIMARY KEY(entity_type, entity_id)
  )''',
  '''CREATE TABLE sync_outbox (
    position INTEGER PRIMARY KEY AUTOINCREMENT,
    entity_type TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    base_version INTEGER NOT NULL,
    payload_json TEXT NOT NULL,
    deleted INTEGER NOT NULL DEFAULT 0,
    batch_id TEXT,
    state TEXT NOT NULL DEFAULT 'pending'
  )''',
  '''CREATE TABLE sync_batches (
    id TEXT PRIMARY KEY,
    request_json TEXT NOT NULL,
    response_json TEXT,
    state TEXT NOT NULL,
    created_at INTEGER NOT NULL
  )''',
  '''CREATE TABLE sync_conflicts (
    entity_type TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    local_outbox_id INTEGER NOT NULL UNIQUE,
    remote_json TEXT NOT NULL,
    PRIMARY KEY(entity_type, entity_id)
  )''',
  '''CREATE TABLE sync_state (
    id INTEGER PRIMARY KEY CHECK(id = 1),
    cursor TEXT
  )''',
  _scoreSnapshotsTable,
  'CREATE INDEX idx_notes_deck ON notes(deck_id, deleted_at)',
  'CREATE INDEX idx_cards_queue ON cards(deck_id, state, due, deleted_at)',
  'CREATE INDEX idx_cards_note ON cards(note_id, cloze_index)',
  'CREATE INDEX idx_review_logs_date ON review_logs(reviewed_at)',
  'CREATE INDEX idx_review_logs_card ON review_logs(card_id, reviewed_at)',
  'CREATE INDEX idx_outbox_pending ON sync_outbox(state, batch_id, position)',
  "INSERT INTO sync_state(id, cursor) VALUES (1, NULL)",
  '''INSERT INTO settings(key, value) VALUES
    ('new_cards_per_day', '20'),
    ('desired_retention', '0.9'),
    ('theme', 'system'),
    ('language', 'de'),
    ('notifications_enabled', 'false'),
    ('notification_hour', '18'),
    ('notification_minute', '0'),
    ('notification_skip_weekends', 'false'),
    ('ai_base_url', 'https://api.openai.com/v1'),
    ('ai_model', 'gpt-4o-mini')''',
];
