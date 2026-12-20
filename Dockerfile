# Stage 1: compile Rust
FROM rust:1.100.1-bookworm AS rust-builder
RUN apt-get update \
    && apt-get upgrade -y \
    && apt-get install -y --no-install-recommends pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /build
COPY Cargo.toml Cargo.lock ./
COPY crates/ ./crates/
RUN cargo build --release -p ab-helpers-cli

# Stage 2: install Node bridge deps
FROM node:20-bookworm-slim AS node-setup
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 make g++ \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /bridge
COPY crates/actual/bridge/package*.json ./
RUN npm ci --omit=dev

# Stage 3: Node binary source (glibc-compatible)
FROM node:20-bookworm-slim AS node-bin

# Stage 4: runtime
FROM debian:bookworm-slim AS runner
RUN apt-get update \
    && apt-get upgrade -y \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY --from=node-bin /usr/local/bin/node /usr/local/bin/node

COPY --from=rust-builder /build/target/release/abh /usr/local/bin/abh
COPY --from=node-setup /bridge/node_modules /app/bridge/node_modules
COPY crates/actual/bridge/index.js /app/bridge/index.js
COPY crates/ab-helpers-server/configuration /usr/local/bin/configuration

ENV NODE_ENV=production
ENV ABH_ENVIRONMENT=production
ENV ABH_ACTUAL__BRIDGE_SCRIPT=/app/bridge/index.js
ENV ABH_ACTUAL__CACHE_DIR=/data

VOLUME ["/data"]

CMD ["abh", "daemon"]
