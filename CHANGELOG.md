## [1.2.1](https://github.com/novexiusone/mnemosyne/compare/v1.2.0...v1.2.1) (2026-11-11)


### Bug Fixes

* **mobile:** refresh the conflict list after resolving ([7aa29aa](https://github.com/novexiusone/mnemosyne/commit/7aa29aaa4c849b1467aabb67f6daf870dc474804))
* **mobile:** stop sync conflicts from cascading ([9bee75b](https://github.com/novexiusone/mnemosyne/commit/9bee75b72d1694e3f2e4b3383caa62b21702fb13))

# [1.2.0](https://github.com/novexone/mnemosyne/compare/v1.1.0...v1.2.0) (2026-11-06)


### Features

* expand the deck icon and emoji catalog ([dc3c296](https://github.com/novexone/mnemosyne/commit/dc3c296e6db4148bbfd7cf671a50205148881761))
* **mobile:** add English with a language setting ([c1d53bf](https://github.com/novexone/mnemosyne/commit/c1d53bf2b82c52a5fe63f1b73bd86afc4e103f6b))

# [1.1.0](https://github.com/novexone/mnemosyne/compare/v1.0.2...v1.1.0) (2026-11-06)


### Features

* **mobile:** show folders and decks in one list with icons ([6a02a51](https://github.com/novexone/mnemosyne/commit/6a02a5173495461bbc6b0709bf9a4c74bb264745))

## [1.0.2](https://github.com/novexone/mnemosyne/compare/v1.0.1...v1.0.2) (2026-11-06)


### Bug Fixes

* **mobile:** keep syncing review logs whose card never synced ([0988fa3](https://github.com/novexone/mnemosyne/commit/0988fa3fa4e50d7f57d88dba2a26e69e9f21de10))

## [1.0.1](https://github.com/novexone/mnemosyne/compare/v1.0.0...v1.0.1) (2026-11-06)


### Bug Fixes

* **desktop:** bundle the notification sidecar on macOS only ([c4c39dc](https://github.com/novexone/mnemosyne/commit/c4c39dc664abf543267d2fbfb92ed1561fe66f11))

# 1.0.0 (2026-11-06)


### Features

* add Mnemosyne desktop app, Android app and sync API ([4ecf28d](https://github.com/novexone/mnemosyne/commit/4ecf28d98a94b78d763ccbc4cc9c41e150ac89fc))

# Changelog

All notable changes are documented here. Releases use semantic versioning and Conventional Commits.

## Unreleased

### Added

- Local Tauri desktop app with decks, Markdown and Cloze cards, FSRS-7 reviews, daily limits and immutable review logs.
- Dashboard statistics, review heatmap, Anki import, CSV export and reviewable AI card drafts.
- npm workspace layout with the desktop app under `apps/desktop/`.
- Root `justfile` as the shared entry point for local and CI checks.
- German and English interface languages, centralized appearance settings and the supplied light/dark app icons.
- Opt-in local review reminders with a 24-hour digest, daily time and weekend controls, duplicate-safe scheduling and a review deep link.
- Native macOS notification sidecar and notification-response delegate.
- Arc UI component system and activity heatmap.
- Deck folders with Lucide or emoji icons, deck-to-folder assignment and persistent drag-and-drop ordering with keyboard controls.
- Reversed, type-in and image-occlusion cards, including answer rules, per-mask scheduling and local image/audio/video media.
- KaTeX math rendering in Markdown cards.
- Sync API login, automatic refresh-token rotation, keychain-only session storage and in-app registration with optional email verification.

### Changed

- Moved theme controls and import/export into Settings and removed the outer window rounding.
- Updated design tokens to match `docs/COLORS.md` and optimized the macOS icon bundle.
- Replaced folder dialogs with inline creation and editing, including an emoji/Lucide tabbed icon popover.
- Unified folders and decks in the Arc tree view, with folders as expandable nodes and decks as files at root or nested level.

### Fixed

- Reworked source-dependent AI card drafts into self-contained questions and rejected remaining source references.
- Stopped the Tauri dev rebuild loop by updating the notification sidecar only when its bytes change and guarded native delegates to bundled app runs.
