import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/i18n.dart';
import 'deck_library.dart';

import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/input_decoration.dart';
import 'entity_icon.dart';
import 'icon_tile.dart';

/// Asks for a new deck's fields, or edits [initial]; returns null on cancel.
Future<DeckInput?> showDeckForm(
  BuildContext context, {
  required List<DeckFolder> folders,
  required int defaultNewCards,
  DeckInput? initial,
  String? folderId,
}) => showModalBottomSheet<DeckInput>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: MnemosyneColors.of(context).background,
  builder: (context) => _DeckForm(
    folders: folders,
    initial:
        initial ??
        DeckInput(
          name: '',
          newCardsPerDay: defaultNewCards,
          folderId: folderId,
        ),
    editing: initial != null,
  ),
);

class _DeckForm extends StatefulWidget {
  const _DeckForm({
    required this.folders,
    required this.initial,
    required this.editing,
  });

  final List<DeckFolder> folders;
  final DeckInput initial;
  final bool editing;

  @override
  State<_DeckForm> createState() => _DeckFormState();
}

class _DeckFormState extends State<_DeckForm> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final _description = TextEditingController(
    text: widget.initial.description,
  );
  late final _newCards = TextEditingController(
    text: '${widget.initial.newCardsPerDay}',
  );
  late String? _folderId = widget.initial.folderId;
  late var _icon = widget.initial.icon;
  var _nameMissing = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _newCards.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    Navigator.pop(
      context,
      DeckInput(
        name: _name.text,
        description: _description.text,
        favorite: widget.initial.favorite,
        newCardsPerDay:
            int.tryParse(_newCards.text) ?? widget.initial.newCardsPerDay,
        folderId: _folderId,
        icon: _icon,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final labelStyle = const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.editing ? tr('Deck bearbeiten') : tr('Neues Deck'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            Text('Name', style: labelStyle),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(
                  icon: _icon,
                  kind: EntityKind.deck,
                  onChanged: (icon) => setState(() => _icon = icon),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _name,
                    autofocus: !widget.editing,
                    textCapitalization: TextCapitalization.sentences,
                    decoration:
                        inputDecoration(
                          context,
                          hint: tr('z. B. Biologie'),
                        ).copyWith(
                          errorText: _nameMissing
                              ? tr('Bitte gib einen Namen ein.')
                              : null,
                        ),
                    onChanged: (_) {
                      if (_nameMissing) setState(() => _nameMissing = false);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(tr('Beschreibung'), style: labelStyle),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: inputDecoration(context, hint: tr('Optional')),
            ),
            const SizedBox(height: 16),
            Text(tr('Neue Karten pro Tag'), style: labelStyle),
            const SizedBox(height: 8),
            TextField(
              controller: _newCards,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: inputDecoration(context),
            ),
            if (widget.folders.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(tr('Ordner'), style: labelStyle),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _folderId,
                decoration: inputDecoration(context),
                dropdownColor: colors.surface,
                items: [
                  DropdownMenuItem(value: null, child: Text(tr('Kein Ordner'))),
                  for (final folder in widget.folders)
                    DropdownMenuItem(
                      value: folder.id,
                      child: Text(folderPath(folder, widget.folders)),
                    ),
                ],
                onChanged: (value) => setState(() => _folderId = value),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _submit,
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
                widget.editing ? tr('Speichern') : tr('Deck anlegen'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
