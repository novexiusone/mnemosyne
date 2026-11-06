import 'dart:math' as math;

import '../errors.dart';
import '../models.dart';

const _weights = <double>[
  0.1104,
  2.2395,
  3.9221,
  11.7841,
  6.1686,
  0.6457,
  3.6807,
  1.9795,
  0,
  1.3826,
  0.7024,
  0.5999,
  0.8146,
  0.6398,
  1,
  1.3207,
  0.6707,
  3.8668,
  0.4416,
  0.0934,
  1.8631,
  0.6162,
  1.0869,
  0.1567,
  0.0801,
  0.2421,
  0.9464,
  0.1433,
  0.7145,
  0,
  0.5667,
  0.3734,
  0.5333,
  0.3048,
];

const _millisecondsPerDay = 86400000.0;
const _minTime = 1 / 86400;
const _logMinTime = -11.512925464970229;

double _clamp(double value, double minimum, double maximum) =>
    math.min(math.max(value, minimum), maximum);

double _round(double value) => (value * 100000000).round() / 100000000;

final class _Memory {
  const _Memory(this.stability, this.stabilityFast, this.difficulty);

  final double stability;
  final double stabilityFast;
  final double difficulty;
}

final class _FastParams {
  const _FastParams(this.decay, this.scale);
  final double decay;
  final double scale;
}

final class _CurveParams {
  const _CurveParams(
    this.fast,
    this.decay,
    this.scale,
    this.weight1,
    this.weight2,
  );

  final _FastParams fast;
  final double decay;
  final double scale;
  final double weight1;
  final double weight2;

  double get total => weight1 + weight2;
}

final class _CurveValue {
  const _CurveValue(this.retrievability, this.derivative, this.fastRecall);
  final double retrievability;
  final double derivative;
  final double fastRecall;
}

final class _StepValue {
  const _StepValue(this.scheduledMinutes, this.nextStep);
  final double scheduledMinutes;
  final int nextStep;
}

final class Fsrs7Scheduler {
  const Fsrs7Scheduler({this.desiredRetention = 0.9});

  final double desiredRetention;

  /// Probability of recalling [card] at [at]; zero for a card never reviewed.
  double retrievability(SchedulingState card, int at) {
    if (card.state == 0) return 0;
    final elapsedDays = math.max(
      0.0,
      (at - (card.lastReview ?? card.due)) / _millisecondsPerDay,
    );
    final memory = _Memory(card.stability, card.stabilityFast, card.difficulty);
    return _curve(elapsedDays, memory).retrievability;
  }

  SchedulingState review(SchedulingState card, Rating rating, int reviewedAt) {
    if (desiredRetention <= 0 || desiredRetention >= 1) {
      throw const ValidationException(
        'INVALID_RETENTION',
        'Desired retention must be between zero and one.',
      );
    }
    final elapsedDays = card.state == 0
        ? 0.0
        : math.max(
            0.0,
            (reviewedAt - (card.lastReview ?? card.due)) / _millisecondsPerDay,
          );
    final memory = _Memory(card.stability, card.stabilityFast, card.difficulty);
    final retrievability = _curve(elapsedDays, memory).retrievability;
    final nextMemories = {
      for (final grade in Rating.values)
        grade: _nextMemory(memory, elapsedDays, grade, retrievability),
    };
    final modelIntervals = {
      for (final grade in Rating.values)
        grade: _nextInterval(nextMemories[grade]!, desiredRetention),
    };
    final steps = _learningSteps(card);
    final intervals = <Rating, double>{};
    final overrides = <Rating, bool>{};
    for (final grade in Rating.values) {
      final step = steps[grade];
      final stepInterval = step == null ? null : step.scheduledMinutes / 1440;
      final model = modelIntervals[grade]!;
      double interval;
      if (grade == Rating.again && stepInterval != null) {
        interval = math.max(stepInterval, math.min(model, 1.0));
      } else if (stepInterval == null) {
        interval = math.max(model, 1.0);
      } else {
        interval = math.max(stepInterval, model);
      }
      intervals[grade] = interval;
      overrides[grade] = stepInterval != null && interval != stepInterval;
    }
    var scheduledDays = _monotonicInterval(rating, intervals);
    scheduledDays = math.min(scheduledDays, 36500.0);
    final nextMemory = nextMemories[rating]!;
    var state = 2;
    var learningStep = 0;
    final step = steps[rating];
    if ((rating == Rating.again && overrides[rating]!) || scheduledDays < 1) {
      state = switch (card.state) {
        0 => 1,
        2 => 3,
        _ => card.state,
      };
      if (step != null) learningStep = math.max(0, step.nextStep);
    }
    return SchedulingState(
      due: (reviewedAt + scheduledDays * _millisecondsPerDay).floor(),
      stability: nextMemory.stability,
      stabilityFast: nextMemory.stabilityFast,
      difficulty: nextMemory.difficulty,
      elapsedDays: 0,
      scheduledDays: scheduledDays,
      learningSteps: learningStep,
      reps: card.reps + 1,
      lapses: card.lapses + (card.state == 2 && rating == Rating.again ? 1 : 0),
      state: state,
      lastReview: reviewedAt,
    );
  }

