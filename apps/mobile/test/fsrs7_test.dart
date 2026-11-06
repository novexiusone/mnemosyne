import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/scheduler/fsrs7.dart';

void main() {
  const scheduler = Fsrs7Scheduler(desiredRetention: 0.9);

  test('whole learning histories match ts-fsrs step by step', () {
    final histories = jsonDecode(
      File('test/fixtures/fsrs7_ts_fsrs_vectors.json').readAsStringSync(),
    ) as List;
    for (final history in histories) {
      final scheduler = Fsrs7Scheduler(
        desiredRetention: (history['retention'] as num).toDouble(),
      );
      var card = SchedulingState.initial(1700000000000);
      for (final step in history['steps'] as List) {
        card = scheduler.review(
          card,
          Rating.values[(step['grade'] as int) - 1],
          step['now'] as int,
        );
        expect(card.due, step['due']);
        expect(card.stability, closeTo(step['stability'] as num, 1e-8));
        expect(
          card.stabilityFast,
          closeTo(step['stability_fast'] as num, 1e-8),
        );
        expect(card.difficulty, closeTo(step['difficulty'] as num, 1e-8));
        expect(
          card.scheduledDays,
          closeTo(step['scheduled_days'] as num, 1e-9),
        );
        expect(card.learningSteps, step['learning_steps']);
        expect(card.state, step['state']);
        expect(card.lapses, step['lapses']);
      }
    }
  });

  test('new-card previews match pinned ts-fsrs FSRS-7 vectors', () {
    final initial = SchedulingState.initial(1700000000000);
    final expected = <Rating, List<num>>{
      Rating.again: [
        1700000060000,
        0.1104,
        0.08832,
        6.1686,
        0.0006944444444444445,
        1,
      ],
      Rating.hard: [
        1700051620645,
        2.2395,
        1.7916,
        5.26127831,
        0.5974611740746611,
        1,
      ],
      Rating.good: [
        1700412795164,
        3.9221,
        3.13768,
        3.53072398,
        4.777721809269842,
        2,
      ],
      Rating.easy: [1704654325937, 11.7841, 9.42728, 1, 53.86951316227522, 2],
    };

    for (final rating in Rating.values) {
      final result = scheduler.review(initial, rating, 1700000000000);
      final vector = expected[rating]!;
      expect(result.due, vector[0], reason: rating.name);
      expect(result.stability, closeTo(vector[1], 1e-8), reason: rating.name);
      expect(
        result.stabilityFast,
        closeTo(vector[2], 1e-8),
        reason: rating.name,
      );
      expect(result.difficulty, closeTo(vector[3], 1e-8), reason: rating.name);
      expect(
        result.scheduledDays,
        closeTo(vector[4], 1e-12),
        reason: rating.name,
      );
      expect(result.state, vector[5], reason: rating.name);
      expect(result.reps, 1);
      expect(result.lastReview, 1700000000000);
    }
  });

  test(
    'sequential reviews preserve dual trace, lapse and monotonic intervals',
    () {
      final reviews = [
        (
          Rating.good,
          1700000000000,
          1700412795164,
          3.9221,
          3.13768,
          3.53072398,
          2,
          0,
        ),
        (
          Rating.good,
          1700000600000,
          1700870772121,
          5.69148946,
          32.23815599,
          3.49771674,
          2,
          0,
        ),
        (
          Rating.again,
          1700086400000,
          1700087000000,
          1.54699726,
          0.50257867,
          9.03378128,
          3,
          1,
        ),
        (
          Rating.easy,
          1700518400000,
          1700691200000,
          4.08384226,
          34.46989163,
          8.55454373,
          2,
          1,
        ),
      ];
      var card = SchedulingState.initial(1700000000000);

      for (final vector in reviews) {
        card = scheduler.review(card, vector.$1, vector.$2);
        expect(card.due, vector.$3);
        expect(card.stability, closeTo(vector.$4, 1e-8));
        expect(card.stabilityFast, closeTo(vector.$5, 1e-8));
        expect(card.difficulty, closeTo(vector.$6, 1e-8));
        expect(card.state, vector.$7);
        expect(card.lapses, vector.$8);
      }
      expect(card.scheduledDays, 2);
      expect(card.reps, 4);
    },
  );
}
