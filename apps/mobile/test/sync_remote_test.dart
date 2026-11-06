import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'auth_test.dart' show session;
import 'sync_test.dart' show FakeSyncServer;

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'remote cards, logs and settings apply and deck tombstones propagate',
    () async {
      var id = 0;
      final database = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        clock: () => 1700000000000,
        idGenerator: () => 'id-${++id}',
      );
      final store = LocalStore(database);
      final server = FakeSyncServer()..pullLimit = 10;
      final secrets = MemorySecureStore();
      final cipher = ContentCipher(secrets);
      await cipher.initialize();
      final auth = AuthClient(
        baseUri: Uri.parse('http://localhost:3000'),
        secureStore: secrets,
        httpClient: MockClient(server.handle),
        clock: () => 1700000000000,
      );
      await auth.saveSession(session(expires: 1800000000000));
      final sync = SyncService(
        database: database,
        auth: auth,
        cipher: cipher,
        aiConfig: AiConfigStore(MemorySecureStore()),
      );
      const deck = Deck(
        id: 'deck',
        name: 'Deck',
        description: '',
        favorite: false,
        newCardsPerDay: 20,
        createdAt: 1,
        updatedAt: 1,
      );
      const note = NoteView(
        id: 'note',
        deckId: 'deck',
        deckName: '',
        kind: CardKind.basic,
        front: 'Front',
        back: 'Back',
        tags: '',
        createdAt: 1,
        updatedAt: 1,
      );
      final scheduling = SchedulingState.initial(1);
      final card = CardView(
        id: 'card',
        noteId: 'note',
        deckId: 'deck',
        deckName: '',
        kind: CardKind.basic,
        front: '',
        back: '',
        tags: '',
        clozeIndex: 0,
        scheduling: scheduling,
      );
      final next = scheduling.copyWith(
        due: 2,
        stability: 1,
        stabilityFast: 0.8,
        difficulty: 5,
        reps: 1,
        state: 2,
        lastReview: 1,
      );
      final log = ReviewLog(
        id: 'review',
        cardId: 'card',
        rating: Rating.good,
        reviewDurationMs: 10,
        reviewedAt: 1700000000000,
        previous: scheduling,
        next: next,
      );
      var sequence = 0;
      Future<void> insert(
        String type,
        String entityId,
        Map<String, Object?> payload,
      ) async {
        server.insert(
          await cipher.encrypt(
            entityType: type,
            entityId: entityId,
            payload: payload,
          ),
          1,
          ++sequence,
        );
      }

      await insert('deck', 'deck', deck.toJson());
      await insert('note', 'note', note.toJson());
      await insert('card', 'card', card.toJson());
      await insert('review_log', 'review', log.toJson());
      await insert('setting', 'language', {'key': 'language', 'value': 'en'});

      await sync.pullRemote();

      expect((await store.reviewQueue()).single.id, 'card');
      expect((await store.getDashboard()).totalReviews, 1);
      expect((await store.getSettings()).language, 'en');

      server.insert(
        await cipher.encrypt(
          entityType: 'deck',
          entityId: 'deck',
          payload: deck.toJson(),
          deleted: true,
        ),
        2,
        ++sequence,
        deleted: true,
      );
      await sync.pullRemote();

      expect(await store.listDecks(), isEmpty);
      expect(await store.listNotes(), isEmpty);
      expect(await store.reviewQueue(), isEmpty);
      expect((await store.getDashboard()).totalReviews, 1);
      await store.close();
    },
  );

  test('a review log survives without its card, so sync keeps going', () async {
    final database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    addTearDown(database.close);
    final server = FakeSyncServer()..pullLimit = 10;
    final secrets = MemorySecureStore();
    final cipher = ContentCipher(secrets);
    await cipher.initialize();
    final auth = AuthClient(
      baseUri: Uri.parse('http://localhost:3000'),
      secureStore: secrets,
      httpClient: MockClient(server.handle),
      clock: () => 1700000000000,
    );
    await auth.saveSession(session(expires: 1800000000000));
    final sync = SyncService(
      database: database,
      auth: auth,
      cipher: cipher,
      aiConfig: AiConfigStore(MemorySecureStore()),
    );
    final scheduling = SchedulingState.initial(1);
    final log = ReviewLog(
      id: 'orphan',
      cardId: 'never-synced',
      rating: Rating.good,
      reviewDurationMs: 10,
      reviewedAt: 1700000000000,
      previous: scheduling,
      next: scheduling,
    );
    server.insert(
      await cipher.encrypt(
        entityType: 'review_log',
        entityId: 'orphan',
        payload: log.toJson(),
      ),
      1,
      1,
    );

    await sync.pullRemote();

    expect((await LocalStore(database).getDashboard()).totalReviews, 1);
  });

  test('upgrading keeps review logs and drops their card key', () async {
    final directory = await Directory.systemTemp.createTemp('mnemosyne');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/upgrade.db';
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, version) async {
          await db.execute('CREATE TABLE cards (id TEXT PRIMARY KEY)');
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
          await db.insert('cards', {'id': 'card'});
          await db.insert('review_logs', _logRow('kept', 'card'));
        },
      ),
    );
    await legacy.close();

    final upgraded = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    addTearDown(upgraded.close);

    await upgraded.db.insert('review_logs', _logRow('orphan', 'gone'));
    final ids = await upgraded.db.query('review_logs', orderBy: 'id');
    expect(ids.map((row) => row['id']), ['kept', 'orphan']);
  });
}

Map<String, Object?> _logRow(String id, String cardId) => {
  'id': id,
  'card_id': cardId,
  'rating': 3,
  'reviewed_at': 1,
  'previous_state': 0,
  'previous_json': '{}',
  'next_json': '{}',
};
