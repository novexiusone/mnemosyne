import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'auth_test.dart' show session;
import 'sync_test.dart' show FakeSyncServer;

void main() {
  setUpAll(sqfliteFfiInit);

  test('batch limit assigns only the selected outbox rows', () async {
    var id = 0;
    final database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
      clock: () => 1700000000000,
      idGenerator: () => 'id-${++id}',
    );
    final store = LocalStore(database);
    final server = FakeSyncServer();
    final secrets = MemorySecureStore();
    final cipher = ContentCipher(secrets);
    await cipher.initialize();
    final auth = AuthClient(
      baseUri: Uri.parse('http://localhost:3000'),
      secureStore: secrets,
      httpClient: MockClient(server.handle),
      clock: () => 1700000000000,
    );
    await auth.saveSession(session(expires: 1800000000000));
    final sync = SyncService(
      database: database,
      auth: auth,
      cipher: cipher,
      aiConfig: AiConfigStore(secrets),
      batchLimit: 1,
    );
    await store.createDeck(const DeckInput(name: 'One'));
    await store.createDeck(const DeckInput(name: 'Two'));

    final result = await sync.pushPending();

    expect(result.pushed, 2);
    expect(server.bodies, hasLength(2));
    expect(await sync.pendingChanges(), 0);
    await store.close();
  });
}
