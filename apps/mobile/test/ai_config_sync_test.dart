import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'auth_test.dart' show session;
import 'sync_test.dart' show FakeSyncServer;

/// Encrypted by the desktop app (`sync::crypto`) with this content key.
const _desktopKey = 'wTvcy1EnNRTvTPsUAIqBF_VmJQJas07pGLU329VNymM';
const _desktopChange = SyncChangeInput(
  entityId: 'default',
  entityType: 'ai_config',
  baseVersion: 0,
  nonce: '-OCy0RN6a1goj3LBLgyK8jBtqV_IkF2K',
  ciphertext:
      'KWGmaijTnKxHIonPxQL-7RbVJxxV-Nl4_UgZwY9ZxRTl0tq4ccXUHhwLvMiXaGsBYvwLCVJ4I-'
      '1wOV7Tu8BKe3_NwL73RrQeL2LfXjqRt1gP4NMi6wYACpU1rLxreJz3dtiMbJogbQoyq6iOJWj'
      'teVr8txnQT1ikzhkq7mr3B7OAWMDP3aCGyLJCZCAIa-oZi_4gNg',
  deleted: false,
);

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;
  late MemorySecureStore secrets;
  late FakeSyncServer server;
  late SyncService sync;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    secrets = MemorySecureStore();
    server = FakeSyncServer();
    final cipher = ContentCipher(secrets);
    await cipher.initialize(key: _desktopKey);
    final auth = AuthClient(
      baseUri: Uri.parse('http://localhost:3000'),
      secureStore: secrets,
      httpClient: MockClient(server.handle),
      clock: () => 1700000000000,
    );
    await auth.saveSession(session(expires: 1800000000000));
    sync = SyncService(
      database: database,
      auth: auth,
      cipher: cipher,
      aiConfig: AiConfigStore(secrets),
    );
  });

  tearDown(() => database.close());

  test(
    'the AI configuration from the desktop lands in secure storage',
    () async {
      server.insert(_desktopChange, 1, 1);

      await sync.pullRemote();

      final config = (await AiConfigStore(secrets).read())!;
      expect(config.baseUrl, 'https://api.example.com/v1');
      expect(config.model, 'gpt-5');
      expect(config.prompt, 'Kurz');
      expect(config.apiKey, 'sk-test');
      final stored =
          jsonEncode(await database.db.query('sync_outbox')) +
          jsonEncode(await database.db.query('sync_entities'));
      expect(stored, isNot(contains('sk-test')));
    },
  );

  test('deleted records reach the server without their content', () async {
    final store = LocalStore(database);
    final deck = await store.createDeck(const DeckInput(name: 'Geheim'));
    await sync.pushPending();
    await store.deleteDeck(deck.id);

    final outbox = await database.db.query('sync_outbox');

    expect(outbox.single['deleted'], 1);
    expect(jsonDecode(outbox.single['payload_json']! as String), {
      'id': deck.id,
    });
  });
}
