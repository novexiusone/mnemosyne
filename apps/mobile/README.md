# Mnemosyne Mobile

Flutter app for Android. The backend lives in `lib/src/` and is consumed only through `lib/mnemosyne_backend.dart`; the UI lives in `lib/app/` (theme, navigation), `lib/features/<feature>/` and `lib/widgets/`. So far the UI has the home screen: greeting, memory score and today's due cards.

## Frontend integration

```dart
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';

final backend = await MnemosyneBackend.open(
  apiBaseUri: Uri.parse('https://api.example.com'),
);

final deck = await backend.local.createDeck(
  const DeckInput(name: 'Biology'),
);
final note = await backend.local.createNote(
  NoteInput(deckId: deck.id, kind: CardKind.basic, front: 'Question', back: 'Answer'),
);
final queue = await backend.local.reviewQueue(deckId: deck.id);
final reviewed = await backend.local.reviewCard(queue.first.id, Rating.good);

// `AccountService.signIn` unlocks the content key with the password.
final result = await backend.sync?.synchronize();

await backend.close();
```

Use `MnemosyneBackend.open()` without `apiBaseUri` for local-only operation. Authentication is available through `backend.auth`; sync and conflict handling through `backend.sync`. `sync.listConflicts()` exposes both plaintext versions locally. Resolve each conflict explicitly with `ConflictResolution.acceptServer` or `ConflictResolution.retryLocal`.

Access/refresh tokens and the content-encryption key use `flutter_secure_storage`, not SQLite. Android backup is disabled to avoid restoring encrypted preferences without their Keystore keys. Losing the recovery key makes remote ciphertext unrecoverable; resetting the account password does not restore it.

## Commands

```sh
flutter pub get
flutter test
dart analyze
dart format --output=none --set-exit-if-changed lib test
flutter build apk --debug
```

The module contract is in `SPEC.md`; implementation order and verification are in `tasks/`.

## Implementation references

- SQLite transactions and migrations: https://pub.dev/packages/sqflite
- Secure Android storage and backup requirements: https://pub.dev/packages/flutter_secure_storage
- Injectable HTTP client: https://pub.dev/packages/http
- XChaCha20-Poly1305 API: https://pub.dev/documentation/cryptography/latest/cryptography/Xchacha20-class.html
- FSRS-7 behavior: https://github.com/open-spaced-repetition/ts-fsrs, pinned by the desktop workspace to `ts-fsrs` 6.0.0.
