#!/bin/bash

CONTAINER_NAME="surrealdb-mcp"
HOST_PORT="${SURREALDB_PORT:-8000}"
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

echo "========================================="
echo " SurrealDB + MCP Server Connection Test"
echo "========================================="
echo ""

# --- Check 1: Container is running ---
echo -n "[1/3] Checking container '$CONTAINER_NAME' is running... "
if docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
  echo -e "${GREEN}OK${NC}"
else
  echo -e "${RED}FAIL${NC}"
  echo "  Container is not running. Start it with: docker compose up -d"
  exit 1
fi

# --- Check 2: SurrealDB health endpoint ---
echo -n "[2/3] Checking SurrealDB health endpoint... "
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:${HOST_PORT}/health 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ]; then
  echo -e "${GREEN}OK${NC} (HTTP $HTTP_CODE)"
else
  echo -e "${RED}FAIL${NC} (HTTP $HTTP_CODE)"
  echo "  SurrealDB is not responding on port ${HOST_PORT}."
  echo "  Check logs with: docker compose logs"
  exit 1
fi

# --- Check 3: MCP server can start and connect ---
echo -n "[3/3] Checking MCP server can connect to SurrealDB... "

MCP_ERR_FILE=$(mktemp)
MCP_OUT_FILE=$(mktemp)

# Run in background, redirect stdout and stderr to files
(echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"0.1.0"}}}'; sleep 3) | \
  docker exec -i \
    -e SURREALDB_URL=ws://localhost:8000 \
    -e SURREALDB_NS=default \
    -e SURREALDB_DB=default \
    -e SURREALDB_USER=root \
    -e SURREALDB_PASS=root \
    "$CONTAINER_NAME" \
    node /app/mcp/node_modules/surrealdb-mcp-server/build/index.js \
    >"$MCP_OUT_FILE" 2>"$MCP_ERR_FILE" &
BG_PID=$!

# Wait for the server to respond, then clean up
sleep 6
kill $BG_PID 2>/dev/null
wait $BG_PID 2>/dev/null || true

MCP_STDERR=$(cat "$MCP_ERR_FILE" 2>/dev/null)
MCP_OUTPUT=$(cat "$MCP_OUT_FILE" 2>/dev/null)
rm -f "$MCP_ERR_FILE" "$MCP_OUT_FILE"

if echo "$MCP_OUTPUT" | grep -q '"result"'; then
  echo -e "${GREEN}OK${NC}"
  echo ""
  echo -e "${GREEN}All checks passed!${NC} SurrealDB and MCP server are working."
elif echo "$MCP_STDERR" | grep -q "authentication successful"; then
  echo -e "${GREEN}OK${NC} (connected)"
  echo ""
  echo -e "${GREEN}All checks passed!${NC} SurrealDB and MCP server are working."
else
  echo -e "${RED}FAIL${NC}"
  echo "  MCP server could not connect or returned unexpected output."
  [ -n "$MCP_STDERR" ] && echo "  Log: $(echo "$MCP_STDERR" | tail -3)"
  [ -n "$MCP_OUTPUT" ] && echo "  Output: $MCP_OUTPUT"
  echo "  Check container logs: docker compose logs"
  exit 1
fi

echo ""
echo "Available MCP tools: query, select, create, update, delete, merge, patch, upsert, insert, insertRelation"
echo ""
