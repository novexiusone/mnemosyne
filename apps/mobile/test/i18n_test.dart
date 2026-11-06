import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/app/i18n.dart';
import 'package:mnemosyne_mobile/app/i18n_en.dart';
import 'package:mnemosyne_mobile/features/review/review_text.dart';

void main() {
  tearDown(() => appLanguage.value = 'de');

  test('German is the key and needs no dictionary', () {
    expect(tr('Karte speichern'), 'Karte speichern');
    expect(
      tr('{count} Karten', {'count': 3}),
      '{count} Karten'.replaceAll('{count}', '3'),
    );
  });

  test('English translates and fills placeholders', () {
    appLanguage.value = 'en';

    expect(tr('Karte speichern'), 'Save card');
    expect(tr('{count} Karten speichern', {'count': 3}), 'Save 3 cards');
    expect(formatInterval(2), '2 days');
  });

  test('every placeholder survives into English', () {
    final placeholder = RegExp(r'\{\w+\}');
    for (final MapEntry(key: german, value: english) in enTexts.entries) {
      Set<String> names(String text) =>
          placeholder.allMatches(text).map((match) => match.group(0)!).toSet();
      expect(names(english), names(german), reason: german);
    }
  });
}
