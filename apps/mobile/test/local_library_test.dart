import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late LocalStore store;
  var now = 1700000000000;
  var id = 0;

  setUp(() async {
    final database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
      clock: () => now,
      idGenerator: () => 'id-${++id}',
    );
    store = LocalStore(database);
  });

  tearDown(() => store.close());

  test(
    'folders nest on creation and move, but never into themselves',
    () async {
      final top = await store.createFolder(const DeckFolderInput(name: 'Top'));
      final sub = await store.createFolder(
        DeckFolderInput(name: 'Sub', parentId: top.id),
      );
      expect(sub.parentId, top.id);

      await expectLater(
        store.moveFolder(top.id, sub.id),
        throwsA(isA<ValidationException>()),
      );

      final moved = await store.moveFolder(sub.id, null);
      expect(moved.parentId, isNull);
    },
  );

  test('folders, decks and settings use validated local-first CRUD', () async {
    final folder = await store.createFolder(
      const DeckFolderInput(name: ' Science '),
    );
    final deck = await store.createDeck(
      DeckInput(name: ' Biology ', folderId: folder.id, newCardsPerDay: 1),
    );

    expect((await store.listFolders()).single.name, 'Science');
    expect((await store.listDecks()).single.folderId, folder.id);

    final settings = await store.updateSettings(
      const Settings(desiredRetention: 0.85, notificationsEnabled: true),
    );
    expect(settings.desiredRetention, 0.85);
    expect((await store.getSettings()).notificationsEnabled, isTrue);

    await store.deleteFolder(folder.id);
    expect((await store.listDecks()).single.folderId, isNull);
    expect(deck.name, 'Biology');
  });

  test(
    'note updates preserve matching cards and reconcile cloze gaps',
    () async {
      final deck = await store.createDeck(const DeckInput(name: 'Deck'));
      final note = await store.createNote(
        NoteInput(
          deckId: deck.id,
          kind: CardKind.cloze,
          front: '{{c1::A}} and {{c2::B}}',
        ),
      );

      var cards = await store.reviewQueue(deckId: deck.id);
      expect(cards.map((card) => card.clozeIndex), [1, 2]);
      final firstCardId = cards.first.id;

      await store.updateNote(
        note.id,
        NoteInput(
          deckId: deck.id,
          kind: CardKind.cloze,
          front: '{{c1::Changed}} and {{c3::C}}',
        ),
      );

      cards = await store.reviewQueue(deckId: deck.id);
      expect(cards.map((card) => card.clozeIndex), [1, 3]);
      expect(cards.first.id, firstCardId);
      expect(cards.first.front, contains('Changed'));
    },
  );

  test('review queue enforces each deck daily new-card allowance', () async {
    final deck = await store.createDeck(
      const DeckInput(name: 'Limited', newCardsPerDay: 1),
    );
    for (var index = 0; index < 2; index++) {
      await store.createNote(
        NoteInput(
          deckId: deck.id,
          kind: CardKind.basic,
          front: 'Question $index',
        ),
      );
    }

    expect(await store.reviewQueue(deckId: deck.id), hasLength(1));
    now += 86400000;
    expect(await store.reviewQueue(deckId: deck.id), hasLength(1));
  });
}
