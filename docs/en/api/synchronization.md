# Encrypted synchronization

Synchronization transfers client-encrypted snapshots of application entities. The server enforces account isolation, versions and ordering, but cannot inspect or merge plaintext content.

## Encrypted envelope

Every pushed change has this shape:

```json
{
  "entityId": "6b6a2a10-32b4-4dd4-9f68-cf1bda3f89ea",
  "entityType": "note",
  "baseVersion": 0,
  "algorithm": "XChaCha20-Poly1305",
  "ciphertext": "unpadded-base64url-ciphertext",
  "nonce": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
  "keyVersion": 1,
  "schemaVersion": 1,
  "deleted": false
}
```

| Field           | Rules and meaning                                                                      |
| --------------- | -------------------------------------------------------------------------------------- |
| `entityId`      | Stable client-generated string, 1–128 bytes, without control characters                |
| `entityType`    | `deck_folder`, `deck`, `note`, `card`, `review_log`, `setting` or `ai_config`          |
| `baseVersion`   | `0` for creation; otherwise the exact current server version                           |
| `algorithm`     | Currently exactly `XChaCha20-Poly1305`                                                 |
| `ciphertext`    | Nonempty, unpadded base64url; decoded size cannot exceed `SYNC_MAX_CIPHERTEXT_BYTES`   |
| `nonce`         | Unpadded base64url encoding of exactly 24 bytes; never reuse a nonce with the same key |
| `keyVersion`    | Positive client key identifier for rotation and recovery                               |
| `schemaVersion` | Positive version of the plaintext payload schema                                       |
| `deleted`       | Whether this version is an encrypted deletion marker                                   |

The server validates the envelope but cannot prove that ciphertext decrypts correctly. Clients must authenticate decrypted data and reject invalid tags before applying it locally. A deletion remains an encrypted tombstone; it is not a physical server-side deletion. Clients encrypt only the record's identity in a tombstone, so deleted content does not stay on the server.

`ai_config` is a single record with ID `default` holding the AI card generator's endpoint, model, custom instructions and API key. Clients keep it in the system keychain or secure storage, never in their database or outbox, and the most recently edited version wins.

## Push changes

`POST /v1/sync/push`

Requires an access token and an `Idempotency-Key` header. A batch must contain at least one change and no more than `SYNC_MAX_BATCH_SIZE` items.

```http
Idempotency-Key: desktop:01JXZ8N3F8J6Y3Q3N6R0Q7N2XK
```

```json
{
  "changes": [
    {
      "entityId": "6b6a2a10-32b4-4dd4-9f68-cf1bda3f89ea",
      "entityType": "note",
      "baseVersion": 0,
      "algorithm": "XChaCha20-Poly1305",
      "ciphertext": "ZW5jcnlwdGVk",
      "nonce": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
      "keyVersion": 1,
      "schemaVersion": 1,
      "deleted": false
    }
  ]
}
```

Generate one key per logical batch and reuse it only when retrying that same batch. Keys contain 1–128 visible ASCII characters and are scoped to the authenticated user and device. The server hashes the typed request payload and stores a mutation receipt.

- Repeating the same key and payload returns the original response without advancing versions or sequences.
- Reusing the key with a different payload returns `409 IDEMPOTENCY_KEY_REUSED`.
- An observed in-flight duplicate returns `409 MUTATION_IN_PROGRESS`; retry later with the same key.

### Applied result

```json
{
  "results": [
    {
      "entityId": "6b6a2a10-32b4-4dd4-9f68-cf1bda3f89ea",
      "entityType": "note",
      "status": "applied",
      "change": {
        "entityId": "6b6a2a10-32b4-4dd4-9f68-cf1bda3f89ea",
        "entityType": "note",
        "version": 1,
        "sequence": 1,
        "algorithm": "XChaCha20-Poly1305",
        "ciphertext": "ZW5jcnlwdGVk",
        "nonce": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
        "keyVersion": 1,
        "schemaVersion": 1,
        "deleted": false,
        "updatedAt": 1762117200000
      },
      "current": null
    }
  ]
}
```

Store the returned `version` as the next local `baseVersion`. Sequence numbers increase per account in the same transaction as the write.

### Version conflicts

Updates are optimistic. If `baseVersion` does not equal the current server version, the item receives `status: "conflict"` and `current` contains the latest encrypted server change. Updating an entity that does not exist with `baseVersion > 0` is also a conflict, with `current: null`.

A batch returns HTTP `200` even when some or all items conflict. Valid independent items may still be applied. Resolve conflicts locally using decrypted content, then push a new version with the latest `baseVersion`. The server never silently applies last-write-wins.

Review logs are create-only. Repeating a review log creation with the identical encrypted envelope returns the existing record as applied; attempts to modify an existing review log conflict.

## Pull changes

`POST /v1/sync/pull`

```json
{
  "cursor": null,
  "limit": 100
}
```

`cursor: null` or an omitted cursor starts at sequence zero. `limit` is optional and defaults to `SYNC_DEFAULT_PULL_LIMIT`; it must be positive and no greater than `SYNC_MAX_PULL_LIMIT`.

```json
{
  "changes": [
    {
      "entityId": "6b6a2a10-32b4-4dd4-9f68-cf1bda3f89ea",
      "entityType": "note",
      "version": 1,
      "sequence": 1,
      "algorithm": "XChaCha20-Poly1305",
      "ciphertext": "ZW5jcnlwdGVk",
      "nonce": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
      "keyVersion": 1,
      "schemaVersion": 1,
      "deleted": false,
      "updatedAt": 1762117200000
    }
  ],
  "nextCursor": "opaque-user-bound-cursor",
  "hasMore": false
}
```

Changes are ordered by ascending account sequence. Persist `nextCursor` only after the returned page has been committed locally. While `hasMore` is `true`, send `nextCursor` in the next request. A cursor is tied to its account; malformed or cross-account cursors return `400 INVALID_CURSOR`.

Pull returns the **current encrypted snapshot** of each entity, not its complete version history. Sequence numbers can therefore contain gaps. Clients must also apply tombstones (`deleted: true`) so deletions propagate between devices.

## Read sync status and limits

`GET /v1/sync/status`

```json
{
  "latestSequence": 42,
  "limits": {
    "maxBatchSize": 100,
    "maxCiphertextBytes": 524288,
    "defaultPullLimit": 100,
    "maxPullLimit": 500
  }
}
```

`latestSequence` is scoped to the authenticated account. Use the advertised limits rather than duplicating deployment values in the client.

## Client-side key responsibility

The desktop client must generate and protect content-encryption keys, encrypt before push and decrypt after pull. Keep key recovery separate from login-password recovery: resetting a password cannot reconstruct a lost key. Media attachment synchronization is not currently included.
