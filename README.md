# SurrealDB + MCP Server (Docker)

A single Docker container running **SurrealDB v2** with persistent storage and an embedded **MCP server** for AI IDE integration (Kiro, Claude, Cursor, etc.).

The MCP server gives your AI assistant direct access to SurrealDB through tools like `query`, `select`, `create`, `update`, and more — all communicating over stdio via `docker exec`.

## Quick Start

```bash
# Clone the repo
git clone https://github.com/dmitrijslotko/surrealdb-mcp-docker.git
cd surrealdb-mcp-docker

# Create your .env from the example
cp .env.example .env

# Build and start
docker compose up -d

# Verify everything works
./scripts/test-connection.sh
```

## How It Works

```mermaid
graph LR
    subgraph "Docker Container: surrealdb-mcp"
        SDB["SurrealDB v2<br/>:8000 (internal)"]
        MCP["surrealdb-mcp-server<br/>(spawned on demand)"]
        MCP -->|"ws://localhost:8000"| SDB
    end

    subgraph "Host"
        IDE["Kiro / AI IDE"]
        Dir[("./data/<br/>local directory")]
    end

    IDE -->|"docker exec -i<br/>stdin/stdout JSON-RPC"| MCP
    SDB ---|"persistent storage<br/>(bind mount)"| Dir
```

**Architecture:**

- SurrealDB runs as the container's main process with SurrealKV persistent storage
- The MCP server is pre-installed inside the container but not always running
- When your IDE needs to talk to the database, it spawns the MCP server via `docker exec -i`, communicating over stdin/stdout (JSON-RPC)
- The MCP server connects to SurrealDB over WebSocket inside the container, executes the operation, and returns the result
- Data persists across container restarts in the `./data/` directory (bind mount)

## Prerequisites

- [Docker](https://docs.docker.com/get-docker/) (with Docker Compose)

## IDE Configuration

### Kiro

Add this to `~/.kiro/settings/mcp.json` inside the `"mcpServers"` object:

```json
"surrealdb": {
  "command": "docker",
  "args": [
    "exec", "-i",
    "-e", "SURREALDB_URL=ws://localhost:8000",
    "-e", "SURREALDB_NS=default",
    "-e", "SURREALDB_DB=default",
    "-e", "SURREALDB_USER=root",
    "-e", "SURREALDB_PASS=root",
    "surrealdb-mcp",
    "node", "/app/mcp/node_modules/surrealdb-mcp-server/build/index.js"
  ],
  "disabled": false,
  "autoApprove": ["query", "select"]
}
```

### Claude Desktop

Add to `~/Library/Application Support/Claude/claude_desktop_config.json` (macOS) or the equivalent config path:

```json
"surrealdb": {
  "command": "docker",
  "args": [
    "exec", "-i",
    "-e", "SURREALDB_URL=ws://localhost:8000",
    "-e", "SURREALDB_NS=default",
    "-e", "SURREALDB_DB=default",
    "-e", "SURREALDB_USER=root",
    "-e", "SURREALDB_PASS=root",
    "surrealdb-mcp",
    "node", "/app/mcp/node_modules/surrealdb-mcp-server/build/index.js"
  ]
}
```

### Cursor / Windsurf / Other MCP Clients

Use the same `command` and `args` pattern above. The MCP server communicates over stdio, so any client that supports stdio-based MCP servers will work.

> If you changed the credentials or namespace in `.env`, update the `-e` flags to match.

## Available MCP Tools

| Tool             | Description                                 |
| ---------------- | ------------------------------------------- |
| `query`          | Execute a raw SurrealQL query               |
| `select`         | Select records from a table (all or by ID)  |
| `create`         | Create a new record in a table              |
| `update`         | Replace a record's content                  |
| `delete`         | Delete a record by ID                       |
| `merge`          | Partial update (merge fields into a record) |
| `patch`          | Apply JSON Patch operations to a record     |
| `upsert`         | Create or update a record                   |
| `insert`         | Insert multiple records                     |
| `insertRelation` | Create a graph edge between records         |

## Configuration

Copy the example and edit `.env` to change credentials or database settings:

```bash
cp .env.example .env
```

```env
SURREALDB_USER=root
SURREALDB_PASS=root
SURREALDB_NS=default
SURREALDB_DB=default
```

After changing `.env`, rebuild and restart:

```bash
docker compose down
docker compose up -d --build
```

## Port Mapping

By default, the container maps **host port 8000** to **container port 8000**. The host port is configurable via `SURREALDB_PORT` in `.env`.

- SurrealDB HTTP API: `http://localhost:8000`
- SurrealDB WebSocket: `ws://localhost:8000`
- [Surrealist](https://surrealist.app/) UI: connect to `http://localhost:8000`

To change the host port, set `SURREALDB_PORT` in `.env`:

```env
SURREALDB_PORT=8001
```

Then restart: `docker compose down && docker compose up -d`

## Useful Commands

```bash
# Start the container
docker compose up -d

# Stop the container (data persists)
docker compose down

# View logs
docker compose logs -f

# Rebuild after Dockerfile changes
docker compose up -d --build

# Reset all data (destructive!)
docker compose down
rm -rf ./data
docker compose up -d

# Check container health
docker ps --filter name=surrealdb-mcp

# Run the test script
./scripts/test-connection.sh

# Interactive SurrealQL shell
docker exec -it surrealdb-mcp surreal sql \
  --endpoint http://localhost:8000 \
  --username root --password root \
  --namespace default --database default
```

## Data Storage

Database files are stored in the `./data/` directory (bind mount). This means:

- Data survives container restarts and rebuilds
- You can copy the `data/` folder to another machine to transfer the database
- The `data/` directory is git-ignored by default — don't commit binary DB files

To move your database to another machine, just copy the entire project directory (including `data/`).

## Project Structure

```
surrealdb-mcp-docker/
  .env.example         # Default configuration (copy to .env)
  .gitignore
  data/                # SurrealKV database files (git-ignored, created on first run)
  Dockerfile           # Multi-stage: SurrealDB binary + Node.js + MCP server
  docker-compose.yml   # Service definition with bind mount storage
  init.surql           # Namespace/database/user initialization
  LICENSE              # MIT
  README.md
  scripts/
    test-connection.sh # Validates SurrealDB + MCP connectivity
```

## Technical Notes

- **SurrealDB v2.x** is used because the MCP server's JS SDK (`surrealdb@1.3.2`) only supports versions `< 3.0.0`
- The Dockerfile uses a **multi-stage build**: the SurrealDB binary is copied from the official `surrealdb/surrealdb:v2` image into `node:20-slim` (Debian). This is necessary because the official SurrealDB image is Wolfi/distroless with no shell or package manager.
- `init.surql` creates namespace-level and database-level users because the MCP server authenticates with namespace+database scope (not root scope)
- The MCP server communicates over **stdio** (stdin/stdout JSON-RPC), so `docker exec -i` is used to attach to the process

## Troubleshooting

**Container keeps restarting:**

```bash
docker compose logs --tail 20
```

Common causes: port conflict, corrupt data (fix: `docker compose down && rm -rf ./data && docker compose up -d`).

**MCP server can't authenticate:**
Make sure the credentials in your IDE's MCP config match the `.env` file. If you changed credentials after initial setup, reset the data: `docker compose down && rm -rf ./data && docker compose up -d`.

**Port already in use:**
Change the host port in `docker-compose.yml` and update the test script and IDE config accordingly.

**"Container not found" in IDE:**
The container must be running. Start it with `docker compose up -d`.

## License

[MIT](LICENSE)
