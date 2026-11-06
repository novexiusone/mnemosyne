import '../../app/i18n.dart';
import '../../mnemosyne_backend.dart';
import '../account/account_service.dart';

/// A German sentence for sync and key errors; anything else falls back to
/// the account messages, which cover network and server failures.
String syncErrorMessage(Object error) => switch (error) {
  EncryptionException(code: 'DECRYPTION_FAILED') => tr(
    'Der Schlüssel passt nicht zu den Daten dieses Kontos.',
  ),
  ApiException(statusCode: 401) => tr(
    'Deine Anmeldung ist abgelaufen. Bitte melde dich neu an.',
  ),
  _ => accountErrorMessage(error),
};

String formatSyncTime(DateTime time, DateTime now) {
  final minutes = now.difference(time).inMinutes;
  if (minutes < 1) return tr('gerade eben');
  if (minutes < 60) return tr('vor {minutes} Min.', {'minutes': minutes});
  final hh = time.hour.toString().padLeft(2, '0');
  final mm = time.minute.toString().padLeft(2, '0');
  return tr('um {time} Uhr', {'time': '$hh:$mm'});
}
