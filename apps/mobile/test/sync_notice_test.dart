import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/app/theme.dart';
import 'package:mnemosyne_mobile/features/sync/sync_controller.dart';
import 'package:mnemosyne_mobile/features/sync/sync_status_card.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'auth_test.dart' show session;

const _title = 'Synchronisierung fehlgeschlagen';

void main() {
  setUpAll(sqfliteFfiInit);

  late LocalStore store;
  late SyncController controller;
  var reachable = false;

  Future<void> build() async {
    reachable = false;
    final database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    store = LocalStore(database);
    final secrets = MemorySecureStore();
    final cipher = ContentCipher(secrets);
    await cipher.initialize();
    final auth = AuthClient(
      baseUri: Uri.parse('http://localhost:3000'),
      secureStore: secrets,
      httpClient: MockClient((request) async {
        if (!reachable) throw http.ClientException('Connection refused');
        return http.Response(
          '{"changes":[],"nextCursor":0,"hasMore":false}',
          200,
        );
      }),
    );
    await auth.saveSession(session(expires: 4000000000000));
    controller = SyncController(
      SyncService(
        database: database,
        auth: auth,
        cipher: cipher,
        aiConfig: AiConfigStore(secrets),
      ),
    );
  }

  Widget notice() => MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Scaffold(body: SyncNotice(controller: controller)),
  );

  testWidgets('a failed sync can be dismissed and stays dismissed on retries', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await build();
      await controller.synchronize();
    });
    addTearDown(() => tester.runAsync(store.close));
    await tester.pumpWidget(notice());
    expect(find.text(_title), findsOneWidget);

    await tester.tap(find.byTooltip('Ausblenden'));
    await tester.pump();
    expect(find.text(_title), findsNothing);
    expect(controller.phase, SyncPhase.failed);

    await tester.runAsync(controller.synchronize);
    await tester.pump();
    expect(controller.phase, SyncPhase.failed);
    expect(find.text(_title), findsNothing);
  });
}
