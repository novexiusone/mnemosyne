import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';

enum DeckAction { study, toggleFavorite, edit, delete }

enum FolderAction { edit, addDeck, addSubfolder, delete }

Future<DeckAction?> showDeckActions(BuildContext context, Deck deck) {
  final colors = MnemosyneColors.of(context);
  return showModalBottomSheet<DeckAction>(
    context: context,
    showDragHandle: true,
    backgroundColor: colors.background,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              deck.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ),
          ListTile(
            leading: Icon(Icons.school_outlined, color: colors.accent),
            title: Text(tr('Lernen')),
            onTap: () => Navigator.pop(context, DeckAction.study),
          ),
          ListTile(
            leading: Icon(
              deck.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              color: colors.warning,
            ),
            title: Text(
              deck.favorite
                  ? tr('Aus Favoriten entfernen')
                  : tr('Zu Favoriten'),
            ),
            onTap: () => Navigator.pop(context, DeckAction.toggleFavorite),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(tr('Bearbeiten')),
            onTap: () => Navigator.pop(context, DeckAction.edit),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: colors.danger),
            title: Text(tr('Löschen'), style: TextStyle(color: colors.danger)),
            onTap: () => Navigator.pop(context, DeckAction.delete),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<FolderAction?> showFolderActions(
  BuildContext context,
  DeckFolder folder,
) {
  final colors = MnemosyneColors.of(context);
  return showModalBottomSheet<FolderAction>(
    context: context,
    showDragHandle: true,
    backgroundColor: colors.background,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              folder.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add),
            title: Text(tr('Neues Deck hier')),
            onTap: () => Navigator.pop(context, FolderAction.addDeck),
          ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: Text(tr('Unterordner erstellen')),
            onTap: () => Navigator.pop(context, FolderAction.addSubfolder),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(tr('Bearbeiten')),
            onTap: () => Navigator.pop(context, FolderAction.edit),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: colors.danger),
            title: Text(tr('Löschen'), style: TextStyle(color: colors.danger)),
            onTap: () => Navigator.pop(context, FolderAction.delete),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<bool> confirmFolderDeletion(
  BuildContext context,
  DeckFolder folder,
) async {
  final colors = MnemosyneColors.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: colors.background,
      title: Text(tr('Ordner löschen?')),
      content: Text(
        tr(
          '„{name}“ wird gelöscht. Decks und Unterordner bleiben '
          'erhalten und rücken eine Ebene nach oben.',
          {'name': folder.name},
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Abbrechen')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.danger,
            foregroundColor: colors.onAccent,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Löschen')),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Future<bool> confirmDeckDeletion(BuildContext context, Deck deck) async {
  final colors = MnemosyneColors.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: colors.background,
      title: Text(tr('Deck löschen?')),
      content: Text(
        tr(
          '„{name}“ und alle {count} Karten darin werden '
          'gelöscht. Dein Lernverlauf bleibt erhalten.',
          {'name': deck.name, 'count': deck.totalCount},
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Abbrechen')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.danger,
            foregroundColor: colors.onAccent,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Löschen')),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
