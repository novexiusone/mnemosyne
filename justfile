default: check

dev:
    npm run dev --workspace @mnemosyne/desktop

tauri-dev:
    npm run tauri dev --workspace @mnemosyne/desktop

desktop-lint:
    npm run lint --workspace @mnemosyne/desktop

desktop-build:
    npm run build --workspace @mnemosyne/desktop

desktop-rust-check:
    cargo fmt --check --manifest-path apps/desktop/src-tauri/Cargo.toml
    cargo clippy --manifest-path apps/desktop/src-tauri/Cargo.toml -- -D warnings

desktop-test:
    cargo test --manifest-path apps/desktop/src-tauri/Cargo.toml

desktop-check: desktop-lint desktop-build desktop-rust-check desktop-test

lint: desktop-lint

build: desktop-build

format:
    npx prettier --write .

rust-check: api-rust-check desktop-rust-check

test: api-test desktop-test

api-dev:
    cd apps/api && cargo run

api-dev-no-mail:
    cd apps/api && ENV_FILE=.env.dev cargo run

api-rust-check:
    cargo fmt --check --manifest-path apps/api/Cargo.toml
    cargo clippy --manifest-path apps/api/Cargo.toml --all-targets -- -D warnings

api-test:
    cargo test --manifest-path apps/api/Cargo.toml

api-check: api-rust-check api-test

check: lint build rust-check test mobile-check

bundle:
    npm run tauri build --workspace @mnemosyne/desktop

mobile-test:
    cd apps/mobile && flutter test

mobile-check:
    dart analyze apps/mobile
    dart format --output=none --set-exit-if-changed apps/mobile/lib apps/mobile/test
    cd apps/mobile && flutter test

mobile-build:
    cd apps/mobile && flutter build apk --debug
