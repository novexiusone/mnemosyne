import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('learning data and pending outbox survive a database restart', () async {
    final directory = await Directory.systemTemp.createTemp(
      'mnemosyne-persistence',
    );
    final path = '${directory.path}/mnemosyne.db';
    var id = 0;
    final first = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
      clock: () => 1700000000000,
      idGenerator: () => 'id-${++id}',
    );
    await LocalStore(first).createDeck(const DeckInput(name: 'Persistent'));
    await first.close();

    final reopened = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
      clock: () => 1700000000000,
      idGenerator: () => 'id-${++id}',
    );
    addTearDown(() async {
      await reopened.close();
      await directory.delete(recursive: true);
    });

    expect((await LocalStore(reopened).listDecks()).single.name, 'Persistent');
    expect(await reopened.db.query('sync_outbox'), hasLength(1));
  });
}
