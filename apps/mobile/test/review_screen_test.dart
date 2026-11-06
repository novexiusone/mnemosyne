import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/app/theme.dart';
import 'package:mnemosyne_mobile/features/review/review_screen.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  /// The database runs on real async, which the widget clock does not advance.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a card starts hidden, shows its answer and can be rated', (
    tester,
  ) async {
    final store = (await tester.runAsync(() async {
      final store = LocalStore(
        await AppDatabase.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        ),
      );
      final deck = await store.createDeck(const DeckInput(name: 'Netze'));
      await store.createNote(
        NoteInput(
          deckId: deck.id,
          kind: CardKind.basic,
          front: 'OSI-Schicht **eins**',
          back: 'Bitübertragung',
        ),
      );
      return store;
    }))!;
    addTearDown(() => tester.runAsync(store.close));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: ReviewScreen(store: store),
      ),
    );
    await settle(tester);

    expect(find.text('Antwort zeigen'), findsOneWidget);
    expect(find.text('Bitübertragung'), findsNothing);
    expect(find.text('Gut'), findsNothing);
    final question = tester.widget<RichText>(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().startsWith('OSI-Schicht'),
      ),
    );
    expect(question.textAlign, TextAlign.center);

    await tester.tap(find.text('Antwort zeigen'));
    await settle(tester);

    expect(find.text('Bitübertragung'), findsOneWidget);
    expect(find.text('Antwort zeigen'), findsNothing);

    await tester.tap(find.text('Gut'));
    await settle(tester);

    expect(find.text('Für heute geschafft'), findsOneWidget);
    final queue = await tester.runAsync(store.reviewQueue);
    expect(queue, isEmpty);
  });

  testWidgets('a hint appears only on request and only when the card has one', (
    tester,
  ) async {
    final store = (await tester.runAsync(() async {
      final store = LocalStore(
        await AppDatabase.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        ),
      );
      final deck = await store.createDeck(const DeckInput(name: 'Netze'));
      await store.createNote(
        NoteInput(
          deckId: deck.id,
          kind: CardKind.basic,
          front: 'Frage',
          back: 'Antwort',
          hint: ' Denk an Pakete ',
        ),
      );
      return store;
    }))!;
    addTearDown(() => tester.runAsync(store.close));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: ReviewScreen(store: store),
      ),
    );
    await settle(tester);

    expect(find.text('Denk an Pakete'), findsNothing);
    await tester.tap(find.text('Hinweis'));
    await tester.pump();
    expect(find.text('Denk an Pakete'), findsOneWidget);
  });

  Future<LocalStore> oneCardStore(WidgetTester tester) async {
    final store = (await tester.runAsync(() async {
      final store = LocalStore(
        await AppDatabase.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        ),
      );
      final deck = await store.createDeck(const DeckInput(name: 'Netze'));
      await store.createNote(
        NoteInput(
          deckId: deck.id,
          kind: CardKind.basic,
          front: 'Frage',
          back: 'Antwort',
        ),
      );
      return store;
    }))!;
    addTearDown(() => tester.runAsync(store.close));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: ReviewScreen(store: store),
      ),
    );
    await settle(tester);
    return store;
  }

  testWidgets('swiping up shows the answer', (tester) async {
    await oneCardStore(tester);
    expect(find.text('Antwort'), findsNothing);

    await tester.drag(find.text('Frage'), const Offset(0, -200));
    await settle(tester);

    expect(find.text('Antwort'), findsOneWidget);
    expect(find.text('Nochmal'), findsWidgets);
  });

  testWidgets('swiping right rates the card as again without showing it', (
    tester,
  ) async {
    final store = await oneCardStore(tester);

    await tester.drag(find.text('Frage'), const Offset(300, 0));
    await settle(tester);

    final logs = await tester.runAsync(
      () => store.database.db.query('review_logs'),
    );
    expect(logs!.single['rating'], Rating.again.value);
    expect(find.text('Frage'), findsOneWidget, reason: 'again brings it back');
    expect(find.text('Antwort'), findsNothing);
  });

  testWidgets('a short swipe changes nothing', (tester) async {
    final store = await oneCardStore(tester);

    await tester.drag(find.text('Frage'), const Offset(30, 0));
    await settle(tester);

    final logs = await tester.runAsync(
      () => store.database.db.query('review_logs'),
    );
    expect(logs, isEmpty);
  });
}
