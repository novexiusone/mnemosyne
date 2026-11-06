import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/input_decoration.dart';
import '../../widgets/surface.dart';
import 'deck_actions_sheet.dart';
import 'deck_form_sheet.dart';
import 'deck_library.dart';
import 'entity_icon.dart';
import 'folder_form_sheet.dart';
import 'library_row.dart';

typedef _Library = ({List<Deck> decks, List<DeckFolder> folders});

/// Folders and decks in one list, with search, creation, icons, favorites,
/// editing and deletion.
class DecksScreen extends StatefulWidget {
  const DecksScreen({
    super.key,
    required this.store,
    required this.defaultNewCards,
    required this.onStudy,
    this.onChanged,
    this.changes,
  });

  final LocalStore store;
  final int defaultNewCards;
  final ValueChanged<Deck> onStudy;

  /// Called after a deck was created, edited or deleted, e.g. to sync.
  final VoidCallback? onChanged;

  /// Reloads the list whenever it notifies, e.g. after a sync.
  final Listenable? changes;

  @override
  State<DecksScreen> createState() => _DecksScreenState();
}

class _DecksScreenState extends State<DecksScreen> {
  late Future<_Library> _library = _load();
  var _query = '';
  final _collapsed = <String>{};

  @override
  void initState() {
    super.initState();
    widget.changes?.addListener(_reload);
  }

  @override
  void dispose() {
    widget.changes?.removeListener(_reload);
    super.dispose();
  }

  Future<_Library> _load() async => (
    decks: await widget.store.listDecks(),
    folders: await widget.store.listFolders(),
  );

  Future<void> _reload() async {
    final next = _load();
    setState(() {
      _library = next;
    });
    await next;
  }

  /// Runs a change against the store, then reloads; failures become a notice.
  Future<void> _change(Future<void> Function() action) async {
    try {
      await action();
      widget.onChanged?.call();
    } on BackendException {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(tr('Das hat nicht geklappt.'))));
      }
    }
    await _reload();
  }

  Future<void> _create(List<DeckFolder> folders, {String? folderId}) async {
    final input = await showDeckForm(
      context,
      folders: folders,
      defaultNewCards: widget.defaultNewCards,
      folderId: folderId,
    );
    if (input != null) await _change(() => widget.store.createDeck(input));
  }

  Future<void> _createFolder(
    List<DeckFolder> folders, {
    String? parentId,
  }) async {
    final result = await showFolderForm(
      context,
      folders: folders,
      parentId: parentId,
    );
    if (result == null) return;
    await _change(
      () => widget.store.createFolder(
        DeckFolderInput(
          name: result.name,
          icon: result.icon,
          parentId: result.parentId,
        ),
      ),
    );
  }

  Future<void> _folderMenu(DeckFolder folder, List<DeckFolder> folders) async {
    final action = await showFolderActions(context, folder);
    if (!mounted || action == null) return;
    switch (action) {
      case FolderAction.addDeck:
        await _create(folders, folderId: folder.id);
      case FolderAction.addSubfolder:
        await _createFolder(folders, parentId: folder.id);
      case FolderAction.edit:
        final result = await showFolderForm(
          context,
          folders: folders,
          folder: folder,
        );
        if (result == null) return;
        await _change(() async {
          await widget.store.updateFolder(
            folder.id,
            DeckFolderInput(name: result.name, icon: result.icon),
          );
          if (result.parentId != folder.parentId) {
            await widget.store.moveFolder(folder.id, result.parentId);
          }
        });
      case FolderAction.delete:
        if (await confirmFolderDeletion(context, folder)) {
          await _change(() => widget.store.deleteFolder(folder.id));
        }
    }
  }

  void _toggleFolder(DeckFolder folder) => setState(() {
    if (!_collapsed.remove(folder.id)) _collapsed.add(folder.id);
  });

  Future<void> _open(Deck deck, List<DeckFolder> folders) async {
    final action = await showDeckActions(context, deck);
    if (!mounted || action == null) return;
    switch (action) {
      case DeckAction.study:
        widget.onStudy(deck);
      case DeckAction.toggleFavorite:
        await _change(
          () => widget.store.updateDeck(
            deck.id,
            deckInputFrom(deck, favorite: !deck.favorite),
          ),
        );
      case DeckAction.edit:
        final input = await showDeckForm(
          context,
          folders: folders,
          defaultNewCards: widget.defaultNewCards,
          initial: deckInputFrom(deck),
        );
        if (input != null) {
          await _change(() => widget.store.updateDeck(deck.id, input));
        }
      case DeckAction.delete:
        if (await confirmDeckDeletion(context, deck)) {
          await _change(() => widget.store.deleteDeck(deck.id));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Library>(
      future: _library,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: OutlinedButton(
              onPressed: _reload,
              child: Text(tr('Decks erneut laden')),
            ),
          );
        }
        final library = snapshot.data;
        if (library == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return RefreshIndicator(
          onRefresh: _reload,
          child: DecksView(
            decks: library.decks,
            folders: library.folders,
            query: _query,
            collapsed: _collapsed,
            onQueryChanged: (value) => setState(() => _query = value),
            onCreate: () => _create(library.folders),
            onCreateFolder: () => _createFolder(library.folders),
            onOpen: (deck) => _open(deck, library.folders),
            onToggleFolder: _toggleFolder,
            onFolderMenu: (folder) => _folderMenu(folder, library.folders),
            onDeckIcon: (deck, icon) => _change(
              () => widget.store.updateDeck(
                deck.id,
                deckInputFrom(deck, icon: icon),
              ),
            ),
            onFolderIcon: (folder, icon) => _change(
              () => widget.store.updateFolder(
                folder.id,
                DeckFolderInput(name: folder.name, icon: icon),
              ),
            ),
          ),
        );
      },
    );
  }
}

