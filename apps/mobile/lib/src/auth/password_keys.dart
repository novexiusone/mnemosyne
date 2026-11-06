import 'dart:convert';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';

import '../errors.dart';

/// Two independent values derived from the password on this device: [authKey]
/// replaces the password when talking to the server, so the server never sees
/// what [wrappingKey], which protects the content key, is derived from.
final class PasswordKeys {
  const PasswordKeys({required this.authKey, required this.wrappingKey});

  final String authKey;
  final List<int> wrappingKey;
}

typedef PasswordKeyDerivation = Future<PasswordKeys> Function({
  required String email,
  required String password,
});

/// Argon2id with OWASP's minimum parameters, shared with the desktop app. The
/// salt comes from the email, because it must be known before signing in.
Future<PasswordKeys> derivePasswordKeys({
  required String email,
  required String password,
}) async {
  final length = utf8.encode(password).length;
  if (length < 12 || length > 128) {
    throw const ValidationException(
      'INVALID_PASSWORD',
      'Password must contain between 12 and 128 bytes.',
    );
  }
  final normalizedEmail = email.trim().toLowerCase();
  final bytes = await Isolate.run(() => _argon2id(normalizedEmail, password));
  return PasswordKeys(
    authKey: base64Url.encode(bytes.sublist(0, 32)).replaceAll('=', ''),
    wrappingKey: bytes.sublist(32),
  );
}

Future<List<int>> _argon2id(String email, String password) async {
  final salt = await Sha256().hash(
    utf8.encode('mnemosyne-password-v1\n$email'),
  );
  final key = await Argon2id(
    memory: 19456,
    iterations: 2,
    parallelism: 1,
    hashLength: 64,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt.bytes);
  return key.extractBytes();
}
