import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../errors.dart';
import 'models.dart';
import 'private_network.dart';
import 'secure_store.dart';

typedef AuthClock = int Function();

final class AuthClient {
  AuthClient({
    required Uri baseUri,
    required this.secureStore,
    http.Client? httpClient,
    AuthClock? clock,
  }) : _baseUri = baseUri,
       _http = httpClient ?? http.Client(),
       _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch) {
    final private = isPrivateNetworkHost(baseUri.host);
    if ((!baseUri.isScheme('https') &&
            !(private && baseUri.isScheme('http'))) ||
        baseUri.hasQuery ||
        baseUri.hasFragment) {
      throw const ValidationException(
        'INVALID_API_URL',
        'API URL must use HTTPS, except inside a private network.',
      );
    }
  }

  final Uri _baseUri;
  final SecureStore secureStore;
  final http.Client _http;

  SecureStore get _secureStore => secureStore;
  final AuthClock _clock;
  Future<Session>? _refreshing;

  Future<Session?> currentSession() async {
    final encoded = await _secureStore.read('session');
    if (encoded == null) return null;
    try {
      return Session.fromJson(jsonDecode(encoded));
    } on Object catch (error) {
      await _secureStore.delete('session');
      throw EncryptionException(
        'INVALID_SESSION',
        'Stored session is invalid.',
        error,
      );
    }
  }

  Future<void> saveSession(Session session) =>
      _secureStore.write('session', jsonEncode(session.toJson()));

  Future<RegistrationResult> register({
    required String email,
    required String password,
    required String deviceName,
  }) async {
    final credentials = _credentials(email, password, deviceName);
    final response = await _send('POST', 'auth/register', body: credentials);
    if (response.statusCode == 202) {
      return RegistrationResult(
        message: (response.body as Map)['message']! as String,
      );
    }
    final session = Session.fromJson(response.body);
    await saveSession(session);
    return RegistrationResult(session: session);
  }

  Future<Session> login({
    required String email,
    required String password,
    required String deviceName,
  }) async {
    final response = await _send(
      'POST',
      'auth/login',
      body: _credentials(email, password, deviceName),
    );
    final session = Session.fromJson(response.body);
    await saveSession(session);
    return session;
  }

  Future<Session> refresh() async {
    final session = await _requireSession();
    final response = await _send(
      'POST',
      'auth/refresh',
      body: {'refreshToken': session.refreshToken},
    );
    final rotated = Session.fromJson(response.body);
    await saveSession(rotated);
    return rotated;
  }

  Future<void> logout() async {
    try {
      await authorizedRequest('POST', 'auth/logout');
    } on ApiException catch (error) {
      if (error.statusCode != 401) rethrow;
    } finally {
      await _secureStore.delete('session');
    }
  }

  Future<String> confirmEmailVerification(String token) async {
    final response = await _send(
      'POST',
      'auth/email-verification/confirm',
      body: {'token': token},
    );
    return (response.body as Map)['message']! as String;
  }

  Future<String> resendEmailVerification(String email) async {
    final response = await _send(
      'POST',
      'auth/email-verification/resend',
      body: {'email': email.trim().toLowerCase()},
    );
    return (response.body as Map)['message']! as String;
  }

  Future<String> requestPasswordReset(String email) async {
    final response = await _send(
      'POST',
      'auth/password-reset/request',
      body: {'email': email.trim().toLowerCase()},
    );
    return (response.body as Map)['message']! as String;
  }

  Future<String> confirmPasswordReset({
    required String token,
    required String newPassword,
  }) async {
    _validatePassword(newPassword);
    final response = await _send(
      'POST',
      'auth/password-reset/confirm',
      body: {'token': token, 'newPassword': newPassword},
    );
    return (response.body as Map)['message']! as String;
  }

  Future<String?> wrappedContentKey() async {
    final body = await authorizedRequest('GET', 'account/content-key');
    return (body as Map)['wrappedContentKey'] as String?;
  }

  Future<void> storeWrappedContentKey(String wrappedContentKey) =>
      authorizedRequest(
        'PUT',
        'account/content-key',
        body: {'wrappedContentKey': wrappedContentKey},
      );

  Future<List<Device>> listDevices() async {
    final body = await authorizedRequest('GET', 'devices');
    return ((body as Map)['devices']! as List)
        .map(Device.fromJson)
        .toList(growable: false);
  }

  Future<void> revokeDevice(String deviceId) =>
      authorizedRequest('DELETE', 'devices/$deviceId');

  Future<Object?> authorizedRequest(
    String method,
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) async {
    var session = await _requireSession();
    if (session.accessTokenExpiresAt <= _clock() + 30000) {
      session = await _refreshOnce();
    }
    try {
      return (await _send(
        method,
        path,
        body: body,
        accessToken: session.accessToken,
        headers: headers,
      )).body;
    } on ApiException catch (error) {
      if (error.statusCode != 401) rethrow;
    }
    session = await _refreshOnce();
    return (await _send(
      method,
      path,
      body: body,
      accessToken: session.accessToken,
      headers: headers,
    )).body;
  }

  Future<Session> _refreshOnce() {
    final active = _refreshing;
    if (active != null) return active;
    final future = refresh();
    _refreshing = future;
    return future.whenComplete(() => _refreshing = null);
  }

  Future<Session> _requireSession() async {
    final session = await currentSession();
    if (session == null) {
      throw const ApiException('UNAUTHENTICATED', 'Sign in is required.', 401);
    }
    return session;
  }

  Map<String, String> _credentials(
    String email,
    String password,
    String deviceName,
  ) {
    final normalizedEmail = email.trim().toLowerCase();
    if (!normalizedEmail.contains('@') || normalizedEmail.length > 254) {
      throw const ValidationException(
        'INVALID_EMAIL',
        'A valid email is required.',
      );
    }
    _validatePassword(password);
    final name = deviceName.trim();
    if (name.isEmpty || utf8.encode(name).length > 100) {
      throw const ValidationException(
        'INVALID_DEVICE_NAME',
        'Device name must contain between 1 and 100 bytes.',
      );
    }
    return {'email': normalizedEmail, 'password': password, 'deviceName': name};
  }

  void _validatePassword(String password) {
    final length = utf8.encode(password).length;
    if (length < 12 || length > 128) {
      throw const ValidationException(
        'INVALID_PASSWORD',
        'Password must contain between 12 and 128 bytes.',
      );
    }
  }

  Future<_Response> _send(
    String method,
    String path, {
    Object? body,
    String? accessToken,
    Map<String, String>? headers,
  }) async {
    final request = http.Request(method, _baseUri.resolve('/v1/$path'));
    request.headers['accept'] = 'application/json';
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.body = body is String ? body : jsonEncode(body);
    }
    if (accessToken != null) {
      request.headers['authorization'] = 'Bearer $accessToken';
    }
    if (headers != null) request.headers.addAll(headers);
    final streamed = await _http
        .send(request)
        .timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(streamed);
    final decoded = response.bodyBytes.isEmpty
        ? null
        : jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded is Map ? decoded['error'] : null;
      final code = error is Map && error['code'] is String
          ? error['code']! as String
          : 'HTTP_${response.statusCode}';
      final message = error is Map && error['message'] is String
          ? error['message']! as String
          : 'The server request failed.';
      throw ApiException(code, message, response.statusCode);
    }
    return _Response(response.statusCode, decoded);
  }

  void close() => _http.close();
}

final class _Response {
  const _Response(this.statusCode, this.body);
  final int statusCode;
  final Object? body;
}
