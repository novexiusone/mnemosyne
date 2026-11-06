# Spec: identity

## Objective

Provide account and device authentication for the Mnemosyne sync API in `apps/api`. A user can register, verify their email, sign in from a device, renew a session, reset a forgotten password, sign out and revoke another device. Passwords and bearer tokens are never stored in plaintext.

### API contract

All routes use JSON and the `/v1` prefix. Successful responses use the documented resource shape; failures use `{ "error": { "code": "MACHINE_READABLE_CODE", "message": "Human-readable message" } }` without internal details.

- `POST /v1/auth/register`: accepts `email`, `password` and `deviceName`; normalizes email, enforces password and input limits and creates the account. If verification is required it returns `202` and sends a verification email; otherwise it returns `201` with the first device and session.
- `POST /v1/auth/login`: accepts the same credentials and returns `user`, `device`, `accessToken`, `accessTokenExpiresAt` and `refreshToken`. Invalid credentials use a generic error; unverified accounts cannot obtain a session when verification is required.
- `POST /v1/auth/refresh`: accepts `refreshToken`, atomically consumes it and returns a new token pair. Reusing a consumed token revokes its session family and returns `401`.
- `POST /v1/auth/logout`: requires a bearer access token and revokes the current session; repeated logout is idempotent.
- `POST /v1/auth/email-verification/confirm`: consumes a single-use verification token and marks the matching account verified.
- `POST /v1/auth/email-verification/resend`: accepts an email and returns the same generic `202` response whether or not the account exists.
- `POST /v1/auth/password-reset/request`: accepts an email, sends a single-use reset link when appropriate and always returns the same generic `202` response.
- `POST /v1/auth/password-reset/confirm`: consumes a reset token, updates the password and revokes all existing sessions for that user. The response warns that resetting the login password does not recover a lost content-encryption key.
- `GET /v1/devices`: requires authentication and returns the user's devices with id, name, creation and last-used timestamps, and `isCurrent`.
- `DELETE /v1/devices/{deviceId}`: requires authentication and revokes all sessions for that device. It is scoped to the authenticated user and repeated revocation is idempotent.

Access, refresh, verification and reset tokens are high-entropy opaque tokens. Only SHA-256 token hashes are persisted. Refresh tokens rotate on every refresh; verification and reset tokens are single-use and expire. Passwords use Argon2id with a per-password random salt. Token expiration is checked on every use. Email links use `PUBLIC_URL`, never the request's Host or Origin header.

## Deployment Configuration

Every deployment-specific value is supplied through environment variables. Development loads `apps/api/.env`; production uses the process environment. Startup validates all values and fails with a configuration error if required values are missing or invalid. There are no hardcoded production hosts, credentials, token lifetimes or deployment limits.

- Server/database: `DATABASE_URL`, `HOST`, `PORT`, `DATABASE_BUSY_TIMEOUT_MS`.
- Public deployment: `PUBLIC_URL` (for example `https://api.example.com`) and `TRUSTED_PROXY_CIDRS` for explicitly trusted Cloudflare/reverse-proxy addresses. Forwarded client-IP headers are ignored from every other source.
- Tokens: `ACCESS_TOKEN_TTL_SECONDS`, `REFRESH_TOKEN_TTL_SECONDS`, `EMAIL_VERIFICATION_TOKEN_TTL_SECONDS`, `PASSWORD_RESET_TOKEN_TTL_SECONDS`.
- Email: `EMAIL_VERIFICATION_REQUIRED`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_FROM_EMAIL`, `SMTP_FROM_NAME`, `SMTP_SECURITY`.
- Request/sync limits: `REQUEST_BODY_LIMIT_BYTES`, `SYNC_MAX_BATCH_SIZE`, `SYNC_MAX_CIPHERTEXT_BYTES`, `SYNC_DEFAULT_PULL_LIMIT`, `SYNC_MAX_PULL_LIMIT`.
- Rate limits: `AUTH_RATE_LIMIT_REQUESTS`, `AUTH_RATE_LIMIT_WINDOW_SECONDS`, `SYNC_RATE_LIMIT_REQUESTS`, `SYNC_RATE_LIMIT_WINDOW_SECONDS`.
- Logging: `RUST_LOG`; credentials, tokens, request bodies and ciphertext are never logged.

`apps/api/.env.example` contains documented placeholders, including `DATABASE_URL=sqlite://./mnemosyne.db`, `PUBLIC_URL=https://api.example.com` and SMTP placeholders. Real `.env` files and SQLite database files are gitignored. Cloudflare Tunnel needs no vendor-specific SDK: it forwards HTTPS traffic to the configured `HOST`/`PORT`, while `PUBLIC_URL` is the canonical external origin.

