import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/input_decoration.dart';
import '../../widgets/surface.dart';
import 'cloze.dart';

typedef _KindText = ({
  String label,
  String front,
  String back,
  String? frontHint,
  String? backHint,
});

_KindText _textFor(CardKind kind) => switch (kind) {
  CardKind.basic => (
    label: 'Standard',
    front: 'Frage',
    back: 'Antwort',
    frontHint: null,
    backHint: null,
  ),
  CardKind.reversed => (
    label: 'Umgekehrt',
    front: 'Vorderseite',
    back: 'Rückseite',
    frontHint: 'Wird in beide Richtungen abgefragt',
    backHint: null,
  ),
  CardKind.typein => (
    label: 'Eintippen',
    front: 'Frage',
    back: 'Erwartete Antwort',
    frontHint: null,
    backHint: 'Die Antwort wird beim Lernen eingetippt',
  ),
  CardKind.cloze => (
    label: 'Lückentext',
    front: 'Text',
    back: 'Zusatzinfo',
    frontHint: 'Markiere Text und tippe auf „Lücke“',
    backHint: 'Optional',
  ),
};

/// Creates notes of every type the mobile app supports. After saving, the
/// deck and type stay selected so several cards can be entered in a row.
class CreateCardScreen extends StatefulWidget {
  const CreateCardScreen({
    super.key,
    required this.store,
    required this.onCreated,
    required this.onOpenDecks,
  });

  final LocalStore store;
  final VoidCallback onCreated;
  final VoidCallback onOpenDecks;

  @override
  State<CreateCardScreen> createState() => _CreateCardScreenState();
}

class _CreateCardScreenState extends State<CreateCardScreen> {
  late final Future<List<Deck>> _decks = widget.store.listDecks();
  final _front = TextEditingController();
  final _back = TextEditingController();
  final _hint = TextEditingController();
  final _tags = TextEditingController();
  String? _deckId;
  var _kind = CardKind.basic;
  var _caseSensitive = true;
  var _ignoreWhitespace = true;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _front.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final controller in [_front, _back, _hint, _tags]) {
      controller.dispose();
    }
    super.dispose();
  }

  int get _cardCount => cardIndices(_kind, _front.text).length;

  Future<void> _save(String deckId) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.createNote(
        NoteInput(
          deckId: deckId,
          kind: _kind,
          front: _front.text,
          back: _back.text,
          hint: _hint.text,
          tags: _tags.text,
          caseSensitive: _caseSensitive,
          ignoreWhitespace: _ignoreWhitespace,
        ),
      );
      final count = _cardCount;
      _front.clear();
      _back.clear();
      _hint.clear();
      widget.onCreated();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                count == 1
                    ? tr('Karte gespeichert')
                    : tr('{count} Karten gespeichert', {'count': count}),
              ),
            ),
          );
      }
    } on ValidationException catch (error) {
      setState(() => _error = _validationMessage(error));
    } on BackendException {
      setState(() => _error = tr('Die Karte konnte nicht gespeichert werden.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _validationMessage(ValidationException error) => switch (error.code) {
    'EMPTY_FRONT' => tr('{field} darf nicht leer sein.', {
      'field': tr(_textFor(_kind).front),
    }),
    'CLOZE_REQUIRED' => tr('Füge mindestens eine Lücke ein.'),
    'ANSWER_REQUIRED' => tr('Gib die erwartete Antwort ein.'),
    _ => tr('Die Karte ist unvollständig.'),
  };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Deck>>(
      future: _decks,
      builder: (context, snapshot) {
        final decks = snapshot.data;
        if (decks == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final deckId = decks.any((deck) => deck.id == _deckId)
            ? _deckId
            : decks.firstOrNull?.id;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 14),
              child: Text(
                tr('Karte erstellen'),
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  letterSpacing: -0.6,
                ),
              ),
            ),
            if (deckId == null)
              _NoDecks(onOpenDecks: widget.onOpenDecks)
            else
              Surface(child: _form(context, decks, deckId)),
          ],
        );
      },
    );
  }

  Widget _form(BuildContext context, List<Deck> decks, String deckId) {
    final colors = MnemosyneColors.of(context);
    final text = _textFor(_kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Deck'),
        DropdownButtonFormField<String>(
          initialValue: deckId,
          isExpanded: true,
          decoration: inputDecoration(context),
          dropdownColor: colors.surface,
          items: [
            for (final deck in decks)
              DropdownMenuItem(
                value: deck.id,
                child: Text(deck.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => setState(() => _deckId = value),
        ),
        const SizedBox(height: 16),
        _Label(tr('Kartentyp')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in CardKind.values)
              ChoiceChip(
                label: Text(tr(_textFor(kind).label)),
                selected: _kind == kind,
                showCheckmark: false,
                onSelected: (_) => setState(() {
                  _kind = kind;
                  _error = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: _Label(tr(text.front))),
            if (_kind == CardKind.cloze)
              TextButton.icon(
                onPressed: () => _front.value = insertClozeGap(_front.value),
                icon: const Icon(Icons.data_array, size: 18),
                label: Text(tr('Lücke')),
              ),
          ],
        ),
        TextField(
          controller: _front,
          enabled: !_busy,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: inputDecoration(
            context,
            hint: switch (text.frontHint) {
              final hint? => tr(hint),
              null => null,
            },
          ),
        ),
        const SizedBox(height: 16),
        _Label(tr(text.back)),
        TextField(
          controller: _back,
          enabled: !_busy,
          minLines: _kind == CardKind.typein ? 1 : 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: inputDecoration(
            context,
            hint: switch (text.backHint) {
              final hint? => tr(hint),
              null => null,
            },
          ),
        ),
        if (_kind == CardKind.typein) ...[
          const SizedBox(height: 8),
          SwitchListTile(
            value: _caseSensitive,
            onChanged: (value) => setState(() => _caseSensitive = value),
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Groß- und Kleinschreibung beachten')),
          ),
          SwitchListTile(
            value: _ignoreWhitespace,
            onChanged: (value) => setState(() => _ignoreWhitespace = value),
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Leerzeichen ignorieren')),
          ),
        ],
        const SizedBox(height: 16),
        _Label(tr('Hinweis')),
        TextField(
          controller: _hint,
          enabled: !_busy,
          textCapitalization: TextCapitalization.sentences,
          decoration: inputDecoration(
            context,
            hint: tr('Optional, beim Lernen auf Knopfdruck sichtbar'),
          ),
        ),
        const SizedBox(height: 16),
        const _Label('Tags'),
        TextField(
          controller: _tags,
          enabled: !_busy,
          autocorrect: false,
          decoration: inputDecoration(
            context,
            hint: tr('Optional, z. B. kapitel1'),
          ),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Text(error, style: TextStyle(color: colors.danger)),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : () => _save(deckId),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radiusControl),
            ),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Text(
            _cardCount > 1
                ? tr('{count} Karten speichern', {'count': _cardCount})
                : tr('Karte speichern'),
          ),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
  );
}

class _NoDecks extends StatelessWidget {
  const _NoDecks({required this.onOpenDecks});

  final VoidCallback onOpenDecks;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.layers_outlined, size: 40, color: colors.muted),
          const SizedBox(height: 12),
          Text(
            tr('Zuerst ein Deck anlegen'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Karten gehören immer zu einem Deck.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton(
              onPressed: onOpenDecks,
              child: Text(tr('Zu den Decks')),
            ),
          ),
        ],
      ),
    );
  }
}
