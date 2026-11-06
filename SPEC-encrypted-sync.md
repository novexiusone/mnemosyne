# Spec: encrypted-sync

## Objective

Synchronize Mnemosyne decks, folders, notes, cards, review logs and settings between authenticated devices without giving the server access to their plaintext contents. The server stores opaque ciphertext plus the minimum metadata needed for ordering, ownership and optimistic concurrency.

The desktop's local SQLite database remains authoritative while offline. This module provides the server contract; desktop encryption, key recovery and applying remote changes are a separate integration task.

### Data contract

Each change contains `entityId`, `entityType`, `baseVersion`, `ciphertext`, `nonce`, `keyVersion`, `schemaVersion` and `deleted`. Ciphertext and nonce are bounded base64 strings; unknown future entity types or schema versions are rejected explicitly rather than interpreted by the server. Review logs use client-generated IDs and create-only semantics. Deletion is a new encrypted tombstone version, not physical removal.

The server never receives plaintext card content, review content, media or encryption keys. Account identifiers, token hashes, entity IDs/types, versions, timestamps and ciphertext sizes remain visible as necessary metadata.

### API contract

- `POST /v1/sync/push`: requires bearer authentication and `Idempotency-Key`; accepts a bounded batch of changes. The key is claimed atomically with a request-body hash. Reusing it with another body returns `409`; retrying the same completed batch returns the original response; an in-flight duplicate returns `409`.
- `POST /v1/sync/pull`: requires bearer authentication; accepts `cursor` and bounded `limit`, returning changes ordered by a per-user monotonically increasing sequence and `nextCursor`/`hasMore`. An opaque cursor is tied to the user and cannot be used across accounts.
- `GET /v1/sync/status`: requires authentication and returns the latest server sequence and payload/protocol limits.

A push change with `baseVersion = 0` creates a record. Updates must name the exact current version. Applied changes receive a new version and sequence in one SQLite transaction. Stale versions return a per-change conflict containing the current server change so the client can resolve instead of silently overwriting. Other valid changes in the batch may apply; the response reports every result deterministically. Identical create-only review logs are idempotent by user and entity ID.

Errors use `{ "error": { "code": "MACHINE_READABLE_CODE", "message": "Human-readable message" } }`. Authentication failures are `401`, malformed requests `400`, semantic validation failures `422`, idempotency conflicts `409`, oversized payloads `413` and rate limiting `429` with `Retry-After`.

## Tech Stack

- Rust 2021, Axum, Tokio, Serde and SQLx with SQLite from the `identity` module.
- Client-agnostic authenticated encryption envelope: algorithm identifier, ciphertext, nonce, key version and schema version. The initial client algorithm target is XChaCha20-Poly1305; the server validates the envelope but cannot decrypt it.
- WAL mode, foreign keys and busy timeout for SQLite; transactions and unique constraints enforce mutation ordering and idempotency.
- All deployment-specific database, body, batch, ciphertext, pagination and rate-limit values use the validated environment configuration defined in `SPEC-identity.md`; none are hardcoded per deployment.

## Commands

- Configure: `cp apps/api/.env.example apps/api/.env`, then replace every database, public-URL, SMTP and limit placeholder.
- Migrate: `cargo run --manifest-path apps/api/Cargo.toml --bin migrate`.
- Develop: `cargo run --manifest-path apps/api/Cargo.toml`.
- Test: `cargo test --manifest-path apps/api/Cargo.toml`.
- Lint: `cargo clippy --manifest-path apps/api/Cargo.toml --all-targets -- -D warnings`.
- Format check: `cargo fmt --check --manifest-path apps/api/Cargo.toml`.

## Project Structure

- `apps/api/src/routes/sync.rs`: sync HTTP boundary and DTO validation.
- `apps/api/src/sync/`: optimistic concurrency, batch results and cursor logic.
- `apps/api/src/db/sync.rs`: transactional changes, sequences and idempotency persistence.
- `apps/api/migrations/`: users, devices, sessions, encrypted changes and mutation receipts.
- `apps/api/tests/`: end-to-end multi-device sync tests.

## Code Style

```rust
async fn push(
    State(state): State<AppState>,
    device: AuthenticatedDevice,
    TypedHeader(idempotency_key): TypedHeader<IdempotencyKey>,
    Json(input): Json<PushInput>,
) -> Result<Json<PushResponse>, ApiError> {
    let response = state.sync.push(device, idempotency_key, input).await?;
    Ok(Json(response))
}
```

Sync metadata is typed and validated; encrypted payloads remain opaque. Each HTTP request is bounded in body size, batch length, ciphertext size and pull limit.

## Testing Strategy

Use integration tests that register two devices and exchange real HTTP requests against temporary SQLite databases. Cover initial/full sync, incremental pagination, offline edits, deletion propagation, stale-version conflicts, concurrent writers, idempotent retries, payload-hash mismatches, invalid cursors, create-only review logs, user isolation, malformed base64 and request limits. Concurrent tests verify unique versions/sequences and single-application semantics. Add a health/readiness check and tests proving responses/logs contain no plaintext learning content or bearer tokens.

## Boundaries

- Always: authenticate and scope every query by user, use transactions for writes, preserve deletion markers, bound payloads and test concurrent updates/retries.
- Ask first: change the encryption envelope, introduce plaintext search, physically purge tombstones, add media sync or weaken conflict semantics.
- Never: accept encryption keys or plaintext learning content, use last-write-wins silently, share cursors across users, or log ciphertext/tokens/request bodies.

## Success Criteria

1. Two devices can push and pull encrypted changes through a fresh SQLite-backed server without receiving another account's data.
2. An offline edit based on a stale version produces a conflict and cannot overwrite the newer version.
3. Deletions propagate as tombstones, and paginated pulls return every sequence exactly once when the client advances its cursor.
4. Repeating the same idempotent push does not create new versions or sequences; key reuse with a different payload fails.
5. Database inspection shows only ciphertext for learning content, with no plaintext content or encryption keys.
6. Health checks, structured metadata-only logs, request/rate limits and SQLite backup instructions are available.
7. Sync, concurrency, security and regression tests plus formatting and Clippy pass.

## Open Questions

- Desktop client integration and recovery-key UX are not part of this server-only implementation; the envelope carries `keyVersion` so they can be added without a breaking API change.
- Encrypted media attachments and automated off-site backups are deferred; the initial backup procedure covers the SQLite database safely.
