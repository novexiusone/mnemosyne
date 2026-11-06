import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../mnemosyne_backend.dart';

/// Holds the saved settings app-wide, so a change such as the color scheme
/// applies at once everywhere.
class SettingsController extends ChangeNotifier {
  SettingsController(this._store, this._settings) {
    appLanguage.value = _settings.language;
  }

  final LocalStore _store;
  Settings _settings;

  Settings get settings => _settings;

  ThemeMode get themeMode => switch (_settings.theme) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  void _apply(Settings settings) {
    _settings = settings;
    appLanguage.value = settings.language;
    notifyListeners();
  }

  /// Applies [next] immediately and reverts it if saving fails.
  Future<void> update(Settings next) async {
    final previous = _settings;
    _apply(next);
    try {
      _settings = await _store.updateSettings(next);
    } catch (_) {
      _apply(previous);
      rethrow;
    } finally {
      notifyListeners();
    }
  }
}
