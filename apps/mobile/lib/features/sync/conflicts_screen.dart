import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/surface.dart';
import 'sync_controller.dart';
import 'sync_messages.dart';

const _entityLabels = {
  'deck': 'Deck',
  'deck_folder': 'Ordner',
  'note': 'Karte',
  'card': 'Lernstand',
  'setting': 'Einstellung',
  'review_log': 'Lernverlauf',
};

/// A short human description of a synced record, for choosing between the
/// local and the server version.
String describePayload(String entityType, Map<String, Object?> payload) =>
    switch (entityType) {
      'deck' || 'deck_folder' => '${payload['name'] ?? ''}',
      'note' => '${payload['front'] ?? ''}',
      'setting' => '${payload['key']} = ${payload['value']}',
      'card' => tr('Fällig {date}, {reps} Wdh.', {
        'date': _date(payload['due']),
        'reps': payload['reps'] ?? 0,
      }),
      _ => '',
    };

String _date(Object? millis) {
  if (millis is! num) return '–';
  final date = DateTime.fromMillisecondsSinceEpoch(millis.toInt());
  return '${date.day}.${date.month}.${date.year}';
}

/// Lists changes that collided with another device; the user decides each one.
class ConflictsScreen extends StatefulWidget {
  const ConflictsScreen({super.key, required this.controller});

  final SyncController controller;

  @override
  State<ConflictsScreen> createState() => _ConflictsScreenState();
}

class _ConflictsScreenState extends State<ConflictsScreen> {
  late Future<List<SyncConflict>> _conflicts = widget.controller
      .listConflicts();

  Future<void> _resolve(
    SyncConflict conflict,
    ConflictResolution choice,
  ) async {
    try {
      await widget.controller.resolve(conflict, choice);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(syncErrorMessage(error))));
      }
    }
    if (mounted) {
      setState(() {
        _conflicts = widget.controller.listConflicts();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Konflikte')),
        backgroundColor: colors.page,
        surfaceTintColor: Colors.transparent,
      ),
      body: FutureBuilder<List<SyncConflict>>(
        future: _conflicts,
        builder: (context, snapshot) {
          final conflicts = snapshot.data;
          if (conflicts == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (conflicts.isEmpty) {
            return Center(
              child: Text(
                tr('Keine Konflikte mehr.'),
                style: TextStyle(color: colors.muted),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
                child: Text(
                  tr(
                    'Diese Einträge wurden auf einem anderen Gerät ebenfalls '
                    'geändert. Wähle, welche Version gilt.',
                  ),
                  style: TextStyle(height: 1.4, color: colors.muted),
                ),
              ),
              for (final conflict in conflicts) ...[
                _ConflictCard(
                  conflict: conflict,
                  onChoose: (choice) => _resolve(conflict, choice),
                ),
                const SizedBox(height: 12),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({required this.conflict, required this.onChoose});

  final SyncConflict conflict;
  final ValueChanged<ConflictResolution> onChoose;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    Widget version(String label, Map<String, Object?> payload) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: colors.muted)),
        const SizedBox(height: 2),
        Text(
          describePayload(conflict.entityType, payload),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    return Surface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(_entityLabels[conflict.entityType] ?? conflict.entityType),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          version(tr('Auf diesem Gerät'), conflict.localPayload),
          const SizedBox(height: 8),
          version(tr('Auf dem Server'), conflict.remotePayload),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => onChoose(ConflictResolution.acceptServer),
                  child: Text(tr('Server-Version')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () => onChoose(ConflictResolution.retryLocal),
                  child: Text(tr('Meine behalten')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
