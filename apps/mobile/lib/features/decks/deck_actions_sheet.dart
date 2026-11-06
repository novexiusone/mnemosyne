import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';

enum DeckAction { study, toggleFavorite, edit, delete }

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
            title: const Text('Lernen'),
            onTap: () => Navigator.pop(context, DeckAction.study),
          ),
          ListTile(
            leading: Icon(
              deck.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              color: colors.warning,
            ),
            title: Text(
              deck.favorite ? 'Aus Favoriten entfernen' : 'Zu Favoriten',
            ),
            onTap: () => Navigator.pop(context, DeckAction.toggleFavorite),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Bearbeiten'),
            onTap: () => Navigator.pop(context, DeckAction.edit),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: colors.danger),
            title: Text('Löschen', style: TextStyle(color: colors.danger)),
            onTap: () => Navigator.pop(context, DeckAction.delete),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<bool> confirmDeckDeletion(BuildContext context, Deck deck) async {
  final colors = MnemosyneColors.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: colors.background,
      title: const Text('Deck löschen?'),
      content: Text(
        '„${deck.name}“ und alle ${deck.totalCount} Karten darin werden '
        'gelöscht. Dein Lernverlauf bleibt erhalten.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.danger,
            foregroundColor: colors.onAccent,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Löschen'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
