FROM rust:1-slim-bookworm AS build
WORKDIR /app
COPY Cargo.toml Cargo.lock ./
COPY migrations ./migrations
COPY src ./src
RUN cargo build --release --locked --bin mnemosyne-api

FROM debian:bookworm-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 10001 --create-home mnemosyne \
    && install -d -o mnemosyne -g mnemosyne /data
COPY --from=build /app/target/release/mnemosyne-api /usr/local/bin/mnemosyne-api
USER mnemosyne
WORKDIR /data
ENV HOST=0.0.0.0 \
    PORT=4100 \
    DATABASE_URL=sqlite:///data/mnemosyne.db
VOLUME /data
EXPOSE 4100
ENTRYPOINT ["mnemosyne-api"]
