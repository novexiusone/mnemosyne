# Implementation Plan: Mnemosyne Mobile Backend

## Overview

Build the UI-free Flutter backend specified in `apps/mobile/SPEC.md`. Local-first behavior is complete before network integration. The existing server and desktop data contracts remain unchanged.

## Architecture Decisions

- `MnemosyneBackend` exposes local services, auth and sync through immutable DTOs; implementation classes remain under `lib/src`.
- SQLite contains learning data and encrypted sync metadata, never access/refresh tokens or content keys.
- Every local mutation and its compacted outbox row share one transaction. Review logs use UUIDs and are create-only.
- Prepared push batches persist their exact JSON body and idempotency key before HTTP. Conflicts preserve local and remote versions until the caller chooses a resolution.
- XChaCha20-Poly1305 ciphertext contains the encrypted plaintext followed by the 16-byte authentication tag. Associated data binds entity ID/type, schema/key versions and deletion state.
- FSRS-7 is ported from the pinned `ts-fsrs` 6.0.0 implementation, including fractional days, dual-trace stability and learning-step/monotonic interval policies.

## Task List

### Phase 1: Local Core

- [x] Task 1: Flutter Android foundation, public models and errors
- [x] Task 2: SQLite schema, folders, decks and settings
- [x] Task 3: Notes, Cloze reconciliation, review queues and dashboard
- [x] Task 4: FSRS-7 scheduling and immutable review recording

### Checkpoint: Local Core

- [x] CRUD/review tests and FSRS vectors pass

### Phase 2: Identity

- [x] Task 5: Secure session storage and complete identity API client

### Checkpoint: Identity

- [x] Mock HTTP tests cover registration, refresh rotation, recovery and devices

### Phase 3: Encrypted Sync

- [x] Task 6: Content-key lifecycle and authenticated encryption envelope
- [x] Task 7: Durable outbox, push retries, paginated pull and conflict resolution

### Checkpoint: Complete

- [x] Sync integration tests, analysis, formatting and Android build pass

## Risks and Mitigations

| Risk                                         | Impact | Mitigation                                                        |
| -------------------------------------------- | ------ | ----------------------------------------------------------------- |
| FSRS behavior diverges from desktop          | High   | Port pinned source and compare deterministic review vectors       |
| Retry body differs under same key            | High   | Persist canonical request JSON with prepared batch                |
| Conflict handling loses offline edits        | High   | Store both versions and require explicit resolution               |
| Secrets leak into SQLite/backups             | High   | Secure storage only; disable Android backup                       |
| Remote pages arrive with dependency ordering | Medium | Apply each page in entity dependency order inside one transaction |

## Open Questions

None for the approved backend scope. Excluded capabilities are listed in `apps/mobile/SPEC.md`.
