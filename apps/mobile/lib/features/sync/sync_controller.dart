import 'package:flutter/foundation.dart';

import '../../mnemosyne_backend.dart';

enum SyncPhase { idle, syncing, failed }

/// Runs synchronization for a signed-in session and tracks what the UI shows
/// about it.
class SyncController extends ChangeNotifier {
  SyncController(this._sync, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final SyncService _sync;
  final DateTime Function() _clock;

  /// Ticks after every successful sync, so screens can reload pulled data.
  final revision = ValueNotifier(0);

  SyncPhase _phase = SyncPhase.idle;
  DateTime? _lastSynced;
  int _conflicts = 0;
  Object? _error;
  bool _failureDismissed = false;

  SyncPhase get phase => _phase;
  DateTime? get lastSynced => _lastSynced;
  int get conflicts => _conflicts;
  Object? get error => _error;

  /// Whether the home screen shows the failure; sync keeps retrying on resume,
  /// so a dismissal lasts until a sync succeeds again.
  bool get showsFailure => _phase == SyncPhase.failed && !_failureDismissed;

  void dismissFailure() {
    _failureDismissed = true;
    notifyListeners();
  }

  /// Pushes local changes and pulls remote ones; concurrent calls share one run.
  Future<void> synchronize() async {
    if (_phase == SyncPhase.syncing) return;
    _set(SyncPhase.syncing);
    try {
      await _sync.synchronize();
      _lastSynced = _clock();
      _conflicts = (await _sync.listConflicts()).length;
      _error = null;
      _failureDismissed = false;
      revision.value++;
      _set(SyncPhase.idle);
    } catch (error, stack) {
      // The user only sees a sentence; the cause would otherwise be lost.
      if (kDebugMode) debugPrint('Sync failed: $error\n$stack');
      _error = error;
      _set(SyncPhase.failed);
    }
  }

  Future<List<SyncConflict>> listConflicts() => _sync.listConflicts();

  Future<void> resolve(SyncConflict conflict, ConflictResolution choice) async {
    await _sync.resolveConflict(conflict.entityType, conflict.entityId, choice);
    revision.value++;
    _conflicts = (await _sync.listConflicts()).length;
    notifyListeners();
    if (choice == ConflictResolution.retryLocal) await synchronize();
  }

  @override
  void dispose() {
    revision.dispose();
    super.dispose();
  }

  void _set(SyncPhase phase) {
    _phase = phase;
    notifyListeners();
  }
}