class DecksView extends StatelessWidget {
  const DecksView({
    super.key,
    required this.decks,
    required this.folders,
    required this.query,
    required this.collapsed,
    required this.onQueryChanged,
    required this.onCreate,
    required this.onCreateFolder,
    required this.onOpen,
    required this.onToggleFolder,
    required this.onFolderMenu,
    required this.onDeckIcon,
    required this.onFolderIcon,
  });

  final List<Deck> decks;
  final List<DeckFolder> folders;
  final String query;
  final Set<String> collapsed;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onCreate;
  final VoidCallback onCreateFolder;
  final ValueChanged<Deck> onOpen;
  final ValueChanged<DeckFolder> onToggleFolder;
  final ValueChanged<DeckFolder> onFolderMenu;
  final void Function(Deck deck, String icon) onDeckIcon;
  final void Function(DeckFolder folder, String icon) onFolderIcon;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final rows = libraryRows(
      decks,
      folders,
      query: query,
      collapsed: collapsed,
    );
    final open = decks.fold(0, (sum, deck) => sum + openCount(deck));
    final empty = decks.isEmpty && folders.isEmpty;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('{decks} · {open} fällig', {
                        'decks': decks.length == 1
                            ? tr('1 Deck')
                            : tr('{count} Decks', {'count': decks.length}),
                        'open': open,
                      }),
                      style: TextStyle(fontSize: 13, color: colors.muted),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Decks',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.outlined(
                onPressed: onCreateFolder,
                tooltip: tr('Neuer Ordner'),
                icon: const Icon(Icons.create_new_folder_outlined),
                style: IconButton.styleFrom(fixedSize: const Size.square(44)),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: onCreate,
                tooltip: tr('Neues Deck'),
                icon: const Icon(Icons.add),
                style: IconButton.styleFrom(fixedSize: const Size.square(44)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (!empty) ...[
          TextField(
            onChanged: onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: inputDecoration(
              context,
              hint: tr('Decks und Ordner suchen'),
            ).copyWith(prefixIcon: Icon(Icons.search, color: colors.muted)),
          ),
          const SizedBox(height: 14),
        ],
        if (empty)
          _EmptyState(onCreate: onCreate)
        else if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              tr('Nichts passt zu „{query}“.', {'query': query}),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted),
            ),
          )
        else
          Surface(
            padding: const EdgeInsets.fromLTRB(4, 4, 2, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LibraryHeader(),
                for (final row in rows)
                  switch (row) {
                    FolderRow(:final folder, decks: final inside) =>
                      LibraryRowTile(
                        key: ValueKey(folder.id),
                        name: folder.name,
                        detail: cardCountLabel(inside),
                        icon: folder.icon,
                        kind: EntityKind.folder,
                        depth: row.depth,
                        expanded: row.open,
                        newCount: inside.fold(0, (sum, d) => sum + d.newCount),
                        learningCount: inside.fold(
                          0,
                          (sum, d) => sum + d.learningCount,
                        ),
                        dueCount: inside.fold(0, (sum, d) => sum + d.dueCount),
                        onTap: () => onToggleFolder(folder),
                        onMenu: () => onFolderMenu(folder),
                        onIconChanged: (icon) => onFolderIcon(folder, icon),
                      ),
                    DeckRow(:final deck) => LibraryRowTile(
                      key: ValueKey(deck.id),
                      name: deck.name,
                      detail: cardCountLabel([deck]),
                      icon: deck.icon,
                      kind: EntityKind.deck,
                      depth: row.depth,
                      favorite: deck.favorite,
                      newCount: deck.newCount,
                      learningCount: deck.learningCount,
                      dueCount: deck.dueCount,
                      onTap: () => onOpen(deck),
                      onMenu: () => onOpen(deck),
                      onIconChanged: (icon) => onDeckIcon(deck, icon),
                    ),
                  },
              ],
            ),
          ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Icon(Icons.layers_outlined, size: 40, color: colors.muted),
          const SizedBox(height: 12),
          Text(
            tr('Noch keine Decks'),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Leg dein erstes Deck an und füge Karten hinzu.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: Text(tr('Neues Deck')),
          ),
        ],
      ),
    );
  }
}
