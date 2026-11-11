import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/app/theme.dart';
import 'package:mnemosyne_mobile/features/sync/conflicts_screen.dart';
import 'package:mnemosyne_mobile/features/sync/sync_controller.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'auth_test.dart' show session;

void main() {
  setUpAll(sqfliteFfiInit);

  /// The database runs on real async, which the widget clock does not advance;
  /// the loading spinner never settles, so this waits for [target] instead.
  Future<void> waitFor(WidgetTester tester, Finder target) async {
    for (var i = 0; i < 50 && target.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  /// A store whose only deck collided with a server version on its first push.
  Future<(LocalStore, SyncController)> conflicted() async {
    final database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final store = LocalStore(database);
    final secrets = MemorySecureStore();
    final cipher = ContentCipher(secrets);
    await cipher.initialize();
    final deck = await store.createDeck(const DeckInput(name: 'Local'));
    final remote = await cipher.encrypt(
      entityType: 'deck',
      entityId: deck.id,
      payload: Deck(
        id: deck.id,
        name: 'Remote',
        description: '',
        favorite: false,
        newCardsPerDay: 20,
        createdAt: deck.createdAt,
        updatedAt: deck.updatedAt,
      ).toJson(),
    );
    final auth = AuthClient(
      baseUri: Uri.parse('http://localhost:3000'),
      secureStore: secrets,
      httpClient: MockClient((request) async {
        if (request.url.path != '/v1/sync/push') {
          return http.Response(
            '{"changes":[],"nextCursor":"0","hasMore":false}',
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'results': [
              {
                'entityId': deck.id,
                'entityType': 'deck',
                'status': 'conflict',
                'change': null,
                'current': {
                  ...remote.toJson(),
                  'version': 1,
                  'sequence': 1,
                  'updatedAt': 1,
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    await auth.saveSession(session(expires: 4000000000000));
    final controller = SyncController(
      SyncService(
        database: database,
        auth: auth,
        cipher: cipher,
        aiConfig: AiConfigStore(secrets),
      ),
    );
    await controller.synchronize();
    return (store, controller);
  }

  testWidgets('a resolved conflict leaves the list', (tester) async {
    final (store, controller) = (await tester.runAsync(conflicted))!;
    addTearDown(() => tester.runAsync(store.close));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: ConflictsScreen(controller: controller),
      ),
    );
    await waitFor(tester, find.text('Server-Version'));
    expect(find.text('Server-Version'), findsOneWidget);

    await tester.tap(find.text('Server-Version'));
    await waitFor(tester, find.text('Keine Konflikte mehr.'));

    expect(find.text('Server-Version'), findsNothing);
    expect(find.text('Keine Konflikte mehr.'), findsOneWidget);
  });
}
