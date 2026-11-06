import '../../mnemosyne_backend.dart';

const _secondsPerCard = 20;

/// Everything the home screen shows, loaded in one pass from the local store.
final class HomeData {
  const HomeData({
    required this.now,
    required this.score,
    required this.streak,
    required this.newCount,
    required this.learningCount,
    required this.dueCount,
    required this.doneToday,
    this.activity = const [],
  });

  final DateTime now;
  final MemoryScore? score;
  final int streak;
  final int newCount;
  final int learningCount;
  final int dueCount;
  final int doneToday;
  final List<ActivityDay> activity;

  int get open => newCount + learningCount + dueCount;
  int get goal => doneToday + open;
  int get minutes => (open * _secondsPerCard / 60).ceil();

  static Future<HomeData> load(LocalStore store) async {
    final now = DateTime.now();
    final score = await store.currentScore();
    final dashboard = await store.getDashboard();
    final queue = await store.reviewQueue();
    final today = localDay(now);
    int countState(bool Function(int state) matches) =>
        queue.where((card) => matches(card.scheduling.state)).length;
    return HomeData(
      now: now,
      score: score,
      streak: dashboard.streak,
      newCount: countState((state) => state == 0),
      learningCount: countState((state) => state == 1 || state == 3),
      dueCount: countState((state) => state == 2),
      doneToday: dashboard.activity
          .where((day) => day.date == today)
          .fold(0, (sum, day) => sum + day.count),
      activity: dashboard.activity,
    );
  }
}

/// The `YYYY-MM-DD` key the backend uses for activity days.
String localDay(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
