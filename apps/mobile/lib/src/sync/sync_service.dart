import 'dart:async';
import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../auth/auth_client.dart';
import '../database/app_database.dart';
import '../errors.dart';
import 'ai_config_store.dart';
import 'crypto.dart';
import 'models.dart';
import 'remote_applicator.dart';

enum ConflictResolution { acceptServer, retryLocal }

final class SyncService {
  SyncService({
    required this.database,
    required this.auth,
    required this.cipher,
    required this.aiConfig,
    this.batchLimit = 100,
    this.pullLimit = 100,
    this.applicator = const RemoteApplicator(),
  });

  final AppDatabase database;
  final AuthClient auth;
  final ContentCipher cipher;
  final AiConfigStore aiConfig;
  final RemoteApplicator applicator;
  final int batchLimit;
  final int pullLimit;
  Future<SyncSummary>? _running;

  AppDatabase get _database => database;
  AuthClient get _auth => auth;
  ContentCipher get _cipher => cipher;
  RemoteApplicator get _applicator => applicator;
  int get _batchLimit => batchLimit;
  Database get _db => _database.db;

  Future<SyncSummary> synchronize() {
    final active = _running;
    if (active != null) return active;
    final future = () async {
      final pushed = await pushPending();
      final pulled = await pullRemote();
      return SyncSummary(
        pushed: pushed.pushed,
        pulled: pulled.pulled,
        conflicts: pushed.conflicts + pulled.conflicts,
      );
    }();
    _running = future;
    return future.whenComplete(() => _running = null);
  }

  Future<SyncSummary> pushPending() async {
    var pushed = 0;
    var conflicts = 0;
    while (true) {
      final batch = await _prepareBatch();
      if (batch == null) break;
      final body = await _auth.authorizedRequest(
        'POST',
        'sync/push',
        body: batch.requestJson,
        headers: {'idempotency-key': batch.id},
      );
      final response = PushResponse.fromJson(body);
      final remoteConflicts = <String, Map<String, Object?>>{};
      for (final result in response.results) {
        final current = result.current;
        if (result.status == PushStatus.conflict && current != null) {
          remoteConflicts['${result.entityType}:${result.entityId}'] =
              await _cipher.decrypt(current);
        }
      }
      final counts = await _processPushResponse(
        batch,
        response,
        remoteConflicts,
      );
      pushed += counts.$1;
      conflicts += counts.$2;
    }
    return SyncSummary(pushed: pushed, conflicts: conflicts);
  }