  Map<Rating, _StepValue> _learningSteps(SchedulingState card) {
    final steps = card.state == 2 || card.state == 3
        ? const [10.0]
        : const [1.0, 10.0];
    if (steps.isEmpty || card.learningSteps >= steps.length) return {};
    if (card.state == 2) {
      return {
        Rating.again: _StepValue(steps[math.max(0, card.learningSteps)], 0),
      };
    }
    final first = steps.first;
    final second = steps.length > 1 ? steps[1] : null;
    final result = <Rating, _StepValue>{
      Rating.again: _StepValue(first, 0),
      Rating.hard: _StepValue(
        second == null ? first * 1.5 : (first + second) / 2,
        card.learningSteps,
      ),
    };
    final nextIndex = card.learningSteps + 1;
    if (nextIndex < steps.length) {
      final nextMinutes = card.learningSteps == 0 && second != null
          ? second
          : steps[nextIndex];
      if (nextMinutes > 0) {
        result[Rating.good] = _StepValue(nextMinutes, nextIndex);
      }
    }
    return result;
  }

  double _monotonicInterval(Rating rating, Map<Rating, double> intervals) {
    final candidates = [
      for (final grade in Rating.values)
        if (grade.value <= rating.value) intervals[grade]!,
    ];
    double? scheduledDay;
    var subDay = candidates.first;
    for (var index = 0; index < candidates.length; index++) {
      final interval = candidates[index];
      if (interval >= 1) {
        scheduledDay = math.min(
          scheduledDay == null
              ? interval
              : math.max(interval, scheduledDay + 1),
          36500.0,
        );
      } else if (scheduledDay == null && index > 0) {
        final raised = math.max(interval, subDay);
        final seconds = candidates[index - 1] * 86400;
        final raisedSeconds = raised * 86400;
        final intervalSeconds = interval * 86400;
        subDay =
            subDay > 0 &&
                intervalSeconds.round() >= seconds.round() &&
                raisedSeconds.round() == (subDay * 86400).round()
            ? subDay + 1 / 86400
            : raised;
      }
    }
    return scheduledDay ?? subDay;
  }

  _Memory _nextMemory(
    _Memory memory,
    double elapsedDays,
    Rating rating,
    double retrievability,
  ) {
    if (memory.stability == 0 &&
        memory.stabilityFast == 0 &&
        memory.difficulty == 0) {
      final stability = _clamp(_weights[rating.value - 1], 0.0001, 36500);
      return _Memory(
        _clamp(_round(stability), 0.0001, 36500),
        _clamp(_round(stability * 0.8), 0.0001, 36500),
        _clamp(_round(_initialDifficulty(rating)), 1, 10),
      );
    }
    if (memory.stability <= 0 || memory.stabilityFast <= 0) {
      throw const ValidationException(
        'INVALID_MEMORY_STATE',
        'Both FSRS-7 stabilities must be positive.',
      );
    }
    final s = _clamp(memory.stability, 0.0001, 36500);
    final sFast = _clamp(memory.stabilityFast, 0.0001, 36500);
    final d = _clamp(memory.difficulty, 1, 10);
    final stability = _nextStability(s, d, retrievability, rating, 7);
    final fastRecall = _fastComponent(elapsedDays, _prepareFast(sFast));
    var stabilityFast = _nextStability(sFast, d, fastRecall, rating, 15);
    if (rating == Rating.again) {
      stabilityFast = math.min(stabilityFast, stability * 0.8);
    }
    var deltaD = -_weights[6] * (rating.value - 3);
    if (rating == Rating.again) deltaD *= retrievability + 0.1;
    final difficulty =
        0.01 * _initialDifficulty(Rating.easy) +
        0.99 * (d + (10 - d) * deltaD / 9);
    return _Memory(
      _clamp(_round(stability), 0.0001, 36500),
      _clamp(_round(stabilityFast), 0.0001, 36500),
      _clamp(_round(difficulty), 1, 10),
    );
  }

  double _initialDifficulty(Rating rating) =>
      _weights[4] - math.exp(_weights[5] * (rating.value - 1)) + 1;

