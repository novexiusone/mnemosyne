import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _apiUrl = String.fromEnvironment('MNEMOSYNE_API_URL');

void main() {
  setUpAll(sqfliteFfiInit);

  test('two devices exchange encrypted changes through the real API', () async {
    final directory = await Directory.systemTemp.createTemp(
      'mnemosyne-mobile-e2e',
    );
    final first = await MnemosyneBackend.open(
      apiBaseUri: Uri.parse(_apiUrl),
      databasePath: '${directory.path}/first.db',
      databaseFactory: databaseFactoryFfi,
      secureStore: MemorySecureStore(),
    );
    final second = await MnemosyneBackend.open(
      apiBaseUri: Uri.parse(_apiUrl),
      databasePath: '${directory.path}/second.db',
      databaseFactory: databaseFactoryFfi,
      secureStore: MemorySecureStore(),
    );
    addTearDown(() async {
      await first.close();
      await second.close();
      await directory.delete(recursive: true);
    });
    final email = 'mobile-${DateTime.now().microsecondsSinceEpoch}@example.com';
    const password = 'mobile-e2e-password';
    final registration = await first.auth!.register(
      email: email,
      password: password,
      deviceName: 'First Android',
    );
    expect(registration.session, isNotNull);
    await second.auth!.login(
      email: email,
      password: password,
      deviceName: 'Second Android',
    );
    final key = await first.encryption.initialize();
    await second.encryption.initialize(key: key);
    final deck = await first.local.createDeck(
      const DeckInput(name: 'Encrypted mobile deck'),
    );
    await first.local.createNote(
      NoteInput(
        deckId: deck.id,
        kind: CardKind.basic,
        front: 'Only ciphertext leaves this device',
        back: 'Answer',
      ),
    );

    final pushed = await first.sync!.synchronize();
    final pulled = await second.sync!.synchronize();

    expect(pushed.pushed, 3);
    expect(pulled.pulled, greaterThanOrEqualTo(3));
    expect(
      (await second.local.listDecks()).single.name,
      'Encrypted mobile deck',
    );
    expect(
      (await second.local.listNotes()).single.front,
      'Only ciphertext leaves this device',
    );
    expect(await second.sync!.pendingChanges(), 0);
  }, skip: _apiUrl.isEmpty);
}