## Tech Stack

- Rust 2021, matching the desktop backend's minimum Rust version.
- Axum HTTP server and Serde JSON DTOs with camelCase field names.
- SQLx with SQLite, migrations and runtime-checked queries.
- Argon2id for passwords and cryptographically secure random tokens.
- SMTP over the configured TLS mode; test doubles replace email delivery in automated tests.
- Tokio async runtime; no JavaScript dependencies.

## Commands

- Configure: `cp apps/api/.env.example apps/api/.env`, then replace every deployment placeholder.
- Migrate: `cargo run --manifest-path apps/api/Cargo.toml --bin migrate`.
- Develop: `cargo run --manifest-path apps/api/Cargo.toml`.
- Test: `cargo test --manifest-path apps/api/Cargo.toml`.
- Lint: `cargo clippy --manifest-path apps/api/Cargo.toml --all-targets -- -D warnings`.
- Format check: `cargo fmt --check --manifest-path apps/api/Cargo.toml`.

## Project Structure

- `apps/api/src/config.rs`: environment loading and startup validation.
- `apps/api/src/main.rs`: configuration and server startup.
- `apps/api/src/routes/`: thin HTTP handlers and input validation.
- `apps/api/src/auth/`: password, token, session and account-recovery domain logic.
- `apps/api/src/email/`: SMTP transport and public-URL email links.
- `apps/api/src/db/`: migrations and transactional persistence.
- `apps/api/tests/`: HTTP and SQLite integration tests using temporary databases and injected configuration.
- `apps/api/.env.example`: documented non-secret configuration.

## Code Style

```rust
async fn refresh(
    State(state): State<AppState>,
    Json(input): Json<RefreshInput>,
) -> Result<Json<SessionResponse>, ApiError> {
    let session = state.sessions.refresh(input.refresh_token).await?;
    Ok(Json(session))
}
```

Handlers translate validated input into domain calls. Persistence owns transactions; route handlers contain no SQL or password/token algorithms. Public modules expose typed DTOs rather than database rows. Configuration is injected into services rather than read ad hoc throughout the code.

## Testing Strategy

Use Rust unit tests for configuration and password/token primitives and Axum integration tests with isolated temporary SQLite databases for complete HTTP flows. Cover registration/login, malformed input, duplicate accounts, email verification, generic resend/reset responses, reset session revocation, expired/revoked access, refresh rotation, refresh replay, logout, device listing/revocation and cross-user isolation. Tests verify generated links use `PUBLIC_URL`, forwarded IPs require a trusted proxy and missing/invalid environment values fail startup. Security-sensitive concurrency tests prove that refresh and reset tokens succeed only once.

## Boundaries

- Always: validate external input and environment values, use generic authentication/recovery errors, hash passwords/tokens, run auth integration tests and keep secrets out of logs.
- Ask first: add third-party identity providers, JWTs or a production database other than SQLite.
- Never: commit `.env`, hardcode deployment credentials/URLs, store plaintext credentials/tokens, trust arbitrary forwarded headers, or weaken replay/revocation checks to make tests easier.

## Success Criteria

1. All identity endpoints work against a fresh SQLite database configured through environment variables.
2. SQLite contains Argon2id password hashes and token hashes, never plaintext credentials or bearer tokens.
3. A refresh, verification or reset token cannot be used twice; refresh replay revokes the affected session family.
4. Logging out, revoking a device or resetting a password invalidates the intended sessions without affecting another user.
5. Verification/reset emails use SMTP configuration and `PUBLIC_URL`; no deployment value or secret requires a source-code change.
6. Authentication, device, email and configuration integration tests, formatting and Clippy pass.

## Open Questions

- Recovery-key generation and encryption-key handling are client responsibilities and are specified only as encrypted-sync metadata boundaries. Password reset explicitly does not recover lost encrypted content keys.
