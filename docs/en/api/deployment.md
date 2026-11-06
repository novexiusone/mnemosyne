# Deployment and operations

The API is configured entirely through environment variables. Development loads `apps/api/.env`; production should provide the same variables through its process environment. Existing process variables take precedence over the dotenv file. Startup fails when required values are missing or invalid.

## Local startup

Run commands from the repository root:

```sh
cp apps/api/.env.example apps/api/.env
# Replace deployment placeholders.
just api-dev
```

Never commit `apps/api/.env`. The example file contains placeholders, not usable credentials.

Set `ENV_FILE` to load another file instead; startup fails if it does not exist. `apps/api/.env.dev`, used by `just api-dev-no-mail`, turns email verification off for local development and must not be used in production.

## Environment reference

### Listener, database and public URL

| Variable                   | Example                   | Purpose                                                                                                                                |
| -------------------------- | ------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `DATABASE_URL`             | `sqlite://./mnemosyne.db` | SQLx SQLite connection URL; relative paths resolve from the process working directory (`apps/api` for the documented startup commands) |
| `HOST`                     | `127.0.0.1`               | Listener interface; use an externally reachable interface only when appropriate                                                        |
| `PORT`                     | `4100`                    | Listener TCP port                                                                                                                      |
| `PUBLIC_URL`               | `https://api.example.com` | Canonical external HTTP(S) origin used in verification/reset links; request Host/Origin headers are not used                           |
| `TRUSTED_PROXY_CIDRS`      | `127.0.0.1/32`            | Comma-separated proxy source ranges allowed to supply forwarded client IPs; empty disables forwarded-header trust                      |
| `DATABASE_BUSY_TIMEOUT_MS` | `5000`                    | SQLite lock wait timeout in milliseconds                                                                                               |

SQLite runs with foreign keys, WAL journaling and the configured busy timeout. Migrations run at startup. To run only migrations:

```sh
cd apps/api
cargo run --bin migrate
```

### Token lifetimes

| Variable                               | Example   | Unit    |
| -------------------------------------- | --------- | ------- |
| `ACCESS_TOKEN_TTL_SECONDS`             | `900`     | Seconds |
| `REFRESH_TOKEN_TTL_SECONDS`            | `2592000` | Seconds |
| `EMAIL_VERIFICATION_TOKEN_TTL_SECONDS` | `86400`   | Seconds |
| `PASSWORD_RESET_TOKEN_TTL_SECONDS`     | `3600`    | Seconds |

All tokens are opaque random values and only their hashes are stored. Changing lifetimes affects newly issued tokens; existing database expiry timestamps are not rewritten.

### SMTP and email verification

| Variable                      | Example              | Purpose                                                                                            |
| ----------------------------- | -------------------- | -------------------------------------------------------------------------------------------------- |
| `EMAIL_VERIFICATION_REQUIRED` | `true`               | Require verification before login; registration returns `202` without a session                    |
| `SMTP_HOST`                   | `smtp.example.com`   | SMTP relay hostname                                                                                |
| `SMTP_PORT`                   | `465`                | SMTP relay port                                                                                    |
| `SMTP_USERNAME`               | `mailer@example.com` | SMTP authentication username                                                                       |
| `SMTP_PASSWORD`               | `replace-me`         | SMTP secret; supply through deployment secret management                                           |
| `SMTP_FROM_EMAIL`             | `mailer@example.com` | Sender address                                                                                     |
| `SMTP_FROM_NAME`              | `Mnemosyne`          | Sender display name                                                                                |
| `SMTP_SECURITY`               | `tls`                | `tls` for implicit TLS, `starttls` for required STARTTLS, or `none` for a trusted local test relay |

Typical implicit-TLS service uses port `465`; STARTTLS commonly uses `587`. Do not use `none` for credentials sent over an untrusted network. Verification/reset links use `PUBLIC_URL`, so it must be reachable by the recipient.

### Request and sync limits

| Variable                    | Example   | Purpose                                    |
| --------------------------- | --------- | ------------------------------------------ |
| `REQUEST_BODY_LIMIT_BYTES`  | `1048576` | Maximum JSON body size                     |
| `SYNC_MAX_BATCH_SIZE`       | `100`     | Maximum changes per push                   |
| `SYNC_MAX_CIPHERTEXT_BYTES` | `524288`  | Maximum decoded ciphertext size per change |
| `SYNC_DEFAULT_PULL_LIMIT`   | `100`     | Pull page size when omitted                |
| `SYNC_MAX_PULL_LIMIT`       | `500`     | Maximum accepted pull page size            |

