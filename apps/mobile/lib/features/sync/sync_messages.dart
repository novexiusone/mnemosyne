import '../../mnemosyne_backend.dart';
import '../account/account_service.dart';

/// A German sentence for sync and key errors; anything else falls back to
/// the account messages, which cover network and server failures.
String syncErrorMessage(Object error) => switch (error) {
  EncryptionException(code: 'DECRYPTION_FAILED') =>
    'Der Schlüssel passt nicht zu den Daten dieses Kontos.',
  ApiException(statusCode: 401) =>
    'Deine Anmeldung ist abgelaufen. Bitte melde dich neu an.',
  _ => accountErrorMessage(error),
};

String formatSyncTime(DateTime time, DateTime now) {
  final minutes = now.difference(time).inMinutes;
  if (minutes < 1) return 'gerade eben';
  if (minutes < 60) return 'vor $minutes Min.';
  final hh = time.hour.toString().padLeft(2, '0');
  final mm = time.minute.toString().padLeft(2, '0');
  return 'um $hh:$mm Uhr';
}
