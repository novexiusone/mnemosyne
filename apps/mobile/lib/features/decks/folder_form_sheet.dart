import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/input_decoration.dart';
import 'deck_library.dart';
import 'entity_icon.dart';
import 'icon_tile.dart';

/// What the folder form returns.
typedef FolderFormResult = ({String name, String icon, String? parentId});

/// Asks for a new folder's fields, or edits [folder]; returns null on cancel.
Future<FolderFormResult?> showFolderForm(
  BuildContext context, {
  required List<DeckFolder> folders,
  DeckFolder? folder,
  String? parentId,
}) => showModalBottomSheet<FolderFormResult>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: MnemosyneColors.of(context).background,
  builder: (context) =>
      _FolderForm(folders: folders, folder: folder, parentId: parentId),
);

class _FolderForm extends StatefulWidget {
  const _FolderForm({required this.folders, this.folder, this.parentId});

  final List<DeckFolder> folders;
  final DeckFolder? folder;
  final String? parentId;

  @override
  State<_FolderForm> createState() => _FolderFormState();
}

class _FolderFormState extends State<_FolderForm> {
  late final _name = TextEditingController(text: widget.folder?.name ?? '');
  late var _icon = widget.folder?.icon ?? '';
  late String? _parentId = widget.folder?.parentId ?? widget.parentId;
  var _nameMissing = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    Navigator.pop(context, (
      name: _name.text,
      icon: _icon,
      parentId: _parentId,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final editing = widget.folder;
    final places = [
      for (final item in widget.folders)
        if (editing == null ||
            !isInsideFolder(item.id, editing.id, widget.folders))
          item,
    ];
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
              editing == null ? tr('Neuer Ordner') : tr('Ordner bearbeiten'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(
                  icon: _icon,
                  kind: EntityKind.folder,
                  onChanged: (icon) => setState(() => _icon = icon),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _name,
                    autofocus: editing == null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: inputDecoration(context, hint: 'Name').copyWith(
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
            if (places.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                tr('Liegt in'),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _parentId,
                isExpanded: true,
                decoration: inputDecoration(context),
                dropdownColor: colors.surface,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(tr('Oberste Ebene')),
                  ),
                  for (final item in places)
                    DropdownMenuItem(
                      value: item.id,
                      child: Text(
                        folderPath(item, widget.folders),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _parentId = value),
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
                editing == null ? tr('Ordner anlegen') : tr('Speichern'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
