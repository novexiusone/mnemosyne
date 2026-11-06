import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/src/auth/auth_client.dart';
import 'package:mnemosyne_mobile/src/auth/models.dart';
import 'package:mnemosyne_mobile/src/auth/secure_store.dart';

Session session({
  String access = 'access',
  String refresh = 'refresh',
  int expires = 1000,
}) {
  return Session.fromJson({
    'user': {
      'id': 'user',
      'email': 'person@example.com',
      'emailVerified': true,
    },
    'device': {
      'id': 'device',
      'name': 'Pixel',
      'createdAt': 1,
      'lastUsedAt': 1,
      'isCurrent': true,
    },
    'accessToken': access,
    'accessTokenExpiresAt': expires,
    'refreshToken': refresh,
  });
}

void main() {
  test(
    'registration returns verification message without creating a session',
    () async {
      final storage = MemorySecureStore();
      final client = AuthClient(
        baseUri: Uri.parse('http://localhost:3000'),
        secureStore: storage,
        clock: () => 0,
        httpClient: MockClient((request) async {
          expect(request.url.path, '/v1/auth/register');
          expect(jsonDecode(request.body)['deviceName'], 'Pixel');
          return http.Response(
            jsonEncode({'message': 'Check your email'}),
            202,
          );
        }),
      );

      final result = await client.register(
        email: 'Person@Example.com',
        password: 'long-enough-password',
        deviceName: 'Pixel',
      );

      expect(result.message, 'Check your email');
      expect(result.session, isNull);
      expect(await client.currentSession(), isNull);
    },
  );

  test(
    'expired access token rotates once and protected calls reuse new session',
    () async {
      final storage = MemorySecureStore();
      final client = AuthClient(
        baseUri: Uri.parse('http://localhost:3000'),
        secureStore: storage,
        clock: () => 2000,
        httpClient: MockClient((request) async {
          if (request.url.path == '/v1/auth/refresh') {
            expect(jsonDecode(request.body)['refreshToken'], 'refresh');
            return http.Response(
              jsonEncode(
                session(
                  access: 'new-access',
                  refresh: 'new-refresh',
                  expires: 100000,
                ).toJson(),
              ),
              200,
            );
          }
          expect(request.url.path, '/v1/devices');
          expect(request.headers['authorization'], 'Bearer new-access');
          return http.Response(jsonEncode({'devices': []}), 200);
        }),
      );
      await client.saveSession(session());
      var refreshCalls = 0;
      final countingClient = AuthClient(
        baseUri: Uri.parse('http://localhost:3000'),
        secureStore: storage,
        clock: () => 2000,
        httpClient: MockClient((request) async {
          if (request.url.path == '/v1/auth/refresh') {
            refreshCalls++;
            return http.Response(
              jsonEncode(
                session(
                  access: 'new-access',
                  refresh: 'new-refresh',
                  expires: 100000,
                ).toJson(),
              ),
              200,
            );
          }
          expect(request.headers['authorization'], 'Bearer new-access');
          return http.Response(jsonEncode({'devices': []}), 200);
        }),
      );

      expect(await countingClient.listDevices(), isEmpty);
      expect(await countingClient.listDevices(), isEmpty);
      expect(refreshCalls, 1);
      expect((await storage.read('session'))!.contains('new-refresh'), isTrue);
      client.close();
    },
  );

  test('password reset confirmation returns the server warning', () async {
    final client = AuthClient(
      baseUri: Uri.parse('http://localhost:3000'),
      secureStore: MemorySecureStore(),
      httpClient: MockClient((request) async {
        expect(request.url.path, '/v1/auth/password-reset/confirm');
        return http.Response(
          jsonEncode({'message': 'Password changed; content key is separate'}),
          200,
        );
      }),
    );

    final message = await client.confirmPasswordReset(
      token: 'token',
      newPassword: 'new-long-password',
    );

    expect(message, contains('content key'));
  });
}
