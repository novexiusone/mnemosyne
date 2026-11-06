# Capability Map: Mnemosyne Sync Server

| Module id        | Responsibility                                                                                         | Depends on |
| ---------------- | ------------------------------------------------------------------------------------------------------ | ---------- |
| `identity`       | Accounts, password hashing, sessions, device revocation, email verification and password reset         | —          |
| `encrypted-sync` | Client-encrypted records, idempotent pushes, incremental pulls, deletion markers and version conflicts | `identity` |

Build order: `identity` → `encrypted-sync`

The server lives in `apps/api`. All deployment-specific settings, including SQLite, public URL, SMTP credentials, token lifetimes and limits, come from environment variables. `apps/api/.env.example` documents them without containing secrets. Cross-cutting request validation, consistent errors, rate limits, health checks and structured logging belong to the module that exposes them.
