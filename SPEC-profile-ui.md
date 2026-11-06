# Spec: profile-ui

## Objective

Extend the existing desktop account settings so a user can create a sync account directly in Mnemosyne and log in with an existing account. Login, logout, API-URL configuration, token refresh and keychain storage already exist; this feature replaces the non-functional browser-registration shortcut with an in-app registration flow.

One account/session is active per desktop installation. This task does not add multiple simultaneous local profiles or automatic encrypted synchronization.

## Tech Stack

- Existing React 19, TypeScript, react-router and Arc UI components.
- Existing Tauri commands and Rust `reqwest` client in `apps/desktop/src-tauri/src/auth.rs`.
- Existing system-keychain session storage; no tokens in React state, SQLite or web storage.
- Existing `/v1/auth/register` and `/v1/auth/login` API; no new dependencies.

## Commands

- Frontend: `just dev`.
- Desktop: `just tauri-dev`.
- API: `just api-dev`.
- Checks: `just lint`, `just build`, `just rust-check`, `just test`.
- Full verification: `just check`.

## Project Structure

- `apps/desktop/src/features/settings/account-settings.tsx`: login/registration UI and account state.
- `apps/desktop/src/features/settings/i18n.tsx`: existing localization mechanism and strings.
- `apps/desktop/src/lib/tauri.ts` and `lib/types.ts`: typed frontend command contracts.
- `apps/desktop/src-tauri/src/auth.rs`: registration request and existing secure session persistence.
- `apps/desktop/src-tauri/src/commands/auth.rs` and `lib.rs`: thin Tauri command registration.
- `docs/en/api/authentication.md`: existing API contract reference.

## Code Style

```tsx
<Button type="submit" loading={busy}>
  {t("Konto erstellen")}
</Button>
```

Follow the existing feature-local React style, Arc components and German source strings translated through `t(...)`. Arc components under `components/arc/` are not edited manually.

## Testing Strategy

Run existing Rust tests and frontend lint/build. Exercise the real desktop flow against the real API with browser/DevTools where applicable: register with valid input, handle `201` and verification-required `202`, reject mismatched passwords client-side, display API errors, log in, reload session state and log out. No new frontend test framework is introduced because the project has none.

## Boundaries

- Always: preserve keychain-only token storage, validate HTTPS except local development, disable forms while submitting and expose accessible labels/errors.
- Ask first: multiple simultaneous accounts, automatic sync, encryption-key UX or new UI dependencies.
- Never: store passwords/tokens in SQLite or web storage, log credentials, edit generated Arc components or bypass API error handling.

## Success Criteria

1. A user can switch between login and registration within Settings → Account.
2. Registration collects email, password, password confirmation and device name; mismatched or invalid input is not submitted.
3. `201` creates and securely stores the session; `202` shows the API's verification message without pretending a session exists.
4. Existing login, token refresh, logout and API-URL settings continue to work.
5. Errors are visible and forms remain keyboard accessible; no credential appears in logs or persistent frontend storage.
6. Frontend build/lint, Rust checks/tests and the real registration/login flow pass.

## Open Questions

- “Profile” is interpreted as one sync account per installation, not multiple local profiles.
- Email verification remains an external email step; no separate public web registration site is included.
