import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';

void main() {
  test('content key persists and encrypted envelope round-trips', () async {
    final storage = MemorySecureStore();
    final cipher = ContentCipher(storage);
    final key = await cipher.initialize();
    final secondCipher = ContentCipher(storage);
    final input = await secondCipher.encrypt(
      entityType: 'note',
      entityId: 'note-1',
      payload: {'front': 'Private learning content'},
    );

    expect(input.algorithm, 'XChaCha20-Poly1305');
    expect(input.nonce, isNot(contains('=')));
    expect(input.ciphertext, isNot(contains('Private')));
    expect(await secondCipher.initialize(), key);

    final change = SyncChange.fromJson({
      ...input.toJson(),
      'version': 1,
      'sequence': 2,
      'updatedAt': 3,
    });
    final plaintext = await secondCipher.decrypt(change);

    expect(plaintext['front'], 'Private learning content');
  });

  test('metadata and ciphertext authentication reject tampering', () async {
    final cipher = ContentCipher(MemorySecureStore());
    await cipher.initialize();
    final input = await cipher.encrypt(
      entityType: 'deck',
      entityId: 'deck-1',
      payload: {'name': 'Deck'},
    );
    final change = SyncChange.fromJson({
      ...input.toJson(),
      'version': 1,
      'sequence': 1,
      'updatedAt': 1,
      'deleted': true,
    });

    expect(() => cipher.decrypt(change), throwsA(isA<EncryptionException>()));
  });

  test('invalid content key is rejected', () async {
    final cipher = ContentCipher(MemorySecureStore());

    expect(
      () => cipher.initialize(key: 'too-short'),
      throwsA(isA<EncryptionException>()),
    );
  });
}
