import '../../mnemosyne_backend.dart';

/// One visible line of the deck list.
sealed class LibraryRow {
  const LibraryRow(this.depth);

  /// How many folders this line is nested in.
  final int depth;
}

final class FolderRow extends LibraryRow {
  const FolderRow(this.folder, this.decks, this.open, super.depth);

  final DeckFolder folder;

  /// Its own decks and those of all subfolders, whatever a search shows.
  final List<Deck> decks;
  final bool open;
}

final class DeckRow extends LibraryRow {
  const DeckRow(this.deck, super.depth);

  final Deck deck;
}

/// Folders and decks as one list: at each level the folders first, then the
/// decks, both in the order the user arranged. A [query] keeps matching decks
/// and folders with the way to them, and shows everything open.
List<LibraryRow> libraryRows(
  List<Deck> decks,
  List<DeckFolder> folders, {
  String query = '',
  Set<String> collapsed = const {},
}) {
  final needle = query.trim().toLowerCase();
  bool matches(String name) => name.toLowerCase().contains(needle);
  final known = {for (final folder in folders) folder.id};
  final sortedFolders = [...folders]
    ..sort((a, b) => a.position.compareTo(b.position));
  final sortedDecks = [...decks]
    ..sort((a, b) => a.position.compareTo(b.position));

  List<Deck> allDecksOf(DeckFolder folder) => [
    ...sortedDecks.where((deck) => deck.folderId == folder.id),
    for (final child in sortedFolders.where((f) => f.parentId == folder.id))
      ...allDecksOf(child),
  ];

  List<LibraryRow> level(String? parentId, int depth, bool showAll) {
    final rows = <LibraryRow>[];
    for (final folder in sortedFolders) {
      final parent = known.contains(folder.parentId) ? folder.parentId : null;
      if (parent != parentId) continue;
      final keepAll = showAll || (needle.isNotEmpty && matches(folder.name));
      final inner = level(folder.id, depth + 1, keepAll);
      if (needle.isNotEmpty && !keepAll && inner.isEmpty) continue;
      final open = needle.isNotEmpty || !collapsed.contains(folder.id);
      rows.add(FolderRow(folder, allDecksOf(folder), open, depth));
      if (open) rows.addAll(inner);
    }
    for (final deck in sortedDecks) {
      final parent = known.contains(deck.folderId) ? deck.folderId : null;
      if (parent != parentId) continue;
      if (needle.isEmpty || showAll || matches(deck.name)) {
        rows.add(DeckRow(deck, depth));
      }
    }
    return rows;
  }

  return level(null, 0, false);
}

/// Whether [id] is [folderId] itself or one of its subfolders.
bool isInsideFolder(String? id, String folderId, List<DeckFolder> folders) {
  if (id == null) return false;
  if (id == folderId) return true;
  final parent = folders.where((item) => item.id == id).firstOrNull?.parentId;
  return isInsideFolder(parent, folderId, folders);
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

DeckInput deckInputFrom(Deck deck, {bool? favorite, String? icon}) => DeckInput(
  name: deck.name,
  description: deck.description,
  favorite: favorite ?? deck.favorite,
  newCardsPerDay: deck.newCardsPerDay,
  folderId: deck.folderId,
  icon: icon ?? deck.icon,
);
