import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/app/theme.dart';
import 'package:mnemosyne_mobile/features/account/account_service.dart';
import 'package:mnemosyne_mobile/features/account/auth_screen.dart';
import 'package:mnemosyne_mobile/features/account/connection_store.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';

final _session = {
  'user': {'id': 'user', 'email': 'person@example.com', 'emailVerified': true},
  'device': {
    'id': 'device',
    'name': 'Mnemosyne Android',
    'createdAt': 1,
    'lastUsedAt': 1,
    'isCurrent': true,
  },
  'accessToken': 'access',
  'accessTokenExpiresAt': 4102444800000,
  'refreshToken': 'refresh',
};

AccountService _service(
  MemorySecureStore secrets,
  Future<http.Response> Function(http.Request request) handler,
) => AccountService(
  secrets,
  () => MockClient(_withEmptyAccount(handler)),
  _fakeKeys,
);

/// Argon2id would keep real isolates running under the widget test clock.
Future<PasswordKeys> _fakeKeys({
  required String email,
  required String password,
}) async => PasswordKeys(
  authKey: 'derived-from-$password',
  wrappingKey: List.filled(32, 7),
);

/// Answers the content key setup as a new account does: no wrapped key, no data.
Future<http.Response> Function(http.Request) _withEmptyAccount(
  Future<http.Response> Function(http.Request request) handler,
) => (request) async {
  if (request.url.path.endsWith('/account/content-key')) {
    return request.method == 'GET'
        ? http.Response(jsonEncode({'wrappedContentKey': null}), 200)
        : http.Response('', 204);
  }
  if (request.url.path.endsWith('/sync/pull')) {
    return http.Response(
      jsonEncode({'changes': [], 'nextCursor': 'c', 'hasMore': false}),
      200,
    );
  }
  return handler(request);
};

Widget _screen(AccountService service, {ValueChanged<Uri>? onConnected}) =>
    MaterialApp(
      theme: buildTheme(Brightness.light),
      home: AuthScreen(
        service: service,
        onConnected: onConnected ?? (_) {},
        onOffline: () {},
      ),
    );

void main() {
  test('server input becomes an origin, defaulting to HTTPS', () {
    expect(
      parseServerUrl(' sync.example.com/app/ '),
      Uri.parse('https://sync.example.com'),
    );
    expect(
      parseServerUrl('http://localhost:4100'),
      Uri.parse('http://localhost:4100'),
    );
    expect(parseServerUrl('   '), isNull);
  });

  test('private addresses work over HTTP, public ones need HTTPS', () {
    expect(
      parseServerUrl('192.168.88.115:4100'),
      Uri.parse('http://192.168.88.115:4100'),
    );
    for (final host in ['192.168.1.2', '10.0.0.1', '172.16.0.1', 'localhost']) {
      expect(isPrivateNetworkHost(host), isTrue, reason: host);
    }
    for (final host in ['8.8.8.8', '172.32.0.1', 'example.com']) {
      expect(isPrivateNetworkHost(host), isFalse, reason: host);
    }
    AuthClient(
      baseUri: Uri.parse('http://192.168.88.115:4100'),
      secureStore: MemorySecureStore(),
    ).close();
    expect(
      () => AuthClient(
        baseUri: Uri.parse('http://example.com'),
        secureStore: MemorySecureStore(),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('connection choice survives and keeps the last server', () async {
    final store = ConnectionStore(MemorySecureStore());
    expect(await store.read(), isNull);

    await store.save(Connection.server(Uri.parse('https://sync.example.com')));
    expect((await store.read())?.server, Uri.parse('https://sync.example.com'));

    await store.clear();
    expect(await store.read(), isNull);
    expect(await store.lastServer(), Uri.parse('https://sync.example.com'));

    await store.save(const Connection.offline());
    expect((await store.read())?.isOffline, isTrue);
  });

  test('sign-in stores the session where the backend reads it', () async {
    final secrets = MemorySecureStore();
    final service = _service(secrets, (request) async {
      expect(request.url.toString(), 'https://sync.example.com/v1/auth/login');
      return http.Response(jsonEncode(_session), 200);
    });

    await service.signIn(
      server: Uri.parse('https://sync.example.com'),
      email: 'person@example.com',
      password: 'long-enough-password',
    );

    expect(secrets.values['session'], isNotNull);
  });

  test('errors become German sentences', () {
    expect(
      accountErrorMessage(const ApiException('UNAUTHORIZED', 'No', 401)),
      'E-Mail oder Passwort ist falsch.',
    );
    expect(
      accountErrorMessage(
        const ValidationException('INVALID_API_URL', 'HTTPS required'),
      ),
      'Außerhalb deines Netzwerks braucht der Server eine HTTPS-Adresse.',
    );
    expect(
      accountErrorMessage(http.ClientException('offline')),
      'Der Server ist nicht erreichbar.',
    );
  });

  testWidgets('wrong credentials show an error and stay on the form', (
    tester,
  ) async {
    Uri? connected;
    final service = _service(
      MemorySecureStore(),
      (_) async => http.Response(
        jsonEncode({
          'error': {'code': 'UNAUTHORIZED', 'message': 'Invalid credentials.'},
        }),
        401,
      ),
    );
    await tester.pumpWidget(
      _screen(service, onConnected: (server) => connected = server),
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'sync.example.com');
    await tester.enterText(fields.at(1), 'person@example.com');
    await tester.enterText(fields.at(2), 'long-enough-password');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Anmelden'));
    await tester.tap(find.widgetWithText(FilledButton, 'Anmelden'));
    await tester.pumpAndSettle();

    expect(find.text('E-Mail oder Passwort ist falsch.'), findsOneWidget);
    expect(connected, isNull);
  });

  testWidgets('registration asks for email verification when required', (
    tester,
  ) async {
    final service = _service(
      MemorySecureStore(),
      (_) async => http.Response(jsonEncode({'message': 'Check mail'}), 202),
    );
    await tester.pumpWidget(_screen(service));

    await tester.tap(find.text('Registrieren'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'sync.example.com');
    await tester.enterText(fields.at(1), 'person@example.com');
    await tester.enterText(fields.at(2), 'long-enough-password');
    await tester.enterText(fields.at(3), 'long-enough-password');
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Konto erstellen'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Konto erstellen'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Bestätige den Link'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Anmelden'), findsOneWidget);
  });

  testWidgets('a forgotten password is reset with the emailed code', (
    tester,
  ) async {
    final paths = <String>[];
    final service = _service(MemorySecureStore(), (request) async {
      paths.add(request.url.path);
      return http.Response(jsonEncode({'message': 'ok'}), 202);
    });
    await tester.pumpWidget(_screen(service));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'sync.example.com');
    await tester.enterText(fields.at(1), 'person@example.com');

    await tester.ensureVisible(find.text('Passwort vergessen?'));
    await tester.tap(find.text('Passwort vergessen?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Code anfordern'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'emailed-code');
    await tester.enterText(find.byType(TextField).at(1), 'new-long-password');
    await tester.tap(find.text('Passwort ändern'));
    await tester.pumpAndSettle();

    expect(paths, [
      '/v1/auth/password-reset/request',
      '/v1/auth/password-reset/confirm',
    ]);
    expect(find.textContaining('Passwort geändert'), findsOneWidget);
  });
}
