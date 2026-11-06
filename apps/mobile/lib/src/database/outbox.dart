import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../errors.dart';
import 'app_database.dart';

extension OutboxWrites on AppDatabase {
  Future<void> assertNoConflict(
    DatabaseExecutor executor,
    String entityType,
    String entityId,
  ) async {
    final rows = await executor.query(
      'sync_conflicts',
      columns: ['entity_id'],
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: [entityType, entityId],
    );
    if (rows.isNotEmpty) throw SyncConflictException(entityId);
  }

  Future<int> syncedVersion(
    DatabaseExecutor executor,
    String entityType,
    String entityId,
  ) async {
    final rows = await executor.query(
      'sync_entities',
      columns: ['version'],
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: [entityType, entityId],
    );
    return rows.isEmpty ? 0 : (rows.single['version']! as num).toInt();
  }

  Future<void> queueChange(
    DatabaseExecutor executor,
    String entityType,
    String entityId,
    Map<String, Object?> payload, {
    bool deleted = false,
  }) async {
    await assertNoConflict(executor, entityType, entityId);
    // A tombstone carries only its identity, so deleted content does not stay
    // on the server, even encrypted.
    final encoded = jsonEncode(
      deleted ? {(entityType == 'setting' ? 'key' : 'id'): entityId} : payload,
    );
    if (entityType != 'review_log') {
      final existing = await executor.query(
        'sync_outbox',
        where: "entity_type = ? AND entity_id = ? AND state = 'pending' AND batch_id IS NULL",
        whereArgs: [entityType, entityId],
        orderBy: 'position',
      );
      if (existing.isNotEmpty) {
        await executor.update(
          'sync_outbox',
          {'payload_json': encoded, 'deleted': deleted ? 1 : 0},
          where: 'position = ?',
          whereArgs: [existing.first['position']],
        );
        return;
      }
    }
    final version = await syncedVersion(executor, entityType, entityId);
    await executor.insert('sync_outbox', {
      'entity_type': entityType,
      'entity_id': entityId,
      'base_version': version,
      'payload_json': encoded,
      'deleted': deleted ? 1 : 0,
      'state': 'pending',
    });
  }
}
