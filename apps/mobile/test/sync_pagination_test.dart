import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'auth_test.dart' show session;

void main() {
  setUpAll(sqfliteFfiInit);

  test('pull rejects hasMore responses without cursor progress', () async {
    final database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final secrets = MemorySecureStore();
    final cipher = ContentCipher(secrets);
    await cipher.initialize();
    final auth = AuthClient(
      baseUri: Uri.parse('http://localhost:3000'),
      secureStore: secrets,
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({'changes': [], 'nextCursor': '0', 'hasMore': true}),
          200,
        ),
      ),
    );
    await auth.saveSession(session(expires: 1800000000000));
    final sync = SyncService(
      database: database,
      auth: auth,
      cipher: cipher,
      aiConfig: AiConfigStore(MemorySecureStore()),
    );

    await expectLater(
      sync.pullRemote().timeout(const Duration(milliseconds: 200)),
      throwsA(isA<ApiException>()),
    );
    await database.close();
  });
}
