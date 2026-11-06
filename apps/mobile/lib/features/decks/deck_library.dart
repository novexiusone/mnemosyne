import '../../mnemosyne_backend.dart';

/// Decks of one folder, or the decks outside any folder when [folder] is null.
final class DeckSection {
  const DeckSection({
    required this.folder,
    required this.decks,
    this.depth = 0,
  });

  final DeckFolder? folder;
  final List<Deck> decks;

  /// How many folders this one is nested in.
  final int depth;
}

/// Groups [decks] into the loose decks first, then the folders as a tree in
/// folder order, each followed by its subfolders. With a [query], only matching
/// decks remain, with the folders that lead to them; without one, empty folders
/// stay visible.
List<DeckSection> groupDecks(
  List<Deck> decks,
  List<DeckFolder> folders, {
  String query = '',
}) {
  final needle = query.trim().toLowerCase();
  final visible = needle.isEmpty
      ? decks
      : decks.where((deck) => deck.name.toLowerCase().contains(needle));
  final folderIds = {for (final folder in folders) folder.id};
  final sorted = [...folders]..sort((a, b) => a.position.compareTo(b.position));

  List<DeckSection> below(String? parentId, int depth) => [
    for (final folder in sorted.where(
      (folder) =>
          (folderIds.contains(folder.parentId) ? folder.parentId : null) ==
          parentId,
    ))
      ...() {
        final own = visible
            .where((deck) => deck.folderId == folder.id)
            .toList(growable: false);
        final children = below(folder.id, depth + 1);
        return own.isEmpty && children.isEmpty && needle.isNotEmpty
            ? const <DeckSection>[]
            : [
                DeckSection(folder: folder, decks: own, depth: depth),
                ...children,
              ];
      }(),
  ];

  final loose = visible
      .where((deck) => !folderIds.contains(deck.folderId))
      .toList(growable: false);
  return [
    if (loose.isNotEmpty) DeckSection(folder: null, decks: loose),
    ...below(null, 0),
  ];
}

/// The folder's name with its ancestors, for choosing among folders in a list.
String folderPath(DeckFolder folder, List<DeckFolder> folders) {
  final parent = folders
      .where((item) => item.id == folder.parentId)
      .firstOrNull;
  return parent == null
      ? folder.name
      : '${folderPath(parent, folders)} / ${folder.name}';
}

int openCount(Deck deck) => deck.newCount + deck.learningCount + deck.dueCount;

DeckInput deckInputFrom(Deck deck, {bool? favorite}) => DeckInput(
  name: deck.name,
  description: deck.description,
  favorite: favorite ?? deck.favorite,
  newCardsPerDay: deck.newCardsPerDay,
  folderId: deck.folderId,
  icon: deck.icon,
);
