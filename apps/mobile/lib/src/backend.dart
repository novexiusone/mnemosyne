import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import 'auth/auth_client.dart';
import 'auth/secure_store.dart';
import 'database/app_database.dart';
import 'database/local_store.dart';
import 'sync/ai_config_store.dart';
import 'sync/crypto.dart';
import 'sync/sync_service.dart';

final class MnemosyneBackend {
  MnemosyneBackend._({
    required this.local,
    required this.encryption,
    required this.aiConfig,
    this.auth,
    this.sync,
  });

  final LocalStore local;
  final ContentCipher encryption;

  /// AI settings synced from the user's other devices.
  final AiConfigStore aiConfig;
  final AuthClient? auth;
  final SyncService? sync;

  static Future<MnemosyneBackend> open({
    Uri? apiBaseUri,
    String databasePath = 'mnemosyne.db',
    DatabaseFactory? databaseFactory,
    SecureStore? secureStore,
    http.Client? httpClient,
    AuthClock? clock,
    IdGenerator? idGenerator,
  }) async {
    final database = await AppDatabase.open(
      path: databasePath,
      factory: databaseFactory,
      clock: clock,
      idGenerator: idGenerator,
    );
    final secrets = secureStore ?? const FlutterSecureStore();
    final encryption = ContentCipher(secrets);
    final aiConfig = AiConfigStore(secrets);
    if (apiBaseUri == null) {
      return MnemosyneBackend._(
        local: LocalStore(database),
        encryption: encryption,
        aiConfig: aiConfig,
      );
    }
    final auth = AuthClient(
      baseUri: apiBaseUri,
      secureStore: secrets,
      httpClient: httpClient,
      clock: clock,
    );
    return MnemosyneBackend._(
      local: LocalStore(database),
      encryption: encryption,
      aiConfig: aiConfig,
      auth: auth,
      sync: SyncService(
        database: database,
        auth: auth,
        cipher: encryption,
        aiConfig: aiConfig,
      ),
    );
  }

  Future<void> close() async {
    auth?.close();
    await local.close();
  }
}
