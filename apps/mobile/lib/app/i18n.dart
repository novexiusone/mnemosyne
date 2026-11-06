import 'package:flutter/foundation.dart';

import 'i18n_en.dart';

/// The language the app shows, `de` or `en`. German text is the key, like on
/// the desktop app, so a missing translation still reads as German.
final appLanguage = ValueNotifier('de');

/// Translates [german], filling `{placeholder}`s from [values].
String tr(String german, [Map<String, Object> values = const {}]) {
  var text = appLanguage.value == 'en' ? (enTexts[german] ?? german) : german;
  for (final MapEntry(:key, :value) in values.entries) {
    text = text.replaceAll('{$key}', '$value');
  }
  return text;
}
