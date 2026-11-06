import 'package:unorm_dart/unorm_dart.dart' as unorm;

import '../../mnemosyne_backend.dart';

/// The markdown asked for; a reversed card's second direction swaps the sides.
String reviewQuestion(CardView card, {required bool revealed}) =>
    switch (card.kind) {
      CardKind.cloze => renderCloze(card.front, card.clozeIndex, revealed),
      CardKind.reversed when card.clozeIndex == -1 => card.back,
      _ => card.front,
    };

String reviewAnswer(CardView card) =>
    card.kind == CardKind.reversed && card.clozeIndex == -1
    ? card.front
    : card.back;

final _inlineFormatting = RegExp(
  r'</?(?:u|mark)>|<span data-color="\w+">|</span>',
);

/// Cards from the desktop may hold inline HTML for underline, highlight and
/// color. It has no rendering here yet, so only its text is shown.
String withoutInlineFormatting(String markdown) =>
    markdown.replaceAll(_inlineFormatting, '');

/// Whether [typed] matches the answer or one of its `|`-separated alternatives,
/// under the same rules as the desktop app.
bool isCorrectAnswer(CardView card, String typed) {
  String normalize(String value) {
    var result = unorm.nfkc(value);
    if (card.ignoreWhitespace) {
      result = result.trim().replaceAll(RegExp(r'\s+'), ' ');
    }
    return card.caseSensitive ? result : result.toLowerCase();
  }

  final actual = normalize(typed);
  return card.back
      .split('|')
      .any((alternative) => normalize(alternative) == actual);
}

/// A short German label for how far away the next review is.
String formatInterval(double days) {
  final minutes = (days * 1440).round();
  if (minutes < 60) return '${minutes < 1 ? 1 : minutes} Min.';
  if (days < 1) return '${(minutes / 60).round()} Std.';
  if (days < 30) {
    final rounded = days.round();
    return rounded == 1 ? '1 Tag' : '$rounded Tage';
  }
  String decimal(double value) =>
      value.toStringAsFixed(1).replaceFirst('.', ',');
  if (days < 365) return '${decimal(days / 30.44)} Monate';
  return '${decimal(days / 365.25)} Jahre';
}
