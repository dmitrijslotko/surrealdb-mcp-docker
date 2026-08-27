# Stage 1: Get the SurrealDB binary (v2.x for MCP server SDK compatibility)
FROM surrealdb/surrealdb:v2 AS surreal

# Stage 2: Build the runtime image with Node.js + SurrealDB
# Using Debian-based node image because SurrealDB binary is glibc-linked (Wolfi/chainguard base)
FROM node:20-slim

# Install curl for healthcheck and ca-certificates for SurrealDB TLS
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && \
    rm -rf /var/lib/apt/lists/*

# Copy the SurrealDB binary from the official image
COPY --from=surreal /surreal /usr/local/bin/surreal
RUN chmod +x /usr/local/bin/surreal

# Install the SurrealDB MCP server
RUN mkdir -p /app/mcp && \
    cd /app/mcp && \
    npm init -y && \
    npm install surrealdb-mcp-server@0.2.0 && \
    npm cache clean --force

# Copy the initialization script
COPY init.surql /app/init.surql

# Expose the SurrealDB HTTP/WebSocket port
EXPOSE 8000

# Data directory for SurrealKV persistent storage
VOLUME ["/data"]

# Start SurrealDB as the main process with init script
# Credentials and config are injected via environment variables
ENTRYPOINT ["sh", "-c", \
  "surreal start \
    --bind 0.0.0.0:8000 \
    --user ${SURREALDB_USER:-root} \
    --pass ${SURREALDB_PASS:-root} \
    --log info \
    --import-file /app/init.surql \
    surrealkv:///data" \
]
