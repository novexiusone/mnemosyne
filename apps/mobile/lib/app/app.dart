import 'dart:ui';

import 'package:flutter/material.dart';

import '../features/account/account_service.dart';
import '../features/account/auth_screen.dart';
import '../features/account/connection_store.dart';
import '../features/settings/settings_controller.dart';
import '../features/sync/sync_controller.dart';
import '../mnemosyne_backend.dart';
import 'shell.dart';
import 'i18n.dart';
import 'theme.dart';

/// An open backend together with who is signed in; [email] is null offline.
final class _OpenSession {
  const _OpenSession(this.backend, this.settings, this.email, this.sync);

  final MnemosyneBackend backend;
  final SettingsController settings;
  final String? email;
  final SyncController? sync;
}

/// Decides between the login screen and the app: a remembered connection
/// opens directly, otherwise the user signs in, registers or goes offline.
class MnemosyneApp extends StatefulWidget {
  const MnemosyneApp({super.key, required this.secrets});

  final SecureStore secrets;

  @override
  State<MnemosyneApp> createState() => _MnemosyneAppState();
}

class _MnemosyneAppState extends State<MnemosyneApp> {
  late final _connections = ConnectionStore(widget.secrets);
  late final _accounts = AccountService(widget.secrets);
  _OpenSession? _session;
  Uri? _lastServer;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    // Until a language is saved, the device decides.
    final device = PlatformDispatcher.instance.locale.languageCode;
    appLanguage.value = device == 'de' ? 'de' : 'en';
    _restore();
  }

  Future<void> _restore() async {
    final connection = await _connections.read();
    _lastServer = await _connections.lastServer();
    if (connection != null) await _open(connection);
    if (mounted) setState(() => _ready = true);
  }

  /// Opens the backend for [connection]; a server connection whose session
  /// or content key is gone falls back to the login screen.
  Future<void> _open(Connection connection) async {
    final backend = await MnemosyneBackend.open(
      apiBaseUri: connection.server,
      secureStore: widget.secrets,
    );
    String? email;
    try {
      email = (await backend.auth?.currentSession())?.user.email;
    } on BackendException {
      email = null;
    }
    if (!connection.isOffline &&
        (email == null || !await backend.encryption.hasKey())) {
      await backend.close();
      await _connections.clear();
      return;
    }
    var stored = await backend.local.getSettings();
    if (!await backend.local.hasLanguageSetting()) {
      stored = await backend.local.updateSettings(
        stored.copyWith(language: appLanguage.value),
      );
    }
    final settings = SettingsController(backend.local, stored);
    final sync = switch (backend.sync) {
      final service? => SyncController(service),
      null => null,
    };
    if (mounted) {
      setState(() => _session = _OpenSession(backend, settings, email, sync));
    }
    await sync?.synchronize();
  }

  Future<void> _connect(Connection connection) async {
    await _connections.save(connection);
    await _open(connection);
  }

  Future<void> _leave() async {
    final session = _session;
    if (session == null) return;
    try {
      await session.backend.auth?.logout();
    } on Object {
      // The session is removed locally even when the server is unreachable.
    }
    await _connections.clear();
    await session.backend.aiConfig.clear();
    await session.backend.encryption.forget();
    _lastServer = await _connections.lastServer();
    setState(() => _session = null);
    session.settings.dispose();
    session.sync?.dispose();
    await session.backend.close();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session == null) {
      return MaterialApp(
        title: 'Mnemosyne',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: _ready
            ? AuthScreen(
                service: _accounts,
                initialServer: _lastServer,
                onConnected: (server) => _connect(Connection.server(server)),
                onOffline: () => _connect(const Connection.offline()),
              )
            : const Scaffold(body: SizedBox.shrink()),
      );
    }
    return ListenableBuilder(
      listenable: session.settings,
      builder: (context, _) => MaterialApp(
        title: 'Mnemosyne',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: session.settings.themeMode,
        // A new language has to reach screens that keep their built text.
        home: AppShell(
          key: ValueKey(session.settings.settings.language),
          backend: session.backend,
          settings: session.settings,
          accountEmail: session.email,
          onLeaveAccount: _leave,
          sync: session.sync,
        ),
      ),
    );
  }
}
