import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _day = 86400000;

void main() {
  setUpAll(sqfliteFfiInit);

  late LocalStore store;
  var now = DateTime(2026, 11, 2, 9).millisecondsSinceEpoch;

  setUp(() async {
    now = DateTime(2026, 11, 2, 9).millisecondsSinceEpoch;
    var id = 0;
    store = LocalStore(
      await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        clock: () => now,
        idGenerator: () => 'id-${++id}',
      ),
    );
    addTearDown(store.close);
    final deck = await store.createDeck(const DeckInput(name: 'Biology'));
    await store.createNote(
      NoteInput(deckId: deck.id, kind: CardKind.basic, front: 'Cell'),
    );
  });

  test('score is absent until a card has been reviewed', () async {
    expect(await store.currentScore(), isNull);
  });

  test('a fresh review scores full memory and punctuality', () async {
    final card = (await store.reviewQueue()).single;
    await store.reviewCard(card.id, Rating.good);

    final score = (await store.currentScore())!;

    expect(score.memory, 1);
    expect(score.punctuality, 1);
    expect(score.activeDays, 1);
    expect(score.windowDays, 14);
    expect(score.value, (100 * (0.6 + 0.25 + 0.15 / 14)).round());
    expect(score.weeklyChange, isNull);
  });

  test('neglect lowers the score and is reported as weekly change', () async {
    final card = (await store.reviewQueue()).single;
    await store.reviewCard(card.id, Rating.good);
    final first = (await store.currentScore())!;

    now += 30 * _day;
    final neglected = (await store.currentScore())!;
    expect(neglected.memory, lessThan(first.memory));
    expect(neglected.punctuality, 0);
    expect(neglected.activeDays, 0);
    expect(neglected.weeklyChange, isNull);

    now += 7 * _day;
    final later = (await store.currentScore())!;
    expect(later.weeklyChange, later.value - neglected.value);
  });
}
