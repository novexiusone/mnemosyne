# Authentication and devices

All authentication routes are prefixed with `/v1/auth`. Email addresses are trimmed and normalized to lowercase. Passwords must contain 12–128 bytes. Device names must contain 1–100 bytes after trimming.

## Register an account

`POST /v1/auth/register`

```json
{
  "email": "person@example.com",
  "password": "a-long-unique-password",
  "deviceName": "Desktop"
}
```

When `EMAIL_VERIFICATION_REQUIRED=false`, the response is `201 Created` and includes the first device and session. When verification is required, the response is `202 Accepted`, no session is created, and the server sends a verification email:

```json
{
  "message": "Check your email to verify the account"
}
```

With required verification, registering an already-used email returns the same `202` response, so the answer does not reveal whether an account exists. An unverified account gets a new verification email; a verified account gets a notice that someone tried to register its address. Without required verification, an already-used email returns `409` with `EMAIL_ALREADY_REGISTERED`.

All emails are sent in the background. Delivery failures are logged and never change the response; an account whose verification email failed can request another one.

### Session response

Login, refresh and registration without required verification return this shape:

```json
{
  "user": {
    "id": "8e1f33b7-3df0-4c56-a1b2-c96a579bc1f9",
    "email": "person@example.com",
    "emailVerified": true
  },
  "device": {
    "id": "57b88f53-09c8-4fd6-a6f2-bb6591ef95d4",
    "name": "Desktop",
    "createdAt": 1762117200000,
    "lastUsedAt": 1762117200000,
    "isCurrent": true
  },
  "accessToken": "opaque-access-token",
  "accessTokenExpiresAt": 1762118100000,
  "refreshToken": "opaque-refresh-token"
}
```

## Log in from a device

`POST /v1/auth/login`

The request matches registration. Each login creates a new device and session family. The response is `200 OK` with a session response.

Invalid credentials return `401` with `UNAUTHORIZED`. Unknown emails take the same password-hashing time as known ones. If verification is mandatory and the account is unverified, login returns `403` with `EMAIL_NOT_VERIFIED`.

## Refresh a session

`POST /v1/auth/refresh`

```json
{
  "refreshToken": "opaque-refresh-token"
}
```

A successful `200` response contains a new access token and a new refresh token. The old refresh token is consumed atomically.

Always replace both stored tokens. If a consumed token is used again, the server revokes the entire session family and returns `401`; clients must discard the local session and log in again.

## Log out

`POST /v1/auth/logout`

Send the current access token as a bearer token. The response is `204 No Content`. Logout revokes the whole device, because every login creates its own device; it disappears from the device list. Repeating logout with the same known token remains `204`; an unknown token returns `401`.

## Verify an email

### Request another email

`POST /v1/auth/email-verification/resend`

```json
{
  "email": "person@example.com"
}
```

The response is always `202 Accepted`, whether the account exists or not. A message is sent only for an existing, unverified account. Requesting a new message invalidates earlier unused verification tokens for that account.

### Consume a token

The verification email links to `GET /v1/auth/email-verification/confirm?token=…` under `PUBLIC_URL`. Opening it in a browser verifies the email and answers in plain text (`200`, or `400` for an invalid or expired link). Clients can also confirm with JSON:

`POST /v1/auth/email-verification/confirm`

```json
{
  "token": "token-from-the-email-link"
}
```

Success returns `200 OK`:

```json
{
  "message": "Email verified"
}
```

Verification tokens expire after `EMAIL_VERIFICATION_TOKEN_TTL_SECONDS`, are stored hashed and can be consumed once. Expired, unknown or consumed tokens return `401`.

## Reset a password

### Request an email

`POST /v1/auth/password-reset/request`

```json
{
  "email": "person@example.com"
}
```

The response is always `202 Accepted`, whether the account exists or not. This prevents the response body from revealing account membership. For an existing account, the email contains a reset code to enter in the app; the API serves no web pages. Requesting a new reset invalidates earlier unused reset codes.

### Consume a code

`POST /v1/auth/password-reset/confirm`

```json
{
  "token": "code-from-the-email",
  "newPassword": "another-long-unique-password"
}
```

Success returns `200 OK`, updates the Argon2id password hash and revokes all sessions for the account. It also removes the wrapped content key; see [Password and content key](#password-and-content-key).

A reset token expires after `PASSWORD_RESET_TOKEN_TTL_SECONDS` and can be consumed once. Clients must log in again after a reset.

## List devices

`GET /v1/devices`

Requires an access token. Active devices are ordered by creation time and ID. Revoked devices are omitted.

```json
{
  "devices": [
    {
      "id": "57b88f53-09c8-4fd6-a6f2-bb6591ef95d4",
      "name": "Desktop",
      "createdAt": 1762117200000,
      "lastUsedAt": 1762117200000,
      "isCurrent": true
    }
  ]
}
```

## Revoke a device

`DELETE /v1/devices/{deviceId}`

Requires an access token. The device ID is scoped to the authenticated account. Revocation marks the device and all its session families revoked, so both its access and refresh tokens stop working.

The response is `204 No Content`. Repeating the operation is idempotent; an ID that does not belong to the account returns `404` with `DEVICE_NOT_FOUND`. Clients should also discard local credentials for a revoked device.

## Password and content key

Clients never send the user's password. They derive 64 bytes from it with Argon2id (19 MiB, 2 iterations, parallelism 1; the salt is the SHA-256 of `mnemosyne-password-v1\n` plus the normalized email). The first 32 bytes, in unpadded base64url, are sent in every `password` field of this API. The last 32 bytes wrap a random content key with XChaCha20-Poly1305 and stay on the device, so the server can decrypt nothing. Its only attack on the data is guessing the password offline, so the password's strength protects the data.

`GET /v1/account/content-key` returns `{"wrappedContentKey": "…"}`, or `null` if none is stored. `PUT /v1/account/content-key` with the same body stores the first wrapped key (`204`); a later one returns `409` with `CONTENT_KEY_EXISTS`. The value is the unpadded base64url encoding of nonce, ciphertext and tag, 72 bytes in total.

A password reset removes the wrapped key, because the new password cannot open it. A device that still holds the content key wraps it again at its next login. If no device holds it, the encrypted data can no longer be read.

## Change the password

`POST /v1/account/password`

```json
{
  "currentPassword": "a-long-unique-password",
  "newPassword": "another-long-unique-password",
  "wrappedContentKey": "content-key-wrapped-with-the-new-password"
}
```

Requires an access token. Success returns `204 No Content`, replaces the wrapped key and signs out every other device; the current device stays signed in. A wrong current password returns `403` with `INVALID_PASSWORD`.

## Delete the account

`POST /v1/account/delete`

```json
{
  "password": "a-long-unique-password"
}
```

Requires an access token. Success returns `204 No Content` and permanently deletes the account with all devices, sessions, recovery tokens and encrypted sync data. A wrong password returns `403` with `INVALID_PASSWORD`.

## Housekeeping

Once an hour, the server deletes sessions whose refresh token expired, devices left without sessions, used or expired recovery tokens and push receipts older than 30 days. `lastUsedAt` is updated at most once per minute per device.
