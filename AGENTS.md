# Mnemosyne

Local Tauri 2 desktop app with React/TypeScript, Arc UI (uiarc.dev), SQLite and ts-fsrs (FSRS-7), plus a Flutter Android backend. The desktop and root tooling use npm workspaces; the mobile app uses Flutter/Dart Pub.

## Structure

- `apps/desktop/src/`: React UI, organized by feature; Arc UI components are installed with `npx shadcn@latest add @uiarc/<id>` into `components/arc/` and are not edited by hand, except for optional label props that make their fixed English text translatable, which a reinstall would overwrite; the app theme maps Arc tokens in `index.css`.
- `apps/desktop/src/lib/tauri.ts`: typed invoke calls and shared DTOs.
- `apps/desktop/src/lib/scheduler.ts`: the only frontend location for FSRS calculations.
- `apps/desktop/src-tauri/src/commands/`: thin Tauri command handlers, split by domain.
- `apps/desktop/src-tauri/src/db/`: SQLite migrations and transactional persistence, split by domain; deck folders and positions live in `decks.rs` and `folders.rs`.
- `apps/desktop/src-tauri/src/anki.rs`: local APKG import.
- `apps/desktop/src-tauri/src/ai.rs`: the only AI workflow for card generation.
- `apps/desktop/src-tauri/src/notifications/`: duplicate-safe reminder planning, synchronization and platform execution.
- `apps/desktop/src-tauri/native/`: macOS notification sidecar and notification-response delegate, compiled by `build.rs`.
- `apps/desktop/src/features/notifications/`: deep-link handling.
- `apps/desktop/src/features/account/`: welcome screen and the connection state (signed in, offline or undecided).
- `apps/desktop/src/features/cards/` and `apps/desktop/src/features/media/`: card editor, including the CodeMirror source fields in `editor/` that show and store Markdown plus inline HTML for underline, highlight and color, and local media selection.
- `apps/desktop/src-tauri/src/media.rs`: media storage; PNG and JPEG become WebP on import.
- `apps/desktop/src-tauri/src/secrets.rs`: the only keychain access; one item, read once per launch.
- `apps/desktop/src-tauri/src/sync/library.rs` and `db/library_sync.rs`: encrypted sync of decks, folders, notes, cards and review logs, wire-compatible with the mobile app.
- `apps/desktop/src-tauri/src/auth.rs`: Sync API registration and sessions, refresh rotation and keychain-only token storage; command handlers live in `commands/auth.rs`.
- `apps/api/`: standalone Rust/Axum sync API with SQLx SQLite migrations, environment-based deployment configuration, SMTP account recovery and client-encrypted sync records; it serves no web pages.
- `apps/mobile/`: UI-free Flutter Android backend with typed Dart DTOs, SQLite, FSRS-7, secure identity and encrypted synchronization; its frontend contract and scope are documented in `apps/mobile/SPEC.md`.
- `docs/`: project documentation and backlog; `docs/design.md` holds the design guidelines every UI change follows.
- Root: commitlint, Husky, semantic-release, `justfile`, CI and shared release scripts.

## Commands

Use the root `justfile` for all project commands:

- `just dev`: Vite web frontend.
- `just tauri-dev`: desktop app.
- `just api-dev`: standalone sync API; requires `apps/api/.env` or equivalent environment variables.
- `just api-dev-no-mail`: sync API with `apps/api/.env.dev`: no email verification, reachable from the whole network, separate database.
- `just lint`, `just build`: frontend checks.
- `just rust-check`: desktop and API Rust formatting and Clippy.
- `just test`: desktop and API Rust tests.
- `just api-rust-check`, `just api-test`, `just api-check`: API-only checks.
- `just mobile-test`, `just mobile-check`: mobile backend tests, Dart analysis and formatting.
- `just mobile-build`: debug Android APK build.
- `just check`: everything CI runs.
- `just format`: format repository files.
- `just bundle`: production desktop bundle.

## Language

Everything is written in English: code, identifiers, comments, commit messages, PR titles and descriptions, documentation, error messages and log output. UI strings are the only exception and follow the app's localization.

## Code organization

- One module, one responsibility. A file has a single reason to change; split it when it mixes unrelated concerns.
- As a rule of thumb, review any file over roughly 300 lines for mixed responsibilities. Do not split by line count alone: a cohesive file is better than many fragments that only make sense together.
- Group by feature, not by technical type. Frontend feature code (components, hooks, helpers) lives in `src/features/<feature>/`; `src/pages/` only composes features into screens.
- Backend: Tauri command handlers live in `src-tauri/src/commands/` (one file per domain, e.g. `decks`, `notes`, `reviews`) and stay thin. Persistence is split per domain under `src-tauri/src/db/` (`migrations`, `decks`, `notes`, `reviews`, `stats`). Business logic does not live in command handlers.
- Keep functions small and single-purpose. Prefer descriptive names over comments; comment only the non-obvious why, never the what.
- No dead code, commented-out code or unused dependencies.

## Conventions

Conventional Commits are enforced with commitlint. Semantic versioning, version synchronization and `CHANGELOG.md` are handled by semantic-release. Never write API keys to SQLite, logs or frontend settings; use the system keychain. Review logs are immutable and are not deleted together with cards.
