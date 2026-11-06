import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../widgets/surface.dart';
import 'conflicts_screen.dart';
import 'sync_controller.dart';
import 'sync_messages.dart';

Future<void> openConflicts(BuildContext context, SyncController controller) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ConflictsScreen(controller: controller),
      ),
    );

/// A home screen notice shown only when sync needs the user: a failure or
/// unresolved conflicts.
class SyncNotice extends StatelessWidget {
  const SyncNotice({super.key, required this.controller});

  final SyncController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final colors = MnemosyneColors.of(context);
        final failed = controller.showsFailure;
        final (title, body, action, onPressed) = switch (controller.phase) {
          SyncPhase.failed when failed => (
            tr('Synchronisierung fehlgeschlagen'),
            syncErrorMessage(controller.error!),
            tr('Erneut versuchen'),
            controller.synchronize,
          ),
          _ when controller.conflicts > 0 => (
            tr('{count} Konflikte', {'count': controller.conflicts}),
            tr('Einige Änderungen kollidieren mit einem anderen Gerät.'),
            tr('Ansehen'),
            () => openConflicts(context, controller),
          ),
          _ => (null, null, null, null),
        };
        if (title == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Surface(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.sync_problem_outlined,
                      size: 20,
                      color: colors.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (failed)
                      IconButton(
                        onPressed: controller.dismissFailure,
                        tooltip: tr('Ausblenden'),
                        icon: const Icon(Icons.close, size: 20),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  body!,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: colors.muted,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: onPressed, child: Text(action!)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The sync part of the account settings: status, manual sync and conflicts.
class SyncSettings extends StatelessWidget {
  const SyncSettings({super.key, required this.controller});

  final SyncController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final colors = MnemosyneColors.of(context);
        final phase = controller.phase;
        final lastSynced = controller.lastSynced;
        final status = switch (phase) {
          SyncPhase.syncing => tr('Synchronisiert …'),
          SyncPhase.failed => syncErrorMessage(controller.error!),
          SyncPhase.idle when lastSynced != null => tr(
            'Synchronisiert {time}',
            {'time': formatSyncTime(lastSynced, DateTime.now())},
          ),
          SyncPhase.idle => tr('Bereit'),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  phase == SyncPhase.failed
                      ? Icons.sync_problem_outlined
                      : Icons.cloud_done_outlined,
                  size: 18,
                  color: phase == SyncPhase.failed
                      ? colors.danger
                      : colors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status,
                    style: TextStyle(fontSize: 14, color: colors.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: phase == SyncPhase.syncing
                  ? null
                  : controller.synchronize,
              icon: const Icon(Icons.sync),
              label: Text(tr('Jetzt synchronisieren')),
            ),
            if (controller.conflicts > 0)
              TextButton(
                onPressed: () => openConflicts(context, controller),
                child: Text(
                  tr('{count} Konflikte lösen', {
                    'count': controller.conflicts,
                  }),
                ),
              ),
          ],
        );
      },
    );
  }
}
