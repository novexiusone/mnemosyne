import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/features/home/activity_heatmap.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';

void main() {
  test('levels follow the desktop thresholds', () {
    expect([0, 1, 4, 5, 14, 15, 29, 30].map(heatLevel), [
      0,
      1,
      1,
      2,
      2,
      3,
      3,
      4,
    ]);
  });

  test('counts cover full weeks from Monday up to today', () {
    final wednesday = DateTime(2026, 11, 4);
    final counts = heatmapCounts(
      const [
        ActivityDay(date: '2026-10-26', count: 3),
        ActivityDay(date: '2026-11-04', count: 7),
        ActivityDay(date: '2026-11-05', count: 9),
      ],
      wednesday,
      2,
    );

    expect(counts, hasLength(10));
    expect(counts.first, 3);
    expect(counts.last, 7);
    expect(counts.where((count) => count > 0), hasLength(2));
  });
}
