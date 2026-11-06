# Mnemosyne Sync API

Standalone Rust/Axum server for account authentication and end-to-end-encrypted flashcard sync. The server stores Argon2id password hashes, SHA-256 bearer-token hashes and opaque encrypted learning records. It never receives the content-encryption key.

The full API reference lives in [docs/en/api](../../docs/en/api/index.md).

## Configure and run

```sh
cp apps/api/.env.example apps/api/.env
# Edit every deployment placeholder in apps/api/.env.
just api-dev
```

Run these commands from the repository root. `just api-dev` starts the process in `apps/api`, so the default relative SQLite path resolves inside that directory. During development, the server loads `apps/api/.env` (or `.env` from the working directory as a fallback). In production, provide the same names through the process environment. Missing or invalid required values stop startup. No deployment URL, SMTP credential, token lifetime or sync/rate limit is hardcoded.

Important settings:

- `DATABASE_URL=sqlite://./mnemosyne.db`, `HOST`, `PORT` and `DATABASE_BUSY_TIMEOUT_MS`. When starting manually, run `cargo run` from `apps/api` so this relative path resolves consistently.
- `PUBLIC_URL=https://api.example.com` for canonical verification links.
- `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_FROM_EMAIL`, `SMTP_FROM_NAME` and `SMTP_SECURITY=tls|starttls|none`. Use `none` only for a trusted local test relay.
- `EMAIL_VERIFICATION_REQUIRED=true` requires verification before login. Registration then returns `202` without a session.
- Token TTLs, request/ciphertext/batch/pagination limits and auth/sync rate limits are listed in `.env.example`. Rate-limit counters are in memory; run a single API instance or place a shared limiter at the proxy before scaling horizontally.

### Development without email

`just api-dev-no-mail` needs no setup. It starts the server with [`.env.dev`](.env.dev), which turns email verification off, listens on the whole network and uses its own database, `mnemosyne-dev.db`. Accounts work right after registering; password reset emails are not delivered. To use another file, set `ENV_FILE` to its path.

Migrations run at startup. To run only migrations:

```sh
cd apps/api
cargo run --bin migrate
```

## Cloudflare Tunnel or another reverse proxy

Listen on a local address and point the tunnel at that service. For example, with `HOST=127.0.0.1` and `PORT=4100`, the local origin is `http://127.0.0.1:4100`; set `PUBLIC_URL` to the external HTTPS origin. Terminating TLS at Cloudflare does not change the end-to-end encryption of learning content.

Set `TRUSTED_PROXY_CIDRS` to the actual proxy egress ranges that connect to this process. Only then are `CF-Connecting-IP` and the first `X-Forwarded-For` address trusted for rate limiting. Restrict network access to the origin so clients cannot bypass the proxy. No Cloudflare SDK is required.

## API

- `POST /v1/auth/register`, `/login`, `/refresh`, `/logout`
- `POST /v1/auth/email-verification/resend`, `/email-verification/confirm`; `GET /v1/auth/email-verification/confirm?token=…` is the link in the email
- `POST /v1/auth/password-reset/request`, `/password-reset/confirm` (the email contains a code to enter in the app)
- `POST /v1/account/password`, `POST /v1/account/delete`, `GET`/`PUT /v1/account/content-key`
- `GET /v1/devices`, `DELETE /v1/devices/{deviceId}`
- `POST /v1/sync/push` with `Idempotency-Key`
- `POST /v1/sync/pull`, `GET /v1/sync/status`
- `GET /health/live`, `GET /health/ready`

The API serves no web pages; registration happens in the apps. Expired sessions, spent recovery tokens and old push receipts are purged hourly.

Authenticated routes use `Authorization: Bearer <access-token>`. Sync envelopes use `XChaCha20-Poly1305`, a 24-byte nonce and unpadded base64url ciphertext/nonces. Entity IDs/types, versions, sizes and timestamps remain visible metadata. Clients derive what they send as the password and the key that wraps the content key from the user's password, so the server can decrypt nothing. Password reset revokes sessions and removes the wrapped key; the data stays readable only if a device still holds the content key.

## SQLite backup

Use SQLite's online backup operation while the server is running; do not copy only the main file while WAL writes may be active. Install the SQLite CLI and substitute the path from `DATABASE_URL`:

```sh
sqlite3 apps/api/mnemosyne.db ".backup 'apps/api/mnemosyne-backup.db'"
```

Keep backups encrypted at the storage layer and restrict access because account metadata and ciphertext remain sensitive. Test restores regularly. Automated off-site backup and media sync are not included.

## Verification

```sh
just api-test
just api-rust-check
just check
```

Integration tests use isolated SQLite databases and an injected email transport; no SMTP account is needed for tests.
