import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'review recording updates FSRS state, immutable log and dashboard',
    () async {
      var id = 0;
      final store = LocalStore(
        await AppDatabase.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
          clock: () => 1700000000000,
          idGenerator: () => 'id-${++id}',
        ),
      );
      addTearDown(store.close);
      final deck = await store.createDeck(
        const DeckInput(name: 'Limited', newCardsPerDay: 1),
      );
      await store.createNote(
        NoteInput(deckId: deck.id, kind: CardKind.basic, front: 'First'),
      );
      await store.createNote(
        NoteInput(deckId: deck.id, kind: CardKind.basic, front: 'Second'),
      );
      final card = (await store.reviewQueue()).single;

      final reviewed = await store.reviewCard(
        card.id,
        Rating.good,
        reviewDurationMs: 1200,
      );

      expect(reviewed.scheduling.due, 1700412795164);
      expect(reviewed.scheduling.stabilityFast, 3.13768);
      expect(await store.reviewQueue(), isEmpty);
      final dashboard = await store.getDashboard();
      expect(dashboard.totalReviews, 1);
      expect(dashboard.retention, 100);
      expect(dashboard.streak, 1);
      expect(await store.database.db.query('review_logs'), hasLength(1));
    },
  );
}
