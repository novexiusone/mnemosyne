import '../../mnemosyne_backend.dart';

/// How the app runs: against a sync server, or offline on this device only.
final class Connection {
  const Connection.server(Uri this.server);
  const Connection.offline() : server = null;

  final Uri? server;

  bool get isOffline => server == null;
}

/// Remembers the connection choice across launches. The last server is kept
/// after signing out so the login form can offer it again.
final class ConnectionStore {
  const ConnectionStore(this._secrets);

  static const _modeKey = 'connection_mode';
  static const _serverKey = 'connection_server';

  final SecureStore _secrets;

  /// Null until the user has signed in or chosen offline mode.
  Future<Connection?> read() async {
    final server = await lastServer();
    return switch (await _secrets.read(_modeKey)) {
      'offline' => const Connection.offline(),
      'server' when server != null => Connection.server(server),
      _ => null,
    };
  }

  Future<Uri?> lastServer() async {
    final value = await _secrets.read(_serverKey);
    return value == null ? null : Uri.tryParse(value);
  }

  Future<void> save(Connection connection) async {
    if (connection.server case final server?) {
      await _secrets.write(_serverKey, '$server');
    }
    await _secrets.write(_modeKey, connection.isOffline ? 'offline' : 'server');
  }

  Future<void> clear() => _secrets.delete(_modeKey);
}