### Rate limits and logging

| Variable                         | Example | Purpose                            |
| -------------------------------- | ------- | ---------------------------------- |
| `AUTH_RATE_LIMIT_REQUESTS`       | `10`    | Auth requests per client-IP window |
| `AUTH_RATE_LIMIT_WINDOW_SECONDS` | `60`    | Auth fixed-window duration         |
| `SYNC_RATE_LIMIT_REQUESTS`       | `120`   | Sync requests per client-IP window |
| `SYNC_RATE_LIMIT_WINDOW_SECONDS` | `60`    | Sync fixed-window duration         |
| `RUST_LOG`                       | `info`  | Tracing filter                     |

Exhausted limits return `429 RATE_LIMITED` and `Retry-After` in seconds. Counters are process-local and in memory. Run one API instance or enforce a shared limit at the proxy before scaling horizontally. Do not enable request-body or header logging: credentials, tokens and ciphertext must not enter logs.

## Container deployment

Every release publishes the image `ghcr.io/novexone/mnemosyne-api` with a version tag and `latest`. The repository is private, so a server must log in first with a token that has `read:packages`:

```sh
echo "$TOKEN" | docker login ghcr.io -u novexone --password-stdin
```

Copy `apps/api/compose.yaml` to the server, create a `.env` next to it from `.env.example`, then start it:

```sh
docker compose up -d
curl http://127.0.0.1:4100/health/ready
```

The database lives in the `data` volume. The port is published on loopback only, so a tunnel or reverse proxy has to provide the public HTTPS origin. With a proxy, set `TRUSTED_PROXY_CIDRS` to the source address the API sees, which inside Docker is the bridge network rather than loopback.

To update, run `docker compose pull && docker compose up -d`.

## Release artifacts

`.github/workflows/deliver.yml` runs after each release and adds a macOS disk image and an Android APK to the GitHub release, and pushes the API image. To build an existing release again:

```sh
gh workflow run deliver.yml -f version=1.0.0
```

The disk image is unsigned, so macOS warns on first launch. The APK is signed with the debug key until `apps/mobile/android/app/build.gradle.kts` has a release key, which is fine for installing directly but not for the Play Store.

## Cloudflare Tunnel

No Cloudflare-specific SDK is required. Configure the tunnel's public hostname to forward to the API listener. For a local `cloudflared` process and `HOST=127.0.0.1`, `PORT=4100`, the local origin is:

```text
http://127.0.0.1:4100
```

Set the external API origin:

```dotenv
PUBLIC_URL=https://api.example.com
TRUSTED_PROXY_CIDRS=127.0.0.1/32
```

The trusted range describes the **proxy's source address as observed by the API**, not Cloudflare's public client addresses. A local tunnel commonly connects from loopback; use the addresses appropriate to the actual deployment.

Only requests from trusted proxy ranges may use `CF-Connecting-IP` or the first `X-Forwarded-For` entry for rate-limit identity. Other clients cannot spoof these headers to bypass limits. Restrict origin networking so direct clients cannot bypass Cloudflare, and keep external traffic on HTTPS.

## Health checks

- `GET /health/live` returns `{"status":"ok"}` when the process can answer.
- `GET /health/ready` also executes a database query and returns the same body on success.

Both endpoints are unauthenticated. Use readiness for deployment probes and liveness for process supervision.

## SQLite backup and restore

Use SQLite's online backup operation while the server is running. Do not copy only the main database file while WAL writes may be active:

```sh
sqlite3 apps/api/mnemosyne.db ".backup 'apps/api/mnemosyne-backup.db'"
```

Restrict backup access and encrypt backup storage: account metadata and encrypted learning records remain sensitive. Test restoration regularly and retain the matching WAL data when using another file-level backup strategy. Automated off-site backups are not included.

## Operational boundaries

- The current limiter and SQLite deployment target a single API process.
- The server does not store plaintext learning content or content-encryption keys, but metadata remains visible.
- Password reset does not recover encrypted content if the client has lost its key.
- Media sync, automated off-site backup and desktop-client integration are separate work.

Use `just api-check` for API formatting, Clippy and tests, or `just check` for all desktop and API checks.
