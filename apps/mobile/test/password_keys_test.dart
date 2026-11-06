import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';

import 'auth_test.dart' show session;

/// Produced by the desktop app (`sync::password_keys`, `ContentKey::wrap`) for
/// `Person@Example.com` and `correct-horse-42`.
const _authKey = 'dPUCwV1RQvDQwxlo9XVrk50WQvFVq88xKVb5dRq_huA';
const _wrappingKey = [
  195, 175, 122, 58, 49, 228, 246, 18, 8, 174, 10, 6, 160, 125, 128, 189, //
  200, 31, 45, 89, 7, 251, 87, 38, 76, 126, 41, 97, 235, 205, 216, 22,
];
const _contentKey = 'wTvcy1EnNRTvTPsUAIqBF_VmJQJas07pGLU329VNymM';
const _wrappedByDesktop =
    'KGvqlt5-n5tVqzOuONRUahlV67kJT5bFHStqn07SPv3jNzrtsZI8WGdPm8bu8XOVtxqZN7wO'
    'CW1HDrp2x5606fOHOAx93pq-';

/// The server's view of an account during key setup.
final class _Account {
  _Account({this.wrapped, this.record});

  String? wrapped;
  SyncChangeInput? record;

  http.Client client() => MockClient((request) async {
    if (request.url.path.endsWith('/account/content-key')) {
      if (request.method == 'GET') {
        return http.Response(jsonEncode({'wrappedContentKey': wrapped}), 200);
      }
      if (wrapped != null) {
        return http.Response(
          jsonEncode({
            'error': {'code': 'CONTENT_KEY_EXISTS', 'message': 'exists'},
          }),
          409,
        );
      }
      wrapped =
          (jsonDecode(request.body) as Map)['wrappedContentKey'] as String;
      return http.Response('', 204);
    }
    final change = record;
    return http.Response(
      jsonEncode({
        'changes': [
          if (change != null)
            {...change.toJson(), 'version': 1, 'sequence': 1, 'updatedAt': 1},
        ],
        'nextCursor': 'c',
        'hasMore': false,
      }),
      200,
    );
  });
}

Future<ContentCipher> _setUp(
  _Account account, [
  MemorySecureStore? store,
]) async {
  final secrets = store ?? MemorySecureStore();
  final auth = AuthClient(
    baseUri: Uri.parse('http://localhost:3000'),
    secureStore: secrets,
    httpClient: account.client(),
    clock: () => 1700000000000,
  );
  await auth.saveSession(session(expires: 1800000000000));
  final cipher = ContentCipher(secrets);
  await setUpContentKey(auth: auth, cipher: cipher, wrappingKey: _wrappingKey);
  return cipher;
}

void main() {
  test('the password derives the same keys as on the desktop', () async {
    final keys = await derivePasswordKeys(
      email: 'Person@Example.com',
      password: 'correct-horse-42',
    );

    expect(keys.authKey, _authKey);
    expect(keys.wrappingKey, _wrappingKey);
    await expectLater(
      derivePasswordKeys(email: 'a@b.c', password: 'short'),
      throwsA(isA<ValidationException>()),
    );
  });

  test('a key wrapped on the desktop opens on the phone', () async {
    final cipher = await _setUp(_Account(wrapped: _wrappedByDesktop));

    expect(await cipher.initialize(), _contentKey);
  });

  test('a new account creates a key that the next device opens', () async {
    final account = _Account();
    final first = await _setUp(account);

    expect(account.wrapped, isNotNull);
    final second = await _setUp(account);
    expect(await second.initialize(), await first.initialize());
  });

  test('after a password reset a device with the key wraps it again', () async {
    final device = MemorySecureStore();
    final cipher = ContentCipher(device);
    await cipher.initialize();
    final account = _Account(
      record: await cipher.encrypt(
        entityType: 'deck',
        entityId: 'deck',
        payload: {'id': 'deck'},
      ),
    );

    await _setUp(account, device);

    expect(account.wrapped, isNotNull);
  });

  test(
    'data without any key or with a foreign key is reported as lost',
    () async {
      final other = ContentCipher(MemorySecureStore());
      await other.initialize();
      final account = _Account(
        record: await other.encrypt(
          entityType: 'deck',
          entityId: 'deck',
          payload: {'id': 'deck'},
        ),
      );
      final foreign = MemorySecureStore();
      await ContentCipher(foreign).initialize();

      for (final store in [MemorySecureStore(), foreign]) {
        await expectLater(
          _setUp(account, store),
          throwsA(
            isA<EncryptionException>().having(
              (error) => error.code,
              'code',
              'CONTENT_KEY_LOST',
            ),
          ),
        );
      }
      expect(account.wrapped, isNull);
    },
  );
}
