# Tasks: Mnemosyne Sync API

Status: completed; all checks and runtime verification passed.

## Task 1: Crate, environment configuration and SQLite migration foundation

- Acceptance: `apps/api` starts with validated environment settings; SQLite migrations create identity/sync tables; `.env` and database files are ignored.
- Verify: configuration unit tests and `cargo test --manifest-path apps/api/Cargo.toml`.
- Dependencies: none.
- Files: `apps/api/Cargo.toml`, `apps/api/src/config.rs`, `apps/api/src/db/`, `apps/api/migrations/`, `.gitignore`.

## Task 2: Registration, login and authenticated device sessions

- Acceptance: users can register/login; passwords and access/refresh tokens are hashed; protected device listing enforces user isolation.
- Verify: registration/login/device integration tests.
- Dependencies: Task 1.
- Files: `apps/api/src/auth/`, `apps/api/src/routes/`, `apps/api/src/db/identity.rs`, `apps/api/src/models.rs`, `apps/api/tests/identity.rs`.

## Task 3: Refresh rotation, logout and device revocation

- Acceptance: refresh succeeds once; replay revokes the family; logout/revocation invalidate intended sessions only.
- Verify: refresh concurrency, logout and revocation integration tests.
- Dependencies: Task 2.
- Files: `apps/api/src/auth/sessions.rs`, `apps/api/src/db/sessions.rs`, `apps/api/src/routes/auth.rs`, `apps/api/src/routes/devices.rs`, `apps/api/tests/sessions.rs`.

## Checkpoint: Identity Core

- Verify: `cargo test`, `cargo fmt --check` and Clippy pass for `apps/api`.

## Task 4: SMTP verification and password reset flows

- Acceptance: generic email endpoints issue single-use tokens; links use `PUBLIC_URL`; reset revokes sessions and never claims to recover content keys.
- Verify: email capture, token replay, expiration and session revocation tests.
- Dependencies: Task 2.
- Files: `apps/api/src/email.rs`, `apps/api/src/auth/recovery.rs`, `apps/api/src/db/recovery.rs`, `apps/api/src/routes/recovery.rs`, `apps/api/tests/recovery.rs`.

## Task 5: Authenticated encrypted push with versions and idempotency

- Acceptance: bounded opaque changes persist per user; stale writes conflict; retries return the original result without new versions.
- Verify: create/update/delete/conflict/concurrent retry integration tests.
- Dependencies: Task 3.
- Files: `apps/api/src/sync/`, `apps/api/src/db/sync.rs`, `apps/api/src/routes/sync.rs`, `apps/api/src/models.rs`, `apps/api/tests/sync_push.rs`.

## Task 6: Incremental pull, cursors, limits and health endpoints

- Acceptance: user-bound cursors paginate ordered changes; limits are enforced; health/readiness endpoints work.
- Verify: two-device pagination, invalid cursor, isolation, body-limit and health tests.
- Dependencies: Task 5.
- Files: `apps/api/src/sync/cursors.rs`, `apps/api/src/routes/sync.rs`, `apps/api/src/routes/health.rs`, `apps/api/src/db/sync.rs`, `apps/api/tests/sync_pull.rs`.

## Checkpoint: Sync Core

- Verify: full multi-device HTTP flows and concurrency tests pass.

## Task 7: Rate limits, backup/run documentation and repository command integration

- Acceptance: auth/sync limits return `429` with `Retry-After`; run, Cloudflare, SMTP and SQLite backup instructions exist; root commands cover the API.
- Verify: rate-limit tests, `just api-check` and `just check`.
- Dependencies: Tasks 4 and 6.
- Files: `apps/api/src/rate_limit.rs`, `apps/api/src/main.rs`, `apps/api/README.md`, `justfile`, `tasks/todo.md`.

## Checkpoint: Complete

- Verify: all API tests, formatting, Clippy and existing repository checks pass; inspect `git status` for generated files.
