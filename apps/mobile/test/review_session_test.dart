import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/features/review/review_session.dart';
import 'package:mnemosyne_mobile/features/review/review_text.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

CardView _card({
  CardKind kind = CardKind.basic,
  String front = 'Frage',
  String back = 'Antwort',
  int clozeIndex = 0,
  bool caseSensitive = true,
  bool ignoreWhitespace = true,
}) => CardView(
  id: 'card',
  noteId: 'note',
  deckId: 'deck',
  deckName: 'Deck',
  kind: kind,
  front: front,
  back: back,
  tags: '',
  clozeIndex: clozeIndex,
  scheduling: SchedulingState.initial(0),
  caseSensitive: caseSensitive,
  ignoreWhitespace: ignoreWhitespace,
);

void main() {
  setUpAll(sqfliteFfiInit);

  group('card text', () {
    const text = '{{c1::Paris}} liegt an der {{c2::Seine::Fluss}}';

    test('only the active gap is hidden, with its hint if it has one', () {
      expect(renderCloze(text, 1, false), '**[…]** liegt an der Seine');
      expect(renderCloze(text, 2, false), 'Paris liegt an der **[Fluss]**');
      expect(renderCloze(text, 2, true), 'Paris liegt an der **Seine**');
    });

    test('the second direction of a reversed card swaps the sides', () {
      final card = _card(kind: CardKind.reversed, clozeIndex: -1);
      expect(reviewQuestion(card, revealed: false), 'Antwort');
      expect(reviewAnswer(card), 'Frage');
    });

    test('typed answers follow the rules stored on the card', () {
      final lenient = _card(back: 'H2O|Wasser', caseSensitive: false);
      expect(isCorrectAnswer(lenient, '  wasser '), isTrue);
      expect(isCorrectAnswer(lenient, 'h2o'), isTrue);
      expect(isCorrectAnswer(lenient, 'Luft'), isFalse);
      final strict = _card(back: 'Rom', ignoreWhitespace: false);
      expect(isCorrectAnswer(strict, 'rom'), isFalse);
      expect(isCorrectAnswer(strict, ' Rom'), isFalse);
    });

    test('intervals read like on the desktop', () {
      expect(formatInterval(1 / 1440), '1 Min.');
      expect(formatInterval(10 / 1440), '10 Min.');
      expect(formatInterval(0.5), '12 Std.');
      expect(formatInterval(1), '1 Tag');
      expect(formatInterval(5), '5 Tage');
      expect(formatInterval(61), '2,0 Monate');
      expect(formatInterval(731), '2,0 Jahre');
    });
  });

  group('session', () {
    late LocalStore store;
    late String deckId;
    var now = 1700000000000;

    setUp(() async {
      now = 1700000000000;
      var id = 0;
      store = LocalStore(
        await AppDatabase.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
          clock: () => now,
          idGenerator: () => 'id-${++id}',
        ),
      );
      deckId = (await store.createDeck(const DeckInput(name: 'Deck'))).id;
    });

    tearDown(() => store.close());

    test('ratings are saved and the session ends with a summary', () async {
      for (final front in ['Eins', 'Zwei']) {
        await store.createNote(
          NoteInput(deckId: deckId, kind: CardKind.basic, front: front),
        );
      }
      final session = ReviewSession(store, deckId: deckId);
      await session.load();
      expect(session.total, 2);
      expect(session.intervalFor(Rating.good), greaterThan(1));

      await session.rate(Rating.good);
      expect(session.reviewed, 0, reason: 'nothing is rated before revealing');

      session.reveal();
      await session.rate(Rating.good);
      expect(session.revealed, isFalse);
      session.reveal();
      await session.rate(Rating.easy);

      expect(session.current, isNull);
      expect(session.results, {Rating.good: 1, Rating.easy: 1});
      expect(await store.reviewQueue(deckId: deckId), isEmpty);
    });

    test('a failed card comes back once it is due again', () async {
      await store.createNote(
        NoteInput(deckId: deckId, kind: CardKind.basic, front: 'Eins'),
      );
      final session = ReviewSession(store, deckId: deckId);
      await session.load();
      session.reveal();
      await session.rate(Rating.again);
      expect(session.current, isNull);

      now += 2 * 60 * 1000;
      await session.load();

      expect(session.current?.front, 'Eins');
      expect(session.current?.scheduling.state, 1);
      expect(session.total, 2);
      expect(session.reviewed, 1);
    });

    test('typed answers use the rules saved with the note', () async {
      await store.createNote(
        NoteInput(
          deckId: deckId,
          kind: CardKind.typein,
          front: 'H2O?',
          back: 'Wasser',
          caseSensitive: false,
        ),
      );
      final session = ReviewSession(store, deckId: deckId);
      await session.load();

      session.reveal(typed: 'wasser');

      expect(session.typedCorrectly, isTrue);
    });
  });
}
