# Implementation Plan: Mnemosyne Sync API

## Overview

Build the approved server in `apps/api` as a standalone Rust HTTP service. SQLite and all deployment settings come from the environment. Identity and encrypted sync are delivered as vertical, tested slices; desktop integration is outside this server-only task.

## Architecture Decisions

- Axum + Tokio expose `/v1`; SQLx owns SQLite access and migrations.
- Opaque random bearer tokens are SHA-256 hashed in SQLite; Argon2id protects passwords.
- SMTP is behind a small trait so production uses configured delivery and tests capture messages without network access.
- Sync records contain opaque encrypted envelopes. Per-user sequences, optimistic versions and idempotency receipts are transactionally enforced.
- Configuration is loaded once, validated at startup and injected. Tests construct configuration explicitly.

## Task List

### Phase 1: Foundation

- [x] Task 1: Crate, environment configuration and SQLite migration foundation
- [x] Task 2: Registration, login and authenticated device sessions
- [x] Task 3: Refresh rotation, logout and device revocation

### Checkpoint: Identity Core

- [x] Identity integration tests, formatting and Clippy pass

### Phase 2: Recovery and Sync

- [x] Task 4: SMTP verification and password reset flows
- [x] Task 5: Authenticated encrypted push with versions and idempotency
- [x] Task 6: Incremental pull, cursors, limits and health endpoints

### Checkpoint: Sync Core

- [x] Two-device, conflict, retry and pagination tests pass end to end

### Phase 3: Operations

- [x] Task 7: Rate limits, backup/run documentation and repository command integration

### Checkpoint: Complete

- [x] Full API and existing project checks pass; no generated artifacts or secrets remain

## Risks and Mitigations

| Risk                                             | Impact | Mitigation                                                       |
| ------------------------------------------------ | ------ | ---------------------------------------------------------------- |
| SQLite write races create duplicate versions     | High   | Immediate transactions, unique constraints and concurrency tests |
| Token refresh/reset replay                       | High   | Atomic consumption, replay revocation and concurrency tests      |
| Idempotency retry diverges from original request | High   | Atomic receipts and canonical payload hashes                     |
| Proxy headers spoof rate-limit identity          | Medium | Trust forwarded IPs only from configured proxy CIDRs             |
| SMTP tests require external credentials          | Medium | Injected in-memory email transport                               |

## Open Questions

None for the approved server scope. Desktop encryption/key recovery and media sync remain separate work.
