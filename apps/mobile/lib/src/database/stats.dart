part of 'local_store.dart';

extension StatsStore on LocalStore {
  Future<Dashboard> getDashboard() async {
    final timestamp = _now;
    final queue = await reviewQueue();
    final total = Sqflite.firstIntValue(
      await _db.rawQuery('SELECT COUNT(*) FROM review_logs'),
    )!;
    final retention =
        (await _db.rawQuery(
              'SELECT AVG(CASE WHEN rating > 1 THEN 1.0 ELSE 0.0 END) value FROM review_logs WHERE reviewed_at >= ?',
              [timestamp - 30 * 86400000],
            )).single['value']
            as num?;
    final rows = await _db.rawQuery(
      '''SELECT date(reviewed_at / 1000, 'unixepoch', 'localtime') day, COUNT(*) count
        FROM review_logs WHERE reviewed_at >= ? GROUP BY day ORDER BY day''',
      [timestamp - 370 * 86400000],
    );
    final activity = rows
        .map(
          (row) => ActivityDay(
            date: row['day']! as String,
            count: _rowInt(row['count']),
          ),
        )
        .toList(growable: false);
    final dates = activity.map((day) => day.date).toSet();
    final today = DateTime.fromMillisecondsSinceEpoch(timestamp);
    var cursor = DateTime(today.year, today.month, today.day);
    String date(DateTime value) =>
        '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
    if (!dates.contains(date(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (dates.contains(date(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return Dashboard(
      dueToday: queue.length,
      streak: streak,
      retention: (retention?.toDouble() ?? 0) * 100,
      totalReviews: total,
      activeDays: activity.length,
      activity: activity,
    );
  }
}
