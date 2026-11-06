import '../auth/auth_client.dart';
import '../errors.dart';
import 'crypto.dart';
import 'models.dart';

/// Makes the account's content key available after signing in: it is opened
/// from the server's wrapped copy, or wrapped and uploaded when there is none
/// yet, as for a new account or after a password reset.
Future<void> setUpContentKey({
  required AuthClient auth,
  required ContentCipher cipher,
  required List<int> wrappingKey,
}) async {
  final wrapped = await auth.wrappedContentKey();
  if (wrapped != null) {
    await cipher.unwrapKey(wrapped, wrappingKey);
    return;
  }
  await _ensureLocalKeyFitsAccount(auth, cipher);
  try {
    await auth.storeWrappedContentKey(await cipher.wrapKey(wrappingKey));
  } on ApiException catch (error) {
    if (error.code != 'CONTENT_KEY_EXISTS') rethrow;
    // Another device was faster; its key is the account's key.
    await cipher.unwrapKey((await auth.wrappedContentKey())!, wrappingKey);
  }
}

Future<void> _ensureLocalKeyFitsAccount(
  AuthClient auth,
  ContentCipher cipher,
) async {
  final hasKey = await cipher.hasKey();
  final page = PullResponse.fromJson(
    await auth.authorizedRequest('POST', 'sync/pull', body: {'limit': 1}),
  );
  if (page.changes.isEmpty) {
    if (!hasKey) await cipher.initialize();
    return;
  }
  const lost = EncryptionException(
    'CONTENT_KEY_LOST',
    'No device holds the content key for this account any more.',
  );
  if (!hasKey) throw lost;
  try {
    await cipher.decrypt(page.changes.first);
  } on EncryptionException {
    throw lost;
  }
}
