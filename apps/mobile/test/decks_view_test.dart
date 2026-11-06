import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/app/theme.dart';
import 'package:mnemosyne_mobile/features/decks/deck_library.dart';
import 'package:mnemosyne_mobile/features/decks/decks_screen.dart';
import 'package:mnemosyne_mobile/features/decks/icon_catalog.dart';
import 'package:mnemosyne_mobile/features/decks/icon_picker_sheet.dart';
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

Widget _view({
  List<Deck> decks = const [],
  List<DeckFolder> folders = const [],
  VoidCallback? onCreate,
  void Function(DeckFolder folder, String icon)? onFolderIcon,
  ValueChanged<Deck>? onOpen,
  ValueChanged<DeckFolder>? onToggleFolder,
}) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(
    body: DecksView(
      decks: decks,
      folders: folders,
      query: '',
      collapsed: const {},
      onQueryChanged: (_) {},
      onCreate: onCreate ?? () {},
      onCreateFolder: () {},
      onOpen: onOpen ?? (_) {},
      onToggleFolder: onToggleFolder ?? (_) {},
      onFolderMenu: (_) {},
      onDeckIcon: (_, _) {},
      onFolderIcon: onFolderIcon ?? (_, _) {},
    ),
  ),
);

List<String> _names(List<LibraryRow> rows) => [
  for (final row in rows)
    switch (row) {
      FolderRow(:final folder) => folder.name,
      DeckRow(:final deck) => deck.name,
    },
];

void main() {
  test('folders come first, each followed by its decks', () {
    expect(_names(libraryRows(_decks, _folders)), [
      'Medizin',
      'Anatomie',
      'Sprachen',
      'Spanisch',
      'Biologie',
    ]);
  });

  test('a closed folder hides its content but still counts it', () {
    final rows = libraryRows(_decks, _folders, collapsed: {'f1'});

    expect(_names(rows), ['Medizin', 'Sprachen', 'Spanisch', 'Biologie']);
    final folder = rows.first as FolderRow;
    expect(folder.open, isFalse);
    expect(folder.decks.single.name, 'Anatomie');
  });

  test('subfolders nest, and search keeps the way to a match open', () {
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
        id: 'sub',
        name: 'Unten',
        icon: '',
        position: 1,
        createdAt: 0,
        updatedAt: 0,
        parentId: 'top',
      ),
    ];
    final decks = [_deck('Tief', folderId: 'sub'), _deck('Lose')];

    final rows = libraryRows(
      decks,
      folders,
      query: 'tief',
      collapsed: {'top', 'sub'},
    );

    expect(_names(rows), ['Oben', 'Unten', 'Tief']);
    expect(rows.map((row) => row.depth), [0, 1, 2]);
  });

  test('searching a folder name keeps all its decks', () {
    expect(_names(libraryRows(_decks, _folders, query: 'medizin')), [
      'Medizin',
      'Anatomie',
    ]);
  });

  test('icon search needs every word', () {
    expect(matchesIconQuery('herz liebe heart', 'herz heart'), isTrue);
    expect(matchesIconQuery('herz liebe heart', 'herz stern'), isFalse);
  });

  test('icons of the desktop catalog resolve', () {
    for (final group in iconGroups) {
      for (final item in group.items) {
        expect(lucideIcons[item.value.substring(7)], isNotNull);
      }
    }
  });

  testWidgets('lists folders and decks with their counts', (tester) async {
    await tester.pumpWidget(_view(decks: _decks, folders: _folders));

    expect(find.text('3 Decks · 24 fällig'), findsOneWidget);
    expect(find.text('Neu'), findsOneWidget);
    expect(find.text('Lernen'), findsOneWidget);
    expect(find.text('Fällig'), findsOneWidget);
    expect(find.text('Medizin'), findsOneWidget);
    expect(find.text('Spanisch'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap opens a deck and folds a folder', (tester) async {
    Deck? opened;
    DeckFolder? toggled;
    await tester.pumpWidget(
      _view(
        decks: _decks,
        folders: _folders,
        onOpen: (deck) => opened = deck,
        onToggleFolder: (folder) => toggled = folder,
      ),
    );

    await tester.tap(find.text('Spanisch'));
    await tester.tap(find.text('Sprachen'));

    expect(opened?.name, 'Spanisch');
    expect(toggled?.name, 'Sprachen');
  });

  testWidgets('a tap on the icon opens the picker and saves the choice', (
    tester,
  ) async {
    String? chosen;
    await tester.pumpWidget(
      _view(
        decks: _decks,
        folders: _folders,
        onFolderIcon: (_, icon) => chosen = icon,
      ),
    );

    await tester.tap(find.byTooltip('Emoji oder Icon auswählen').first);
    await tester.pumpAndSettle();
    expect(find.text('Entfernen'), findsOneWidget);

    await tester.tap(find.text('🧠'));
    await tester.pumpAndSettle();

    expect(chosen, '🧠');
    expect(find.text('Entfernen'), findsNothing);
  });

  testWidgets('invites to create the first deck', (tester) async {
    var created = false;
    await tester.pumpWidget(_view(onCreate: () => created = true));

    await tester.tap(find.widgetWithText(FilledButton, 'Neues Deck'));
    expect(created, isTrue);
  });
}
