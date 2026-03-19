#!/bin/bash
set -e

# Clone a remote PostgreSQL database to a local Docker container.
# Useful for: testing migrations, giving SandCastle realistic test data,
# running RALPH tests against a real schema without touching prod.
#
# Usage: bash clone-db-to-local.sh [source]
#   source: "staging" (default) or "prod"
#
# Reads DATABASE_URL from .env (prod) or .env.staging (staging).
# Creates a local Postgres container and restores the dump into it.

# --- Configuration (customize per project) ---
CONTAINER_NAME="${RALPH_DB_CONTAINER:-ralph-local-postgres}"
LOCAL_PORT="${RALPH_DB_PORT:-5433}"
LOCAL_PASSWORD="${RALPH_DB_PASSWORD:-localpassword}"
LOCAL_DB="${RALPH_DB_NAME:-ralph-local}"
PG_VERSION="${RALPH_PG_VERSION:-17}"

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

SOURCE="${1:-staging}"
DUMP_FILE="/tmp/ralph-db-dump.sql"

echo -e "${YELLOW}=== Clone ${SOURCE} Database to Local Docker ===${NC}"
echo ""

# --- Load DATABASE_URL ---
ENV_FILE=".env"
if [ "$SOURCE" = "staging" ] && [ -f ".env.staging" ]; then
  ENV_FILE=".env.staging"
elif [ "$SOURCE" = "staging" ] && [ -f ".env.local" ]; then
  ENV_FILE=".env.local"
fi

if [ -f "$ENV_FILE" ]; then
  DATABASE_URL=$(grep -E '^DATABASE_URL=' "$ENV_FILE" | cut -d= -f2- | tr -d '"' | tr -d "'")
else
  echo -e "${RED}Error: $ENV_FILE not found${NC}"
  exit 1
fi

if [ -z "$DATABASE_URL" ]; then
  echo -e "${RED}Error: DATABASE_URL not found in $ENV_FILE${NC}"
  exit 1
fi

echo -e "${GREEN}Loaded DATABASE_URL from $ENV_FILE${NC}"

# --- Check Docker ---
if ! docker info > /dev/null 2>&1; then
  echo -e "${RED}Error: Docker is not running${NC}"
  exit 1
fi
echo -e "${GREEN}Docker is running${NC}"

# --- Create or start container ---
if docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
  if docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo -e "${GREEN}Container ${CONTAINER_NAME} already running${NC}"
  else
    echo -e "${YELLOW}Starting container ${CONTAINER_NAME}...${NC}"
    docker start "$CONTAINER_NAME"
    sleep 3
  fi
else
  echo -e "${YELLOW}Creating PostgreSQL ${PG_VERSION} container...${NC}"
  docker run -d \
    --name "$CONTAINER_NAME" \
    -e POSTGRES_PASSWORD="$LOCAL_PASSWORD" \
    -e POSTGRES_DB="$LOCAL_DB" \
    -p "${LOCAL_PORT}:5432" \
    "postgres:${PG_VERSION}"
  sleep 5
fi

# --- Wait for ready ---
echo -e "${YELLOW}Waiting for PostgreSQL...${NC}"
for i in {1..30}; do
  if docker exec "$CONTAINER_NAME" pg_isready -U postgres > /dev/null 2>&1; then
    echo -e "${GREEN}PostgreSQL ready${NC}"
    break
  fi
  if [ "$i" -eq 30 ]; then
    echo -e "${RED}Error: PostgreSQL did not become ready${NC}"
    exit 1
  fi
  sleep 1
done

# --- Dump remote ---
echo -e "${YELLOW}Dumping ${SOURCE} database...${NC}"
docker exec "$CONTAINER_NAME" pg_dump "$DATABASE_URL" --no-owner --no-acl > "$DUMP_FILE"
echo -e "${GREEN}Dumped to ${DUMP_FILE}${NC}"

# --- Restore locally ---
echo -e "${YELLOW}Restoring to local container...${NC}"
docker exec "$CONTAINER_NAME" psql -U postgres -c "DROP DATABASE IF EXISTS \"${LOCAL_DB}\";" 2>/dev/null || true
docker exec "$CONTAINER_NAME" psql -U postgres -c "CREATE DATABASE \"${LOCAL_DB}\";"
docker exec -i "$CONTAINER_NAME" psql -U postgres -d "$LOCAL_DB" < "$DUMP_FILE"
echo -e "${GREEN}Restored${NC}"

# --- Cleanup ---
rm -f "$DUMP_FILE"

# --- Output ---
LOCAL_URL="postgresql://postgres:${LOCAL_PASSWORD}@localhost:${LOCAL_PORT}/${LOCAL_DB}"
echo ""
echo -e "${GREEN}=== Clone Complete ===${NC}"
echo ""
echo "  Local URL: ${LOCAL_URL}"
echo ""
echo "  Use in .env.local:"
echo "    DATABASE_URL=\"${LOCAL_URL}\""
echo ""
echo "  Stop:   docker stop ${CONTAINER_NAME}"
echo "  Remove: docker rm ${CONTAINER_NAME}"
