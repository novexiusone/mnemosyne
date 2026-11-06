# Capability Map: Mnemosyne Mobile Backend

| Module id        | Responsibility                                                                                                | Depends on               |
| ---------------- | ------------------------------------------------------------------------------------------------------------- | ------------------------ |
| `local-core`     | Typed frontend contract, decks, folders, notes, cards, FSRS-7 reviews, settings and dashboard in local SQLite | —                        |
| `identity`       | Registration, login, token rotation, logout, recovery and device management against `/v1`                     | —                        |
| `encrypted-sync` | Android Keystore-backed content key, encrypted outbox, pull/push, cursors and explicit conflict resolution    | `local-core`, `identity` |

Build order: `local-core` → `identity` → `encrypted-sync`.

The mobile backend is a Flutter/Dart library with an Android runner but no user interface. `MnemosyneBackend` is the only composition root consumed by the future frontend.
