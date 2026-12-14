# MCP server (desktop)

Status: implemented in `apps/desktop/src-tauri/src/mcp/`.

## Goal

Let an MCP client such as Claude manage the user's library while the desktop app is running: decks, folders, notes and cards, and read what is due.

## Decisions

- **Transport:** Streamable HTTP on `127.0.0.1`, served by the running app with the official Rust SDK (`rmcp`). No second process opens the SQLite file, so the UI, sync and the server share the one `Db` that Tauri already manages.
- **Off by default.** A switch in the settings starts and stops the server. The port is configurable and defaults to 4723.
- **Deleting is a second switch,** off by default: without it the delete tools are not even listed.
- **Authentication:** a random bearer token, created on first use, kept in the keychain item owned by `secrets.rs` and shown once in the settings together with a ready-to-copy client configuration. Requests without it get 401. The `Host` and `Origin` headers are checked against loopback names to block DNS rebinding.
- **Rights:** full library management, as requested.
- **UI refresh:** every write emits a `library-changed` event so open windows reload.

## Tools

Each tool calls the same `Db` method as the matching Tauri command; no logic is duplicated.

| Tool | Kind | Backing method |
| --- | --- | --- |
| `list_decks`, `list_folders` | read | `list_decks`, `list_folders` |
| `list_notes` (deck, query) | read | `list_notes` |
| `get_review_queue` (deck) | read | `review_queue` |
| `get_dashboard` | read | `dashboard` |
| `create_deck`, `update_deck` | write | `create_deck`, `update_deck` |
| `create_folder`, `update_folder`, `move_folder` | write | folders module |
| `create_notes`, `update_note` | write | `create_notes`, `update_note` |
| `delete_note`, `delete_deck`, `delete_folder` | destructive | `delete_*` |

## Out of scope

Recording reviews or scores (the user's own learning signal; review logs stay immutable), settings, the AI key, account and sync, media import, APKG import and CSV export, and anything under `secrets.rs`.

## Risks and mitigations

- A client can delete decks, which removes their cards. Destructive tools carry the MCP `destructiveHint` annotation and are only offered while the deleting switch is on.
- The token grants full library access. It lives only in the keychain, can be regenerated in the settings, and the server listens on loopback only.
- Concurrent edits: all calls go through the existing `Mutex<Db>`, so they serialize with UI actions.

## Acceptance criteria

1. With the switch off, nothing listens on the port.
2. With it on, a request without a valid token returns 401, and one with a foreign `Host` is rejected.
3. Every tool in the table works from an MCP client and from a Rust integration test against a temporary database.
4. A note created through MCP appears in the open UI without a restart.
5. The new dependencies are `rmcp`, `axum`, `tokio`, `tokio-util` and `schemars`; `just rust-check` and `just test` pass.
