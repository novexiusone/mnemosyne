import 'package:flutter/material.dart';

import '../../mnemosyne_backend.dart';

/// Holds the saved settings app-wide, so a change such as the color scheme
/// applies at once everywhere.
class SettingsController extends ChangeNotifier {
  SettingsController(this._store, this._settings);

  final LocalStore _store;
  Settings _settings;

  Settings get settings => _settings;

  ThemeMode get themeMode => switch (_settings.theme) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  /// Applies [next] immediately and reverts it if saving fails.
  Future<void> update(Settings next) async {
    final previous = _settings;
    _settings = next;
    notifyListeners();
    try {
      _settings = await _store.updateSettings(next);
    } catch (_) {
      _settings = previous;
      rethrow;
    } finally {
      notifyListeners();
    }
  }
}
