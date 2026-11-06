import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../auth/secure_store.dart';
import '../errors.dart';
import 'models.dart';

final class ContentCipher {
  ContentCipher(this._secureStore, {Cipher? cipher})
    : _cipher = cipher ?? Xchacha20.poly1305Aead();

  static const _storageKey = 'content-key-v1';
  static const _wrapContext = 'mnemosyne-content-key-v1';
  final SecureStore _secureStore;
  final Cipher _cipher;

  Future<bool> hasKey() async => await _secureStore.read(_storageKey) != null;

  Future<String> initialize({String? key}) async {
    final existing = await _secureStore.read(_storageKey);
    if (existing != null) {
      if (key != null && key != existing) {
        throw const EncryptionException(
          'KEY_ALREADY_INITIALIZED',
          'A different content key is already initialized.',
        );
      }
      return existing;
    }
    final generated =
        key ??
        base64Url
            .encode(await (await _cipher.newSecretKey()).extractBytes())
            .replaceAll('=', '');
    _decodeKey(generated);
    await _secureStore.write(_storageKey, generated);
    return generated;
  }

  /// Removes the stored key when signing out; the account's wrapped copy on
  /// the server brings it back at the next login.
  Future<void> forget() => _secureStore.delete(_storageKey);

  /// The content key encrypted with [wrappingKey], for storing on the server.
  Future<String> wrapKey(List<int> wrappingKey) async {
    final box = await _cipher.encrypt(
      _decodeKey(await _storedKey()),
      secretKey: SecretKey(wrappingKey),
      aad: utf8.encode(_wrapContext),
    );
    return _encode([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  /// Opens a wrapped key and makes it this device's content key.
  Future<void> unwrapKey(String wrapped, List<int> wrappingKey) async {
    try {
      final bytes = _decode(wrapped);
      final clear = await _cipher.decrypt(
        SecretBox(
          bytes.sublist(24, bytes.length - 16),
          nonce: bytes.sublist(0, 24),
          mac: Mac(bytes.sublist(bytes.length - 16)),
        ),
        secretKey: SecretKey(wrappingKey),
        aad: utf8.encode(_wrapContext),
      );
      await _secureStore.write(_storageKey, _encode(clear));
    } on Object catch (error) {
      throw EncryptionException(
        'DECRYPTION_FAILED',
        'The wrapped content key could not be opened.',
        error,
      );
    }
  }

  Future<String> _storedKey() async {
    final key = await _secureStore.read(_storageKey);
    if (key == null) {
      throw const EncryptionException(
        'ENCRYPTION_NOT_INITIALIZED',
        'Sign in to make the content key available.',
      );
    }
    return key;
  }

  Future<SyncChangeInput> encrypt({
    required String entityType,
    required String entityId,
    required Map<String, Object?> payload,
    int baseVersion = 0,
    bool deleted = false,
  }) async {
    final key = await _secretKey();
    final box = await _cipher.encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: key,
      aad: utf8.encode(_associatedData(entityType, entityId, deleted)),
    );
    final ciphertext = <int>[...box.cipherText, ...box.mac.bytes];
    return SyncChangeInput(
      entityId: entityId,
      entityType: entityType,
      baseVersion: baseVersion,
      ciphertext: _encode(ciphertext),
      nonce: _encode(box.nonce),
      deleted: deleted,
    );
  }

  Future<Map<String, Object?>> decrypt(SyncChange change) async {
    if (change.algorithm != 'XChaCha20-Poly1305' ||
        change.keyVersion != 1 ||
        change.schemaVersion != 1) {
      throw const EncryptionException(
        'UNSUPPORTED_ENVELOPE',
        'The sync encryption envelope is not supported.',
      );
    }
    try {
      final nonce = _decode(change.nonce);
      final ciphertext = _decode(change.ciphertext);
      if (nonce.length != 24 || ciphertext.length <= 16) {
        throw const FormatException('Invalid envelope lengths');
      }
      final key = await _secretKey();
      final cleartext = await _cipher.decrypt(
        SecretBox(
          ciphertext.sublist(0, ciphertext.length - 16),
          nonce: nonce,
          mac: Mac(ciphertext.sublist(ciphertext.length - 16)),
        ),
        secretKey: key,
        aad: utf8.encode(
          _associatedData(change.entityType, change.entityId, change.deleted),
        ),
      );
      final decoded = jsonDecode(utf8.decode(cleartext));
      if (decoded is! Map) throw const FormatException('Expected JSON object');
      return decoded.cast<String, Object?>();
    } on EncryptionException {
      rethrow;
    } on Object catch (error) {
      throw EncryptionException(
        'DECRYPTION_FAILED',
        'The encrypted change could not be authenticated.',
        error,
      );
    }
  }

  Future<SecretKey> _secretKey() async =>
      SecretKey(_decodeKey(await _storedKey()));

  List<int> _decodeKey(String key) {
    try {
      final bytes = _decode(key);
      if (bytes.length != 32) throw const FormatException('Invalid key length');
      return bytes;
    } on Object catch (error) {
      throw EncryptionException(
        'INVALID_CONTENT_KEY',
        'The content key must encode exactly 32 bytes with base64url.',
        error,
      );
    }
  }

  String _associatedData(String type, String id, bool deleted) =>
      'mnemosyne-v1\n$type\n$id\n1\n1\n${deleted ? 1 : 0}';

  static String _encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static List<int> _decode(String value) {
    final padding = (4 - value.length % 4) % 4;
    return base64Url.decode(value + '=' * padding);
  }
}
