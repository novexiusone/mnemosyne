# Tasks: Mnemosyne Mobile Backend

Status: completed; unit/integration tests, real two-device API verification, static analysis and Android debug build passed.

## Task 1: Flutter Android foundation, public models and errors

- Acceptance: Android-only Flutter project builds without UI; typed DTOs and stable exceptions define the frontend contract.
- Verify: `dart analyze apps/mobile`.
- Dependencies: none.
- Files: `apps/mobile/pubspec.yaml`, `apps/mobile/lib/mnemosyne_backend.dart`, `apps/mobile/lib/src/models.dart`, `apps/mobile/lib/src/errors.dart`, `apps/mobile/android/`.

## Task 2: SQLite schema, folders, decks and settings

- Acceptance: validated CRUD and ordering survive reopen; every mutation writes a compacted outbox row in the same transaction.
- Verify: focused database tests.
- Dependencies: Task 1.
- Files: `apps/mobile/lib/src/database/`, `apps/mobile/test/local_library_test.dart`.

## Task 3: Notes, Cloze reconciliation, review queues and dashboard

- Acceptance: basic/Cloze cards reconcile correctly; queues enforce daily limits; dashboard matches local review activity.
- Verify: focused note/review query tests.
- Dependencies: Task 2.
- Files: `apps/mobile/lib/src/database/notes.dart`, `apps/mobile/lib/src/database/reviews.dart`, `apps/mobile/lib/src/database/stats.dart`, tests.

## Task 4: FSRS-7 scheduling and immutable review recording

- Acceptance: scheduling matches pinned `ts-fsrs`; stale reviews fail; card and review-log updates commit atomically.
- Verify: scheduler vector and review transaction tests.
- Dependencies: Task 3.
- Files: `apps/mobile/lib/src/scheduler/`, `apps/mobile/lib/src/database/reviews.dart`, tests.

## Task 5: Secure session storage and complete identity API client

- Acceptance: auth/recovery/device endpoints match `/v1`; access tokens rotate once on expiry; secrets use secure storage.
- Verify: mock HTTP auth tests.
- Dependencies: Task 1.
- Files: `apps/mobile/lib/src/auth/`, `apps/mobile/test/auth_test.dart`.

## Task 6: Content-key lifecycle and authenticated encryption envelope

- Acceptance: generated/imported 32-byte keys stay in secure storage; 24-byte nonces and metadata authentication round-trip; malformed envelopes fail.
- Verify: cryptography tests.
- Dependencies: Tasks 1 and 5.
- Files: `apps/mobile/lib/src/sync/crypto.dart`, `apps/mobile/lib/src/sync/models.dart`, tests.

## Task 7: Durable outbox, push retries, paginated pull and conflict resolution

- Acceptance: stable batches, exact retry bodies, tombstones, remote apply and explicit accept-server/retry-local behavior work offline-first.
- Verify: two-client mock sync integration tests.
- Dependencies: Tasks 2-6.
- Files: `apps/mobile/lib/src/sync/`, `apps/mobile/lib/src/database/app_database.dart`, `apps/mobile/lib/src/database/outbox.dart`, `apps/mobile/test/sync_test.dart`.

## Checkpoint: Complete

- Verify: `cd apps/mobile && flutter test`, `dart analyze apps/mobile`, format check and `cd apps/mobile && flutter build apk --debug`; remove generated artifacts not needed in source.