  double _nextStability(
    double stability,
    double difficulty,
    double retrievability,
    Rating rating,
    int start,
  ) {
    final fail =
        _weights[start + 3] *
        (math.pow(stability + 1, _weights[start + 4]) - 1) *
        math.exp((1 - retrievability) * _weights[start + 5]);
    final postLapse = math.min(stability, fail);
    if (rating == Rating.again) return postLapse;
    final hardPenalty = rating == Rating.hard ? _weights[start + 6] : 1.0;
    final easyBonus = rating == Rating.easy ? _weights[start + 7] : 1.0;
    final increase =
        math.exp(_weights[start] - 1.5) *
            (11 - difficulty) *
            math.pow(stability, -_weights[start + 1]) *
            (math.exp((1 - retrievability) * _weights[start + 2]) - 1) *
            hardPenalty *
            easyBonus +
        1;
    return math.max(postLapse, stability * increase);
  }

  _FastParams _prepareFast(double stabilityFast) {
    final decay = -_clamp(
      _weights[23] * math.pow(stabilityFast, _weights[33] - 0.3),
      0.01,
      0.95,
    );
    return _FastParams(
      decay,
      (math.exp(math.min(math.log(_weights[25]) / decay, 60)) - 1) /
          stabilityFast,
    );
  }

  double _fastComponent(double elapsedDays, _FastParams params) {
    final base = 1 + params.scale * math.max(elapsedDays, 0.0);
    return math.pow(base, params.decay).toDouble();
  }

  _CurveParams _prepareCurve(_Memory memory) {
    final s = _clamp(memory.stability, 0.0001, 36500);
    final sFast = _clamp(memory.stabilityFast, 0.0001, 36500);
    final d = _clamp(memory.difficulty, 1, 10);
    final decay = -_clamp(_weights[24], 0.01, 0.95);
    return _CurveParams(
      _prepareFast(sFast),
      decay,
      (math.pow(_weights[26], 1 / decay) - 1) *
          math.exp((d - 5) * (_weights[32] - 0.3)) /
          s,
      _weights[27] * math.pow(sFast, -_weights[29]),
      _weights[28] *
          math.pow(s, _weights[30]) *
          math.exp((d - 5) * (_weights[31] - 0.5)),
    );
  }

  _CurveValue _computeCurve(double elapsedDays, _CurveParams params) {
    final days = math.max(elapsedDays, 0.0);
    final fastBase = 1 + params.fast.scale * days;
    final fastRecall = math.pow(fastBase, params.fast.decay);
    final fastDerivative =
        params.fast.decay *
        math.pow(fastBase, params.fast.decay - 1) *
        params.fast.scale;
    final slowBase = 1 + params.scale * days;
    final slow = math.pow(slowBase, params.decay);
    final derivative =
        params.decay * math.pow(slowBase, params.decay - 1) * params.scale;
    return _CurveValue(
      (params.weight1 * fastRecall + params.weight2 * slow) /
              params.total *
              0.99998 +
          0.00001,
      (params.weight1 * fastDerivative + params.weight2 * derivative) /
          params.total *
          0.99998,
      fastRecall.toDouble(),
    );
  }

  _CurveValue _curve(double elapsedDays, _Memory memory) =>
      _computeCurve(elapsedDays, _prepareCurve(memory));

  double _nextInterval(_Memory memory, double retention) {
    final target = _clamp(retention, 0.0001, 0.9999);
    if (target >= 0.9999) return 0;
    final s = _clamp(memory.stability, 0.0001, 36500);
    final sFast = _clamp(memory.stabilityFast, 0.0001, 36500);
    final maxStability = math.max(s, sFast);
    final params = _prepareCurve(memory);
    var logT = math.log(maxStability);
    for (var index = 0; index < 7; index++) {
      logT = _clamp(logT, _logMinTime, math.log(36500));
      final time = _clamp(math.exp(logT), _minTime, 36500);
      final curve = _computeCurve(time, params);
      logT -= _clamp(
        (curve.retrievability - target) /
            math.min(curve.derivative * time, -1e-12),
        -4,
        4,
      );
      if (!logT.isFinite) break;
    }
    final interval = _clamp(math.exp(logT), 0, 36500);
    if ((_computeCurve(interval, params).retrievability - target).abs() <=
        0.001) {
      return interval;
    }
    var low = 0.0;
    var high = math.min(math.max(maxStability, 1.0), 36500.0);
    while (_computeCurve(high, params).retrievability > target &&
        high < 36500) {
      high = math.min(high * 2, 36500);
    }
    for (var index = 0; index < 50; index++) {
      final middle = (low + high) / 2;
      if (_computeCurve(middle, params).retrievability > target) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return (low + high) / 2;
  }
}
