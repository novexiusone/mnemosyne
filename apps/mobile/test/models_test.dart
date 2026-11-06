import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';

void main() {
  test('deck input trims values and applies desktop defaults', () {
    final deck = const DeckInput(name: '  Biology  ').normalized();

    expect(deck.name, 'Biology');
    expect(deck.newCardsPerDay, 20);
    expect(deck.favorite, isFalse);
  });

  test('empty deck name is rejected with a stable error code', () {
    expect(
      () => const DeckInput(name: ' ').normalized(),
      throwsA(
        isA<ValidationException>().having(
          (error) => error.code,
          'code',
          'EMPTY_DECK_NAME',
        ),
      ),
    );
  });

  test('cloze indices are unique, sorted and required', () {
    expect(clozeIndices('{{c2::B}} {{c1::A}} {{c2::B2}}'), [1, 2]);
    expect(
      () => const NoteInput(
        deckId: 'deck',
        kind: CardKind.cloze,
        front: 'No gap',
      ).normalized(),
      throwsA(isA<ValidationException>()),
    );
  });

  test('scheduling JSON preserves the FSRS-7 dual trace', () {
    final state = SchedulingState.initial(123)
        .copyWith(stability: 2.5, stabilityFast: 1.25, difficulty: 4);

    final restored = SchedulingState.fromJson(state.toJson());

    expect(restored.stability, 2.5);
    expect(restored.stabilityFast, 1.25);
    expect(restored.due, 123);
  });
}
