part of 'local_store.dart';

extension NoteStore on LocalStore {
  Future<List<NoteView>> listNotes({String? deckId, String? query}) async {
    final rows = await _db.rawQuery(
      '''SELECT n.*, d.name deck_name,
        (SELECT COUNT(*) FROM cards c WHERE c.note_id = n.id AND c.deleted_at IS NULL) card_count,
        (SELECT COUNT(*) FROM cards c WHERE c.note_id = n.id AND c.deleted_at IS NULL AND c.due <= ?) due_count
        FROM notes n JOIN decks d ON d.id = n.deck_id
        WHERE n.deleted_at IS NULL AND d.deleted_at IS NULL
        ORDER BY n.updated_at DESC''',
      [_now],
    );
    final needle = query?.trim().toLowerCase() ?? '';
    return rows
        .map(_noteFromRow)
        .where((note) {
          if (deckId != null && note.deckId != deckId) return false;
          return needle.isEmpty ||
              note.front.toLowerCase().contains(needle) ||
              note.back.toLowerCase().contains(needle) ||
              note.tags.toLowerCase().contains(needle);
        })
        .toList(growable: false);
  }

  Future<NoteView> createNote(NoteInput input) async {
    final id = _newId;
    await _db.transaction((txn) => _insertNote(txn, id, input));
    return _noteIn(_db, id);
  }

  Future<int> createNotes(List<NoteInput> inputs) async {
    await _db.transaction((txn) async {
      for (final input in inputs) {
        await _insertNote(txn, _newId, input);
      }
    });
    return inputs.length;
  }

  Future<void> _insertNote(
    DatabaseExecutor txn,
    String id,
    NoteInput input,
  ) async {
    final value = input.normalized();
    final timestamp = _now;
    final note = NoteView(
      id: id,
      deckId: value.deckId,
      deckName: '',
      kind: value.kind,
      front: value.front,
      back: value.back,
      tags: value.tags,
      hint: value.hint,
      createdAt: timestamp,
      updatedAt: timestamp,
      caseSensitive: value.caseSensitive,
      ignoreWhitespace: value.ignoreWhitespace,
    );
    await txn.insert('notes', _noteValues(note));
    await database.queueChange(txn, 'note', id, note.toJson());
    for (final index in cardIndices(value.kind, value.front)) {
      await _insertCard(txn, note, index, timestamp);
    }
  }

  Future<NoteView> updateNote(String id, NoteInput input) async {
    final value = input.normalized();
    await _db.transaction((txn) async {
      final current = await _noteIn(txn, id);
      final timestamp = _now;
      final note = NoteView(
        id: id,
        deckId: value.deckId,
        deckName: '',
        kind: value.kind,
        front: value.front,
        back: value.back,
        tags: value.tags,
        hint: value.hint,
        createdAt: current.createdAt,
        updatedAt: timestamp,
        caseSensitive: value.caseSensitive,
        ignoreWhitespace: value.ignoreWhitespace,
      );
      await txn.update(
        'notes',
        _noteValues(note)..remove('created_at'),
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      await database.queueChange(txn, 'note', id, note.toJson());
      await txn.update(
        'cards',
        {'deck_id': value.deckId},
        where: 'note_id = ?',
        whereArgs: [id],
      );
      final existing = await txn.query(
        'cards',
        where: 'note_id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      final indices = cardIndices(value.kind, value.front);
      for (final card in existing) {
        final index = _rowInt(card['cloze_index']);
        final payload = _cardPayloadFromRow({...card, 'deck_id': value.deckId});
        if (!indices.contains(index)) {
          await txn.update(
            'cards',
            {'deleted_at': timestamp},
            where: 'id = ?',
            whereArgs: [card['id']],
          );
          await database.queueChange(
            txn,
            'card',
            card['id']! as String,
            payload,
            deleted: true,
          );
        } else {
          await database.queueChange(
            txn,
            'card',
            card['id']! as String,
            payload,
          );
        }
      }
      for (final index in indices) {
        final exists = existing.any(
          (card) => _rowInt(card['cloze_index']) == index,
        );
        if (!exists) await _insertCard(txn, note, index, timestamp);
      }
    });
    return _noteIn(_db, id);
  }

  Future<void> deleteNote(String id) async {
    await _db.transaction((txn) async {
      final note = await _noteIn(txn, id);
      final timestamp = _now;
      await txn.update(
        'notes',
        {'deleted_at': timestamp},
        where: 'id = ?',
        whereArgs: [id],
      );
      await database.queueChange(txn, 'note', id, note.toJson(), deleted: true);
      final cards = await txn.query(
        'cards',
        where: 'note_id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'cards',
        {'deleted_at': timestamp},
        where: 'note_id = ?',
        whereArgs: [id],
      );
      for (final card in cards) {
        await database.queueChange(
          txn,
          'card',
          card['id']! as String,
          _cardPayloadFromRow(card),
          deleted: true,
        );
      }
    });
  }

  Future<NoteView> _noteIn(DatabaseExecutor executor, String id) async {
    final rows = await executor.rawQuery(
      '''SELECT n.*, d.name deck_name, 0 card_count, 0 due_count
        FROM notes n JOIN decks d ON d.id = n.deck_id
        WHERE n.id = ? AND n.deleted_at IS NULL AND d.deleted_at IS NULL''',
      [id],
    );
    if (rows.isEmpty) throw const NotFoundException('Card');
    return _noteFromRow(rows.single);
  }

  Future<void> _insertCard(
    DatabaseExecutor txn,
    NoteView note,
    int clozeIndex,
    int timestamp,
  ) async {
    final id = _newId;
    final scheduling = SchedulingState.initial(timestamp);
    await txn.insert('cards', {
      'id': id,
      'note_id': note.id,
      'deck_id': note.deckId,
      'cloze_index': clozeIndex,
      ..._schedulingValues(scheduling),
    });
    await database.queueChange(txn, 'card', id, {
      'id': id,
      'noteId': note.id,
      'deckId': note.deckId,
      'clozeIndex': clozeIndex,
      ...scheduling.toJson(),
    });
  }
}

Map<String, Object?> _noteValues(NoteView note) => {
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
};

Map<String, Object?> _schedulingValues(SchedulingState state) => {
  'due': state.due,
  'stability': state.stability,
  'stability_fast': state.stabilityFast,
  'difficulty': state.difficulty,
  'elapsed_days': state.elapsedDays,
  'scheduled_days': state.scheduledDays,
  'learning_steps': state.learningSteps,
  'reps': state.reps,
  'lapses': state.lapses,
  'state': state.state,
  'last_review': state.lastReview,
};
