import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/app/theme.dart';
import 'package:mnemosyne_mobile/features/decks/deck_library.dart';
import 'package:mnemosyne_mobile/features/decks/decks_screen.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';

Deck _deck(String name, {String? folderId, bool favorite = false}) => Deck(
  id: name,
  name: name,
  description: '',
  favorite: favorite,
  newCardsPerDay: 20,
  createdAt: 0,
  updatedAt: 0,
  newCount: 3,
  dueCount: 5,
  totalCount: 40,
  folderId: folderId,
);

const _folders = [
  DeckFolder(
    id: 'f2',
    name: 'Sprachen',
    icon: '',
    position: 1,
    createdAt: 0,
    updatedAt: 0,
  ),
  DeckFolder(
    id: 'f1',
    name: 'Medizin',
    icon: '',
    position: 0,
    createdAt: 0,
    updatedAt: 0,
  ),
];

final _decks = [
  _deck('Biologie', favorite: true),
  _deck('Anatomie', folderId: 'f1'),
  _deck('Spanisch', folderId: 'f2'),
];

void main() {
  test('groups loose decks first, then folders by position', () {
    final sections = groupDecks(_decks, _folders);

    expect(sections.map((section) => section.folder?.name), [
      null,
      'Medizin',
      'Sprachen',
    ]);
  });

  test(
    'subfolders follow their parent and search keeps the way to a match',
    () {
      const folders = [
        DeckFolder(
          id: 'top',
          name: 'Oben',
          icon: '',
          position: 0,
          createdAt: 0,
          updatedAt: 0,
        ),
        DeckFolder(
          id: 'other',
          name: 'Daneben',
          icon: '',
          position: 1,
          createdAt: 0,
          updatedAt: 0,
        ),
        DeckFolder(
          id: 'sub',
          name: 'Unter',
          icon: '',
          position: 2,
          createdAt: 0,
          updatedAt: 0,
          parentId: 'top',
        ),
      ];
      final decks = [_deck('Spanisch', folderId: 'sub')];

      final all = groupDecks(decks, folders);
      expect(all.map((section) => section.folder?.id), ['top', 'sub', 'other']);
      expect(all.map((section) => section.depth), [0, 1, 0]);

      final found = groupDecks(decks, folders, query: 'span');
      expect(found.map((section) => section.folder?.id), ['top', 'sub']);
      expect(folderPath(folders[2], folders), 'Oben / Unter');
    },
  );

  test('search keeps only matching decks and their folders', () {
    final sections = groupDecks(_decks, _folders, query: 'span');

    expect(sections, hasLength(1));
    expect(sections.single.folder?.name, 'Sprachen');
    expect(sections.single.decks.single.name, 'Spanisch');
  });

  testWidgets('lists decks with folders and counts', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: DecksView(
            decks: _decks,
            folders: _folders,
            query: '',
            onQueryChanged: (_) {},
            onCreate: () {},
            onOpen: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('3 Decks · 24 fällig'), findsOneWidget);
    expect(find.text('Medizin'), findsOneWidget);
    expect(find.text('Spanisch'), findsOneWidget);
    expect(find.text('40 Karten'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('invites to create the first deck', (tester) async {
    var created = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: DecksView(
            decks: const [],
            folders: const [],
            query: '',
            onQueryChanged: (_) {},
            onCreate: () => created = true,
            onOpen: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Neues Deck'));
    expect(created, isTrue);
  });
}