  /// Collects every page before applying anything: the server orders records by
  /// their latest edit, so a child can come pages before its edited parent.
  Future<SyncSummary> pullRemote() async {
    final state = await _db.query('sync_state', where: 'id = 1');
    var cursor = state.single['cursor'] as String?;
    var pulled = 0;
    var hasMore = true;
    final decrypted = <String, Map<String, Object?>>{};
    final records = <SyncChange>[];
    while (hasMore) {
      final body = await _auth.authorizedRequest(
        'POST',
        'sync/pull',
        body: {'cursor': cursor, 'limit': pullLimit},
      );
      final response = PullResponse.fromJson(body);
      if (response.changes.length > pullLimit ||
          (response.hasMore &&
              (response.changes.isEmpty || response.nextCursor == cursor))) {
        throw const ApiException(
          'INVALID_SYNC_RESPONSE',
          'Pull response does not advance the sync cursor safely.',
          500,
        );
      }
      for (final change in response.changes) {
        final payload = await _cipher.decrypt(change);
        if (change.entityType == AiConfigStore.entityType) {
          await aiConfig.save(AiConfig.fromJson(payload), change.version);
        } else {
          decrypted['${change.entityType}:${change.entityId}'] = payload;
          records.add(change);
        }
      }
      pulled += response.changes.length;
      cursor = response.nextCursor;
      hasMore = response.hasMore;
    }
    final conflicts = await _db.transaction((txn) async {
      var pageConflicts = 0;
      final changes = [...records]
        ..sort(
          (left, right) =>
              _entityOrder(left.entityType)
                  .compareTo(_entityOrder(right.entityType)),
        );
      for (final change in changes) {
        final key = '${change.entityType}:${change.entityId}';
        final payload = decrypted[key]!;
        final existingConflict = await txn.query(
          'sync_conflicts',
          where: 'entity_type = ? AND entity_id = ?',
          whereArgs: [change.entityType, change.entityId],
        );
        if (existingConflict.isNotEmpty) {
          await txn.update(
            'sync_conflicts',
            {'remote_json': jsonEncode(change.toJson())},
            where: 'entity_type = ? AND entity_id = ?',
            whereArgs: [change.entityType, change.entityId],
          );
          pageConflicts++;
          continue;
        }
        final localChanges = await txn.query(
          'sync_outbox',
          where: "entity_type = ? AND entity_id = ? AND state = 'pending'",
          whereArgs: [change.entityType, change.entityId],
          orderBy: 'position',
        );
        if (localChanges.isNotEmpty &&
            (localChanges.first['base_version']! as num).toInt() <
                change.version) {
          final local = localChanges.first;
          await txn.update(
            'sync_outbox',
            {'state': 'conflict'},
            where: 'position = ?',
            whereArgs: [local['position']],
          );
          await txn.insert('sync_conflicts', {
            'entity_type': change.entityType,
            'entity_id': change.entityId,
            'local_outbox_id': local['position'],
            'remote_json': jsonEncode(change.toJson()),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          pageConflicts++;
          continue;
        }
        final version = await _localVersion(txn, change);
        if (version < change.version) {
          await _applicator.apply(txn, change, payload);
          await _recordVersion(txn, change);
        }
      }
      await txn.update('sync_state', {'cursor': cursor}, where: 'id = 1');
      return pageConflicts;
    });
    return SyncSummary(pulled: pulled, conflicts: conflicts);
  }

  Future<List<SyncConflict>> listConflicts() async {
    final rows = await _db.rawQuery(
      '''SELECT c.*, o.payload_json FROM sync_conflicts c
        JOIN sync_outbox o ON o.position = c.local_outbox_id
        ORDER BY c.entity_type, c.entity_id''',
    );
    final result = <SyncConflict>[];
    for (final row in rows) {
      final remote = SyncChange.fromJson(
        jsonDecode(row['remote_json']! as String),
      );
      result.add(
        SyncConflict(
          entityType: row['entity_type']! as String,
          entityId: row['entity_id']! as String,
          localPayload: (jsonDecode(row['payload_json']! as String) as Map)
              .cast<String, Object?>(),
          remotePayload: await _cipher.decrypt(remote),
          remote: remote,
        ),
      );
    }
    return result;
  }

  Future<void> resolveConflict(
    String entityType,
    String entityId,
    ConflictResolution resolution,
  ) async {
    final conflicts = await _db.query(
      'sync_conflicts',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: [entityType, entityId],
    );
    if (conflicts.isEmpty) throw const NotFoundException('Sync conflict');
    final conflict = conflicts.single;
    final remote = SyncChange.fromJson(
      jsonDecode(conflict['remote_json']! as String),
    );
    final remotePayload = await _cipher.decrypt(remote);
    await _db.transaction((txn) async {
      if (resolution == ConflictResolution.acceptServer) {
        await _applicator.apply(txn, remote, remotePayload);
        await _recordVersion(txn, remote);
        await txn.delete(
          'sync_outbox',
          where: 'position = ?',
          whereArgs: [conflict['local_outbox_id']],
        );
      } else {
        await txn.update(
          'sync_outbox',
          {
            'base_version': remote.version,
            'state': 'pending',
            'batch_id': null,
          },
          where: 'position = ?',
          whereArgs: [conflict['local_outbox_id']],
        );
      }
      await txn.delete(
        'sync_conflicts',
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: [entityType, entityId],
      );
      // Earlier versions replaced a conflict without its outbox row, which
      // then stayed in the conflict state with nothing left to resolve it.
      await txn.delete(
        'sync_outbox',
        where: "state = 'conflict' AND position NOT IN (SELECT local_outbox_id FROM sync_conflicts)",
      );
    });
  }

  Future<int> pendingChanges() async => Sqflite.firstIntValue(
    await _db.rawQuery(
      "SELECT COUNT(*) FROM sync_outbox WHERE state = 'pending'",
    ),
  )!;

  Future<SyncStatus> status() async =>
      SyncStatus.fromJson(await _auth.authorizedRequest('GET', 'sync/status'));

  Future<_PreparedBatch?> _prepareBatch() async {
    final pending = await _db.query(
      'sync_batches',
      where: "state = 'pending'",
      orderBy: 'created_at',
      limit: 1,
    );
    if (pending.isNotEmpty) {
      return _PreparedBatch(
        pending.single['id']! as String,
        pending.single['request_json']! as String,
      );
    }
    return _db.transaction((txn) async {
      final rows = await txn.query(
        'sync_outbox',
        where: "state = 'pending' AND batch_id IS NULL",
        orderBy: 'position',
        limit: _batchLimit,
      );
      if (rows.isEmpty) return null;
      final changes = <SyncChangeInput>[];
      for (final row in rows) {
        changes.add(
          await _cipher.encrypt(
            entityType: row['entity_type']! as String,
            entityId: row['entity_id']! as String,
            baseVersion: (row['base_version']! as num).toInt(),
            deleted: (row['deleted']! as num).toInt() != 0,
            payload: (jsonDecode(row['payload_json']! as String) as Map)
                .cast<String, Object?>(),
          ),
        );
      }
      final requestJson = jsonEncode({
        'changes': changes.map((change) => change.toJson()).toList(),
      });
      final id = _database.idGenerator();
      await txn.insert('sync_batches', {
        'id': id,
        'request_json': requestJson,
        'state': 'pending',
        'created_at': _database.clock(),
      });
      final positions = rows.map((row) => row['position']).toList();
      await txn.update(
        'sync_outbox',
        {'batch_id': id},
        where: 'position IN (${List.filled(positions.length, '?').join(', ')})',
        whereArgs: positions,
      );
      return _PreparedBatch(id, requestJson);
    });
  }

  Future<(int, int)> _processPushResponse(
    _PreparedBatch batch,
    PushResponse response,
    Map<String, Map<String, Object?>> remoteConflicts,
  ) async {
    return _db.transaction((txn) async {
      final rows = await txn.query(
        'sync_outbox',
        where: 'batch_id = ?',
        whereArgs: [batch.id],
      );
      if (rows.length != response.results.length) {
        throw const ApiException(
          'INVALID_SYNC_RESPONSE',
          'Push response does not match the persisted batch.',
          500,
        );
      }
      var pushed = 0;
      var conflicts = 0;
      for (final result in response.results) {
        final matching = rows.where(
          (row) =>
              row['entity_type'] == result.entityType &&
              row['entity_id'] == result.entityId,
        );
        if (matching.isEmpty) {
          throw const ApiException(
            'INVALID_SYNC_RESPONSE',
            'Push response contains an unknown entity.',
            500,
          );
        }
        final local = matching.first;
        if (result.status == PushStatus.applied) {
          final change = result.change;
          if (change == null) {
            throw const ApiException(
              'INVALID_SYNC_RESPONSE',
              'Applied push result has no server change.',
              500,
            );
          }
          await _recordVersion(txn, change);
          await txn.delete(
            'sync_outbox',
            where: 'position = ?',
            whereArgs: [local['position']],
          );
          await txn.update(
            'sync_outbox',
            {'base_version': change.version},
            where: "entity_type = ? AND entity_id = ? AND state = 'pending' AND batch_id IS NULL",
            whereArgs: [change.entityType, change.entityId],
          );
          pushed++;
        } else {
          final current = result.current;
          if (current == null ||
              !remoteConflicts.containsKey(
                '${result.entityType}:${result.entityId}',
              )) {
            throw const ApiException(
              'INVALID_SYNC_RESPONSE',
              'Conflict push result has no current server change.',
              500,
            );
          }
          await txn.update(
            'sync_outbox',
            {'state': 'conflict'},
            where: 'position = ?',
            whereArgs: [local['position']],
          );
          await _foldLaterEdits(txn, local);
          await txn.insert('sync_conflicts', {
            'entity_type': result.entityType,
            'entity_id': result.entityId,
            'local_outbox_id': local['position'],
            'remote_json': jsonEncode(current.toJson()),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          conflicts++;
        }
      }
      await txn.update(
        'sync_batches',
        {
          'state': 'completed',
          'response_json': jsonEncode({
            'results': response.results
                .map(
                  (result) => {
                    'entityId': result.entityId,
                    'entityType': result.entityType,
                    'status': result.status.name,
                    'change': result.change?.toJson(),
                    'current': result.current?.toJson(),
                  },
                )
                .toList(),
          }),
        },
        where: 'id = ?',
        whereArgs: [batch.id],
      );
      return (pushed, conflicts);
    });
  }

  /// Edits queued while [conflicted] was in flight share its stale base
  /// version, so pushing them would only conflict again. Each row holds the
  /// whole entity, so the newest one becomes the local side of the conflict.
  Future<void> _foldLaterEdits(
    DatabaseExecutor txn,
    Map<String, Object?> conflicted,
  ) async {
    const later =
        "entity_type = ? AND entity_id = ? AND state = 'pending' AND batch_id IS NULL";
    final args = [conflicted['entity_type'], conflicted['entity_id']];
    final rows = await txn.query(
      'sync_outbox',
      where: later,
      whereArgs: args,
      orderBy: 'position DESC',
      limit: 1,
    );
    if (rows.isEmpty) return;
    await txn.update(
      'sync_outbox',
      {
        'payload_json': rows.single['payload_json'],
        'deleted': rows.single['deleted'],
      },
      where: 'position = ?',
      whereArgs: [conflicted['position']],
    );
    await txn.delete('sync_outbox', where: later, whereArgs: args);
  }

  Future<int> _localVersion(DatabaseExecutor txn, SyncChange change) async {
    final rows = await txn.query(
      'sync_entities',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: [change.entityType, change.entityId],
    );
    return rows.isEmpty ? 0 : (rows.single['version']! as num).toInt();
  }

  Future<void> _recordVersion(DatabaseExecutor txn, SyncChange change) async {
    await txn.rawInsert(
      '''INSERT INTO sync_entities(entity_type, entity_id, version, sequence)
        VALUES (?, ?, ?, ?) ON CONFLICT(entity_type, entity_id) DO UPDATE SET
        version = excluded.version, sequence = excluded.sequence''',
      [change.entityType, change.entityId, change.version, change.sequence],
    );
  }

  int _entityOrder(String type) => switch (type) {
    'deck_folder' => 0,
    'deck' => 1,
    'note' => 2,
    'card' => 3,
    'review_log' => 4,
    'setting' => 5,
    _ => 6,
  };
}

final class _PreparedBatch {
  const _PreparedBatch(this.id, this.requestJson);
  final String id;
  final String requestJson;
}
