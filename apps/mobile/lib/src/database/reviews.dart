part of 'local_store.dart';

const _cardSelect = '''SELECT c.*, d.name deck_name, n.kind, n.front, n.back, n.tags, n.hint, n.answer_config
  FROM cards c JOIN notes n ON n.id = c.note_id JOIN decks d ON d.id = c.deck_id''';

extension ReviewStore on LocalStore {
  Future<List<CardView>> reviewQueue({String? deckId}) async {
    final timestamp = _now;
    final rows = await _db.rawQuery(
      '''$_cardSelect WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL AND d.deleted_at IS NULL
        AND (c.state = 0 OR c.due <= ?)
        ORDER BY CASE WHEN c.state = 0 THEN 1 ELSE 0 END, c.due, c.id''',
      [timestamp],
    );
    final usedRows = await _db.rawQuery(
      '''SELECT c.deck_id, COUNT(DISTINCT r.card_id) used FROM review_logs r
        JOIN cards c ON c.id = r.card_id
        WHERE r.previous_state = 0
          AND date(r.reviewed_at / 1000, 'unixepoch', 'localtime') = date(? / 1000, 'unixepoch', 'localtime')
        GROUP BY c.deck_id''',
      [timestamp],
    );
    final used = {
      for (final row in usedRows)
        row['deck_id']! as String: _rowInt(row['used']),
    };
    final decks = await listDecks();
    final limits = {for (final deck in decks) deck.id: deck.newCardsPerDay};
    final introduced = <String, int>{};
    return rows
        .map(_cardFromRow)
        .where((card) {
          if (deckId != null && card.deckId != deckId) return false;
          if (card.scheduling.state != 0) return true;
          final remaining = math.max(
            0,
            (limits[card.deckId] ?? 20) - (used[card.deckId] ?? 0),
          );
          final position = introduced[card.deckId] ?? 0;
          introduced[card.deckId] = position + 1;
          return position < remaining;
        })
        .toList(growable: false);
  }

  Future<CardView> getCard(String id) => _cardIn(_db, id);

  Future<List<SchedulingState>> previewReviews(String cardId) async {
    final card = await _cardIn(_db, cardId);
    final retention = (await getSettings()).desiredRetention;
    final scheduler = Fsrs7Scheduler(desiredRetention: retention);
    return Rating.values
        .map((rating) => scheduler.review(card.scheduling, rating, _now))
        .toList(growable: false);
  }

  Future<CardView> reviewCard(
    String cardId,
    Rating rating, {
    int reviewDurationMs = 0,
  }) async {
    final reviewedAt = _now;
    final reviewId = _newId;
    await _db.transaction((txn) async {
      final card = await _cardIn(txn, cardId);
      final settingsRows = await txn.query('settings');
      final values = {
        for (final row in settingsRows)
          row['key']! as String: row['value']! as String,
      };
      final retention =
          double.tryParse(values['desired_retention'] ?? '') ?? 0.9;
      final previous = card.scheduling;
      final next = Fsrs7Scheduler(desiredRetention: retention)
          .review(previous, rating, reviewedAt);
      final currentRows = await txn.query(
        'cards',
        columns: ['due', 'reps', 'state'],
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [cardId],
      );
      if (currentRows.isEmpty) throw const NotFoundException('Study card');
      final current = currentRows.single;
      if (_rowInt(current['due']) != previous.due ||
          _rowInt(current['reps']) != previous.reps ||
          _rowInt(current['state']) != previous.state) {
        throw const ConcurrentReviewException();
      }
      await txn.update(
        'cards',
        _schedulingValues(next),
        where: 'id = ?',
        whereArgs: [cardId],
      );
      final log = ReviewLog(
        id: reviewId,
        cardId: cardId,
        rating: rating,
        reviewDurationMs: math.max(0, reviewDurationMs),
        reviewedAt: reviewedAt,
        previous: previous,
        next: next,
      );
      await txn.insert('review_logs', {
        'id': reviewId,
        'card_id': cardId,
        'rating': rating.value,
        'review_duration_ms': log.reviewDurationMs,
        'reviewed_at': reviewedAt,
        'previous_state': previous.state,
        'previous_json': jsonEncode(previous.toJson()),
        'next_json': jsonEncode(next.toJson()),
      });
      await database.queueChange(txn, 'card', cardId, {
        'id': card.id,
        'noteId': card.noteId,
        'deckId': card.deckId,
        'clozeIndex': card.clozeIndex,
        ...next.toJson(),
      });
      await database.queueChange(txn, 'review_log', reviewId, log.toJson());
    });
    return _cardIn(_db, cardId);
  }

  Future<CardView> _cardIn(DatabaseExecutor executor, String id) async {
    final rows = await executor.rawQuery(
      '''$_cardSelect WHERE c.id = ? AND c.deleted_at IS NULL
        AND n.deleted_at IS NULL AND d.deleted_at IS NULL''',
      [id],
    );
    if (rows.isEmpty) throw const NotFoundException('Study card');
    return _cardFromRow(rows.single);
  }
}
