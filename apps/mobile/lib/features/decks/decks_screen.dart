import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/input_decoration.dart';
import 'deck_actions_sheet.dart';
import 'deck_form_sheet.dart';
import 'deck_library.dart';
import 'deck_tile.dart';

typedef _Library = ({List<Deck> decks, List<DeckFolder> folders});

/// The deck list with search, creation, favorites, editing and deletion.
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Das hat nicht geklappt.')),
        );
      }
    }
    await _reload();
  }

  Future<void> _create(List<DeckFolder> folders) async {
    final input = await showDeckForm(
      context,
      folders: folders,
      defaultNewCards: widget.defaultNewCards,
    );
    if (input != null) await _change(() => widget.store.createDeck(input));
  }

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
              child: const Text('Decks erneut laden'),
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
            onQueryChanged: (value) => setState(() => _query = value),
            onCreate: () => _create(library.folders),
            onOpen: (deck) => _open(deck, library.folders),
          ),
        );
      },
    );
  }
}

const _folderIndent = 16.0;

class DecksView extends StatelessWidget {
  const DecksView({
    super.key,
    required this.decks,
    required this.folders,
    required this.query,
    required this.onQueryChanged,
    required this.onCreate,
    required this.onOpen,
  });

  final List<Deck> decks;
  final List<DeckFolder> folders;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onCreate;
  final ValueChanged<Deck> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final sections = groupDecks(decks, folders, query: query);
    final open = decks.fold(0, (sum, deck) => sum + openCount(deck));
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
                      '${decks.length} ${decks.length == 1 ? 'Deck' : 'Decks'} · $open fällig',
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
              IconButton.filled(
                onPressed: onCreate,
                tooltip: 'Neues Deck',
                icon: const Icon(Icons.add),
                style: IconButton.styleFrom(fixedSize: const Size.square(44)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (decks.isNotEmpty) ...[
          TextField(
            onChanged: onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: inputDecoration(
              context,
              hint: 'Decks suchen',
            ).copyWith(prefixIcon: Icon(Icons.search, color: colors.muted)),
          ),
          const SizedBox(height: 14),
        ],
        if (decks.isEmpty)
          _EmptyState(onCreate: onCreate)
        else if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'Kein Deck passt zu „$query“.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted),
            ),
          ),
        for (final section in sections)
          Padding(
            padding: EdgeInsets.only(left: section.depth * _folderIndent),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (section.folder case final folder?)
                  _FolderHeader(folder: folder, count: section.decks.length),
                for (final deck in section.decks) ...[
                  DeckTile(deck: deck, onTap: () => onOpen(deck)),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _FolderHeader extends StatelessWidget {
  const _FolderHeader({required this.folder, required this.count});

  final DeckFolder folder;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
      child: Row(
        children: [
          Icon(Icons.folder_outlined, size: 18, color: colors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              folder.name,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          Text('$count', style: TextStyle(fontSize: 13, color: colors.muted)),
        ],
      ),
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
          const Text(
            'Noch keine Decks',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Leg dein erstes Deck an und füge Karten hinzu.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: const Text('Neues Deck'),
          ),
        ],
      ),
    );
  }
}
