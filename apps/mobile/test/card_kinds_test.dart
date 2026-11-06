import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/features/create/cloze.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<LocalStore> _store() async {
  var id = 0;
  return LocalStore(
    await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
      clock: () => 1700000000000,
      idGenerator: () => 'id-${++id}',
    ),
  );
}

void main() {
  setUpAll(sqfliteFfiInit);

  test('reversed notes create both directions like the desktop', () async {
    final store = await _store();
    addTearDown(store.close);
    final deck = await store.createDeck(const DeckInput(name: 'Spanisch'));

    await store.createNote(
      NoteInput(
        deckId: deck.id,
        kind: CardKind.reversed,
        front: 'perro',
        back: 'Hund',
      ),
    );

    final cards = await store.database.db.query('cards');
    expect(cards.map((card) => card['cloze_index']), unorderedEquals([0, -1]));
  });

  test('type-in notes need an answer and keep their answer rules', () async {
    final store = await _store();
    addTearDown(store.close);
    final deck = await store.createDeck(const DeckInput(name: 'Chemie'));

    expect(
      () => store.createNote(
        NoteInput(deckId: deck.id, kind: CardKind.typein, front: 'H2O?'),
      ),
      throwsA(isA<ValidationException>()),
    );
    await store.createNote(
      NoteInput(
        deckId: deck.id,
        kind: CardKind.typein,
        front: 'H2O?',
        back: 'Wasser',
        caseSensitive: false,
      ),
    );

    final note = (await store.listNotes()).single;
    expect(note.kind, CardKind.typein);
    expect(note.caseSensitive, isFalse);
    expect(note.ignoreWhitespace, isTrue);
    expect(NoteView.fromJson(note.toJson()).caseSensitive, isFalse);
  });

  test('a version 2 database keeps its notes when upgraded', () async {
    final directory = await Directory.systemTemp.createTemp('mnemosyne');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/legacy.db';
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          await db.execute('CREATE TABLE deck_folders (id TEXT PRIMARY KEY)');
          await db.execute('CREATE TABLE decks (id TEXT PRIMARY KEY)');
          await db.execute('''CREATE TABLE review_logs (
            id TEXT PRIMARY KEY,
            card_id TEXT NOT NULL REFERENCES cards(id),
            rating INTEGER NOT NULL,
            review_duration_ms INTEGER NOT NULL DEFAULT 0,
            reviewed_at INTEGER NOT NULL,
            previous_state INTEGER NOT NULL,
            previous_json TEXT NOT NULL,
            next_json TEXT NOT NULL
          )''');
          await db.execute('''CREATE TABLE notes (
            id TEXT PRIMARY KEY,
            deck_id TEXT NOT NULL REFERENCES decks(id),
            kind TEXT NOT NULL CHECK(kind IN ('basic', 'cloze')),
            front TEXT NOT NULL,
            back TEXT NOT NULL DEFAULT '',
            tags TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER
          )''');
          await db.execute(
            'CREATE INDEX idx_notes_deck ON notes(deck_id, deleted_at)',
          );
          await db.execute('''CREATE TABLE cards (
            id TEXT PRIMARY KEY,
            note_id TEXT NOT NULL REFERENCES notes(id)
          )''');
          await db.insert('decks', {'id': 'deck'});
          await db.insert('notes', {
            'id': 'note',
            'deck_id': 'deck',
            'kind': 'basic',
            'front': 'Front',
            'created_at': 1,
            'updated_at': 2,
          });
          await db.insert('cards', {'id': 'card', 'note_id': 'note'});
        },
      ),
    );
    await legacy.close();

    final upgraded = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    addTearDown(upgraded.close);
    final note = (await upgraded.db.query('notes')).single;

    expect(note['created_at'], 1);
    expect(note['updated_at'], 2);
    expect(note['deleted_at'], isNull);
    expect(note['answer_config'], '{}');
    await upgraded.db.insert('notes', {
      'id': 'reversed',
      'deck_id': 'deck',
      'kind': 'reversed',
      'front': 'A',
      'created_at': 3,
      'updated_at': 3,
    });
    expect((await upgraded.db.rawQuery('PRAGMA foreign_key_check')), isEmpty);
  });

  test('a cloze gap wraps the selection with the next number', () {
    final value = insertClozeGap(
      const TextEditingValue(
        text: '{{c1::Paris}} liegt an der Seine',
        selection: TextSelection(baseOffset: 27, extentOffset: 32),
      ),
    );

    expect(value.text, '{{c1::Paris}} liegt an der {{c2::Seine}}');
    expect(value.selection.baseOffset, value.text.length - 2);
  });
}
