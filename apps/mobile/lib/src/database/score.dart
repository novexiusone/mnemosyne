part of 'local_store.dart';

const _scoreWindowDays = 14;
const _memoryWeight = 0.6;
const _punctualityWeight = 0.25;
const _consistencyWeight = 0.15;

extension ScoreStore on LocalStore {
  /// Computes the current score and records it as today's snapshot.
  ///
  /// Returns null until at least one card has been reviewed.
  Future<MemoryScore?> currentScore() async {
    final timestamp = _now;
    final rows = await _db.rawQuery('''SELECT c.* FROM cards c JOIN notes n ON n.id = c.note_id JOIN decks d ON d.id = c.deck_id
        WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL AND d.deleted_at IS NULL
          AND c.state != 0''');
    if (rows.isEmpty) return null;
    final cards = rows.map(_schedulingFromRow).toList(growable: false);
    final retention = (await getSettings()).desiredRetention;
    final scheduler = Fsrs7Scheduler(desiredRetention: retention);
    final meanRecall =
        cards.fold<double>(
          0,
          (sum, card) => sum + scheduler.retrievability(card, timestamp),
        ) /
        cards.length;
    final memory = math.min(1.0, meanRecall / retention);

    final now = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final today = DateTime(now.year, now.month, now.day);
    final overdue = cards
        .where((card) => card.due < today.millisecondsSinceEpoch)
        .length;
    final punctuality = 1 - overdue / cards.length;

    final windowStart = DateTime(
      today.year,
      today.month,
      today.day - (_scoreWindowDays - 1),
    );
    final activeDays = Sqflite.firstIntValue(
      await _db.rawQuery(
        '''SELECT COUNT(DISTINCT date(reviewed_at / 1000, 'unixepoch', 'localtime'))
          FROM review_logs WHERE reviewed_at >= ?''',
        [windowStart.millisecondsSinceEpoch],
      ),
    )!;

    final value =
        (100 *
                (_memoryWeight * memory +
                    _punctualityWeight * punctuality +
                    _consistencyWeight * activeDays / _scoreWindowDays))
            .round();
    final weeklyChange = await _recordSnapshot(today, value);
    return MemoryScore(
      value: value,
      memory: memory,
      punctuality: punctuality,
      activeDays: activeDays,
      windowDays: _scoreWindowDays,
      weeklyChange: weeklyChange,
    );
  }

  /// Stores [value] for [today] and returns the change to the score of
  /// seven to thirteen days ago, so a stale snapshot never counts as "this week".
  Future<int?> _recordSnapshot(DateTime today, int value) async {
    await _db.insert('score_snapshots', {
      'day': _localDay(today),
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    final previous = await _db.query(
      'score_snapshots',
      columns: ['value'],
      where: 'day <= ? AND day > ?',
      whereArgs: [
        _localDay(DateTime(today.year, today.month, today.day - 7)),
        _localDay(DateTime(today.year, today.month, today.day - 14)),
      ],
      orderBy: 'day DESC',
      limit: 1,
    );
    if (previous.isEmpty) return null;
    return value - _rowInt(previous.single['value']);
  }
}

String _localDay(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
