import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../app/i18n.dart';
import '../../mnemosyne_backend.dart';

const _deviceName = 'Mnemosyne Android';

/// Turns what the user typed into a server origin; a missing scheme means
/// HTTP inside a private network and HTTPS elsewhere. Returns null when no
/// host can be read from [input].
Uri? parseServerUrl(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final hasScheme = text.contains('://');
  final uri = Uri.tryParse(hasScheme ? text : 'https://$text');
  if (uri == null || uri.host.isEmpty) return null;
  return Uri(
    scheme: hasScheme || !isPrivateNetworkHost(uri.host) ? uri.scheme : 'http',
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  );
}

sealed class SignUpOutcome {
  const SignUpOutcome();
}

final class SignedUp extends SignUpOutcome {
  const SignedUp();
}

final class VerificationRequired extends SignUpOutcome {
  const VerificationRequired();
}

/// Signs in or registers against a server chosen at runtime. The resulting
/// session lands in the secure store, where the backend's own auth client finds it.
class AccountService {
  AccountService(
    this._secrets, [
    this._httpClient,
    this._deriveKeys = derivePasswordKeys,
  ]);

  final SecureStore _secrets;
  final http.Client Function()? _httpClient;
  final PasswordKeyDerivation _deriveKeys;

  Future<T> _withClient<T>(
    Uri server,
    Future<T> Function(AuthClient client) action,
  ) async {
    final client = AuthClient(
      baseUri: server,
      secureStore: _secrets,
      httpClient: _httpClient?.call(),
    );
    try {
      return await action(client);
    } finally {
      client.close();
    }
  }

  /// Signs in with a key derived from [password], which itself never leaves
  /// this device, and unlocks the account's content key with it.
  Future<void> signIn({
    required Uri server,
    required String email,
    required String password,
  }) async {
    final keys = await _deriveKeys(email: email, password: password);
    await _withClient(server, (client) async {
      await client.login(
        email: email,
        password: keys.authKey,
        deviceName: _deviceName,
      );
      await _setUpContentKey(client, keys);
    });
  }

  Future<SignUpOutcome> register({
    required Uri server,
    required String email,
    required String password,
  }) async {
    final keys = await _deriveKeys(email: email, password: password);
    return _withClient(server, (client) async {
      final result = await client.register(
        email: email,
        password: keys.authKey,
        deviceName: _deviceName,
      );
      if (result.requiresEmailVerification) return const VerificationRequired();
      await _setUpContentKey(client, keys);
      return const SignedUp();
    });
  }

  /// A session without its content key cannot sync, so it is ended again.
  Future<void> _setUpContentKey(AuthClient client, PasswordKeys keys) async {
    try {
      await setUpContentKey(
        auth: client,
        cipher: ContentCipher(_secrets),
        wrappingKey: keys.wrappingKey,
      );
    } catch (_) {
      try {
        await client.logout();
      } on Object {
        // The setup failure is what the user needs to hear about.
      }
      rethrow;
    }
  }

  /// Emails a reset code if an account exists; the answer is the same either way.
  Future<void> requestPasswordReset({
    required Uri server,
    required String email,
  }) => _withClient(server, (client) => client.requestPasswordReset(email));

  Future<void> resetPassword({
    required Uri server,
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final keys = await _deriveKeys(email: email, password: newPassword);
    await _withClient(
      server,
      (client) => client.confirmPasswordReset(
        token: code.trim(),
        newPassword: keys.authKey,
      ),
    );
  }
}

/// A German sentence for the login form; unknown server errors keep the
/// server's own message.
String accountErrorMessage(Object error) => switch (error) {
  ValidationException(code: 'INVALID_API_URL') => tr(
    'Außerhalb deines Netzwerks braucht der Server eine HTTPS-Adresse.',
  ),
  ValidationException(code: 'INVALID_EMAIL') => tr(
    'Bitte gib eine gültige E-Mail-Adresse ein.',
  ),
  ValidationException(code: 'INVALID_PASSWORD') => tr(
    'Das Passwort braucht 12 bis 128 Zeichen.',
  ),
  ApiException(code: 'UNAUTHORIZED') ||
  ApiException(statusCode: 401) => tr('E-Mail oder Passwort ist falsch.'),
  ApiException(code: 'EMAIL_NOT_VERIFIED') => tr(
    'Bitte bestätige zuerst deine E-Mail-Adresse.',
  ),
  ApiException(code: 'EMAIL_ALREADY_REGISTERED') => tr(
    'Für diese E-Mail gibt es schon ein Konto.',
  ),
  ApiException(code: 'RATE_LIMITED') => tr(
    'Zu viele Versuche. Bitte warte einen Moment.',
  ),
  ApiException(statusCode: 404) => tr(
    'Unter dieser Adresse läuft kein Mnemosyne-Server.',
  ),
  EncryptionException(code: 'CONTENT_KEY_LOST') => tr(
    'Deine synchronisierten Daten lassen sich nicht mehr öffnen: Das Passwort '
    'wurde zurückgesetzt und kein Gerät hat den Schlüssel noch.',
  ),
  // Backend messages are English, so German readers get the general sentence.
  BackendException(:final message) when appLanguage.value == 'en' => message,
  SocketException() ||
  TimeoutException() ||
  http.ClientException() ||
  HandshakeException() => tr('Der Server ist nicht erreichbar.'),
  FormatException() => tr('Unter dieser Adresse läuft kein Mnemosyne-Server.'),
  _ => tr('Das hat nicht geklappt. Bitte versuch es noch einmal.'),
};
