import 'package:flutter/foundation.dart';

import '../../mnemosyne_backend.dart';
import 'review_text.dart';

/// One sitting of reviews: the queue, what is revealed and how it went. A
/// rating is saved by the store before the next card appears.
class ReviewSession extends ChangeNotifier {
  ReviewSession(this._store, {this.deckId});

  final LocalStore _store;
  final String? deckId;
  final _shown = Stopwatch();

  List<CardView> _queue = const [];
  final Map<Rating, int> _results = {};
  List<SchedulingState> _previews = const [];
  var _total = 0;
  var _loading = true;
  var _revealed = false;
  var _busy = false;
  bool? _typedCorrectly;
  Object? _error;

  List<CardView> get queue => _queue;
  CardView? get current => _queue.firstOrNull;
  Map<Rating, int> get results => _results;
  int get reviewed => _results.values.fold(0, (sum, count) => sum + count);
  int get total => _total < reviewed ? reviewed : _total;
  bool get loading => _loading;
  bool get revealed => _revealed;
  bool get busy => _busy;
  bool? get typedCorrectly => _typedCorrectly;
  Object? get error => _error;

  /// What each rating would schedule for the current card.
  double? intervalFor(Rating rating) => _previews.isEmpty
      ? null
      : _previews[Rating.values.indexOf(rating)].scheduledDays;

  /// Loads the queue; finished sessions use it to look for newly due cards.
  Future<void> load() async {
    _loading = true;
    notifyListeners();
    await _guarded(() async {
      final cards = await _store.reviewQueue(deckId: deckId);
      _queue = cards;
      _total = reviewed + cards.length;
      await _prepareCurrent();
    });
    _loading = false;
    notifyListeners();
  }

  void reveal({String typed = ''}) {
    final card = current;
    if (card == null) return;
    if (card.kind == CardKind.typein) {
      _typedCorrectly = isCorrectAnswer(card, typed);
    }
    _revealed = true;
    notifyListeners();
  }

  /// Moves on from the current card, whether or not its answer was shown.
  Future<void> skipAsAgain() => _submit(Rating.again);

  Future<void> rate(Rating rating) async {
    if (_revealed) await _submit(rating);
  }

  Future<void> _submit(Rating rating) async {
    final card = current;
    if (card == null || _busy) return;
    _busy = true;
    notifyListeners();
    await _guarded(() async {
      try {
        final updated = await _store.reviewCard(
          card.id,
          rating,
          reviewDurationMs: _shown.elapsedMilliseconds,
        );
        _results[rating] = (_results[rating] ?? 0) + 1;
        final immediatelyDue = updated.scheduling.scheduledDays <= 1 / 86400;
        _queue = [..._queue.skip(1), if (immediatelyDue) updated];
        if (immediatelyDue) _total++;
      } on ConcurrentReviewException {
        // A sync changed this card meanwhile; continue from what is stored now.
        _queue = await _store.reviewQueue(deckId: deckId);
        _total = reviewed + _queue.length;
      }
      if (_queue.isEmpty) {
        // Cards that came back from a learning step may be due by now.
        _queue = await _store.reviewQueue(deckId: deckId);
        _total = reviewed + _queue.length;
      }
      await _prepareCurrent();
    });
    _busy = false;
    notifyListeners();
  }

  Future<void> _prepareCurrent() async {
    _revealed = false;
    _typedCorrectly = null;
    _previews = const [];
    final card = current;
    if (card == null) return;
    _previews = await _store.previewReviews(card.id);
    _shown
      ..reset()
      ..start();
  }

  Future<void> _guarded(Future<void> Function() action) async {
    _error = null;
    try {
      await action();
    } on BackendException catch (error) {
      _error = error;
    }
  }
}
