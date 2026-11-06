import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../errors.dart';
import '../models.dart';
import 'models.dart';

final class RemoteApplicator {
  const RemoteApplicator();

  Future<void> apply(
    DatabaseExecutor executor,
    SyncChange change,
    Map<String, Object?> payload,
  ) async {
    final idKey = change.entityType == 'setting' ? 'key' : 'id';
    if (payload[idKey] != change.entityId) {
      throw const ValidationException(
        'SYNC_PAYLOAD_ID_MISMATCH',
        'Encrypted payload identity does not match its envelope.',
      );
    }
    if (change.deleted) {
      await _delete(executor, change);
      return;
    }
    switch (change.entityType) {
      case 'deck_folder':
        final folder = DeckFolder.fromJson(payload);
        await _upsert(executor, 'deck_folders', 'id', {
          'id': folder.id,
          'name': folder.name,
          'icon': folder.icon,
          'parent_id': folder.parentId,
          'position': folder.position,
          'created_at': folder.createdAt,
          'updated_at': folder.updatedAt,
          'deleted_at': null,
        });
      case 'deck':
        final deck = Deck.fromJson(payload);
        await _upsert(executor, 'decks', 'id', {
          'id': deck.id,
          'name': deck.name,
          'description': deck.description,
          'favorite': deck.favorite ? 1 : 0,
          'new_cards_per_day': deck.newCardsPerDay,
          'created_at': deck.createdAt,
          'updated_at': deck.updatedAt,
          'folder_id': deck.folderId,
          'icon': deck.icon,
          'position': deck.position,
          'deleted_at': null,
        });
      case 'note':
        final note = NoteView.fromJson(payload);
        await _upsert(executor, 'notes', 'id', {
          'id': note.id,
          'deck_id': note.deckId,
          'kind': note.kind.wireName,
          'front': note.front,
          'back': note.back,
          'tags': note.tags,
          'hint': note.hint,
          'answer_config': note.answerConfig,
          'created_at': note.createdAt,
          'updated_at': note.updatedAt,
          'deleted_at': null,
        });
      case 'card':
        final card = CardView.fromJson(payload);
        await _upsert(executor, 'cards', 'id', {
          'id': card.id,
          'note_id': card.noteId,
          'deck_id': card.deckId,
          'cloze_index': card.clozeIndex,
          'due': card.scheduling.due,
          'stability': card.scheduling.stability,
          'stability_fast': card.scheduling.stabilityFast,
          'difficulty': card.scheduling.difficulty,
          'elapsed_days': card.scheduling.elapsedDays,
          'scheduled_days': card.scheduling.scheduledDays,
          'learning_steps': card.scheduling.learningSteps,
          'reps': card.scheduling.reps,
          'lapses': card.scheduling.lapses,
          'state': card.scheduling.state,
          'last_review': card.scheduling.lastReview,
          'deleted_at': null,
        });
      case 'review_log':
        final log = ReviewLog.fromJson(payload);
        await executor.insert('review_logs', {
          'id': log.id,
          'card_id': log.cardId,
          'rating': log.rating.value,
          'review_duration_ms': log.reviewDurationMs,
          'reviewed_at': log.reviewedAt,
          'previous_state': log.previous.state,
          'previous_json': jsonEncode(log.previous.toJson()),
          'next_json': jsonEncode(log.next.toJson()),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      case 'setting':
        await _upsert(executor, 'settings', 'key', {
          'key': payload['key'],
          'value': payload['value'],
        });
      default:
        throw const ValidationException(
          'UNKNOWN_SYNC_ENTITY',
          'The remote entity type is not supported.',
        );
    }
  }

  Future<void> _delete(DatabaseExecutor executor, SyncChange change) async {
    final timestamp = change.updatedAt;
    switch (change.entityType) {
      case 'deck_folder':
        await executor.update(
          'deck_folders',
          {'deleted_at': timestamp},
          where: 'id = ?',
          whereArgs: [change.entityId],
        );
        await executor.update(
          'decks',
          {'folder_id': null},
          where: 'folder_id = ?',
          whereArgs: [change.entityId],
        );
        await executor.update(
          'deck_folders',
          {'parent_id': null},
          where: 'parent_id = ?',
          whereArgs: [change.entityId],
        );
      case 'deck':
        await executor.update(
          'decks',
          {'deleted_at': timestamp},
          where: 'id = ?',
          whereArgs: [change.entityId],
        );
        await executor.update(
          'notes',
          {'deleted_at': timestamp},
          where: 'deck_id = ?',
          whereArgs: [change.entityId],
        );
        await executor.update(
          'cards',
          {'deleted_at': timestamp},
          where: 'deck_id = ?',
          whereArgs: [change.entityId],
        );
      case 'note':
        await executor.update(
          'notes',
          {'deleted_at': timestamp},
          where: 'id = ?',
          whereArgs: [change.entityId],
        );
        await executor.update(
          'cards',
          {'deleted_at': timestamp},
          where: 'note_id = ?',
          whereArgs: [change.entityId],
        );
      case 'card':
        await executor.update(
          'cards',
          {'deleted_at': timestamp},
          where: 'id = ?',
          whereArgs: [change.entityId],
        );
      case 'setting':
        await executor.delete(
          'settings',
          where: 'key = ?',
          whereArgs: [change.entityId],
        );
      case 'review_log':
        throw const ValidationException(
          'IMMUTABLE_REVIEW_LOG',
          'Review logs cannot be deleted through sync.',
        );
      default:
        throw const ValidationException(
          'UNKNOWN_SYNC_ENTITY',
          'The remote entity type is not supported.',
        );
    }
  }

  Future<void> _upsert(
    DatabaseExecutor executor,
    String table,
    String primaryKey,
    Map<String, Object?> values,
  ) async {
    final columns = values.keys.toList(growable: false);
    final placeholders = List.filled(columns.length, '?').join(', ');
    final updates = columns
        .where((column) => column != primaryKey)
        .map((column) => '$column = excluded.$column')
        .join(', ');
    await executor.rawInsert(
      'INSERT INTO $table (${columns.join(', ')}) VALUES ($placeholders) '
      'ON CONFLICT($primaryKey) DO UPDATE SET $updates',
      values.values.toList(growable: false),
    );
  }
}
