import 'dart:convert';
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../errors.dart';
import '../models.dart';
import '../scheduler/fsrs7.dart';
import 'app_database.dart';
import 'outbox.dart';

part 'library.dart';
part 'notes.dart';
part 'reviews.dart';
part 'score.dart';
part 'stats.dart';

final class LocalStore {
  LocalStore(this.database);

  final AppDatabase database;

  Database get _db => database.db;
  int get _now => database.clock();
  String get _newId => database.idGenerator();

  Future<void> close() => database.close();
}

int _rowInt(Object? value) => (value! as num).toInt();
double _rowDouble(Object? value) => (value! as num).toDouble();

DeckFolder _folderFromRow(Map<String, Object?> row) => DeckFolder(
  id: row['id']! as String,
  name: row['name']! as String,
  icon: row['icon']! as String,
  position: _rowInt(row['position']),
  createdAt: _rowInt(row['created_at']),
  updatedAt: _rowInt(row['updated_at']),
  parentId: row['parent_id'] as String?,
);

Deck _deckFromRow(Map<String, Object?> row) => Deck(
  id: row['id']! as String,
  name: row['name']! as String,
  description: row['description']! as String,
  favorite: _rowInt(row['favorite']) != 0,
  newCardsPerDay: _rowInt(row['new_cards_per_day']),
  createdAt: _rowInt(row['created_at']),
  updatedAt: _rowInt(row['updated_at']),
  newCount: _rowInt(row['new_count'] ?? 0),
  learningCount: _rowInt(row['learning_count'] ?? 0),
  dueCount: _rowInt(row['due_count'] ?? 0),
  totalCount: _rowInt(row['total_count'] ?? 0),
  folderId: row['folder_id'] as String?,
  icon: row['icon']! as String,
  position: _rowInt(row['position']),
);

NoteView _noteFromRow(Map<String, Object?> row) => NoteView(
  id: row['id']! as String,
  deckId: row['deck_id']! as String,
  deckName: row['deck_name']! as String,
  kind: CardKind.parse(row['kind']! as String),
  front: row['front']! as String,
  back: row['back']! as String,
  tags: row['tags']! as String,
  createdAt: _rowInt(row['created_at']),
  updatedAt: _rowInt(row['updated_at']),
  cardCount: _rowInt(row['card_count'] ?? 0),
  dueCount: _rowInt(row['due_count'] ?? 0),
  hint: row['hint'] as String? ?? '',
  caseSensitive: _answerConfig(row)['case_sensitive'] as bool? ?? true,
  ignoreWhitespace: _answerConfig(row)['ignore_whitespace'] as bool? ?? true,
);

Map<String, Object?> _answerConfig(Map<String, Object?> row) =>
    (jsonDecode(row['answer_config'] as String? ?? '{}') as Map)
        .cast<String, Object?>();

SchedulingState _schedulingFromRow(Map<String, Object?> row) => SchedulingState(
  due: _rowInt(row['due']),
  stability: _rowDouble(row['stability']),
  stabilityFast: _rowDouble(row['stability_fast']),
  difficulty: _rowDouble(row['difficulty']),
  elapsedDays: _rowDouble(row['elapsed_days']),
  scheduledDays: _rowDouble(row['scheduled_days']),
  learningSteps: _rowInt(row['learning_steps']),
  reps: _rowInt(row['reps']),
  lapses: _rowInt(row['lapses']),
  state: _rowInt(row['state']),
  lastReview: row['last_review'] == null ? null : _rowInt(row['last_review']),
);

CardView _cardFromRow(Map<String, Object?> row) => CardView(
  id: row['id']! as String,
  noteId: row['note_id']! as String,
  deckId: row['deck_id']! as String,
  deckName: row['deck_name']! as String,
  kind: CardKind.parse(row['kind']! as String),
  front: row['front']! as String,
  back: row['back']! as String,
  tags: row['tags']! as String,
  clozeIndex: _rowInt(row['cloze_index']),
  scheduling: _schedulingFromRow(row),
  hint: row['hint'] as String? ?? '',
  caseSensitive: _answerConfig(row)['case_sensitive'] as bool? ?? true,
  ignoreWhitespace: _answerConfig(row)['ignore_whitespace'] as bool? ?? true,
);
