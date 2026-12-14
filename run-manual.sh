#!/usr/bin/env bash
# =============================================================================
# run-manual.sh - start BookNook with PLAIN docker commands (no Docker Compose).
#
#   Needs: the 6 images booknook/<service>:1.0   (run ./build-images.sh first)
#          .env and secrets/db_password.txt       (copy them from the *.example files)
#   Stop:  ./teardown-manual.sh   (add --volumes to also delete the data)
#
# Every docker run below is followed by "#   flag -> meaning" lines in the SAME order as
# the flags, because a comment cannot sit inside a command that continues with a backslash.
# =============================================================================
set -euo pipefail          # stop on the first error, on unset variables, and on errors inside pipes
cd "$(dirname "$0")"       # always work from the folder this script lives in
ROOT=$(pwd)                # ABSOLUTE path: "-v" bind mounts need absolute paths

# ---------- settings (values from .env, with defaults) ----------
if [ -f .env ]; then set -a; . ./.env; set +a; fi     # load .env into shell variables
DB_NAME=${POSTGRES_DB:-booknook}
DB_USER=${POSTGRES_USER:-booknook}
NGINX_PORT=${NGINX_PORT:-8088}
RATE_LIMIT=${RATE_LIMIT:-120}

NET_FRONT=lab-frontend      # network 1: nginx <-> frontend
NET_BACK=lab-backend        # network 2: nginx, the 4 APIs, postgres, redis
VOL_PG=lab-pgdata           # named volume for Postgres data
VOL_REDIS=lab-redisdata     # named volume for Redis data
LABEL="lab=booknook"        # stuck on EVERYTHING we create, so teardown can find it

# Official images, pinned by digest (fetched 28 Nov 2026)
PG_IMAGE=postgres:17-alpine@sha256:f9cf3e1f0066f0eb0c48707d864f0ac5941e9ff454a072077d97a4d278d07d73
REDIS_IMAGE=redis:8-alpine@sha256:5af80107c1eeecb484a2269b80a26d12bfa6521787da4663bd9f19f60a163483

# ---------- helper: wait until a container reports "healthy" ----------
# This replaces Compose's "depends_on: condition: service_healthy".
wait_healthy() {                        # usage: wait_healthy <container> [max seconds]
  local c=$1 max=${2:-150} waited=0 status running
  while [ "$waited" -lt "$max" ]; do
    running=$(docker inspect -f '{{.State.Running}}' "$c")
    status=$(docker inspect -f '{{.State.Health.Status}}' "$c")
    [ "$status" = healthy ] && { echo "    $c is healthy (${waited}s)"; return 0; }
    [ "$running" = false ] && break     # container exited: no point waiting
    sleep 2; waited=$((waited + 2))
  done
  echo "    ERROR: $c did not become healthy (running=$running, health=$status). Last logs:"
  docker logs --tail 20 "$c" || true
  exit 1
}

# ---------- pre-flight checks ----------
echo ">>> 0. checking prerequisites"
[ -f secrets/db_password.txt ] || { echo "missing secrets/db_password.txt"; exit 1; }
for s in stats-go insights-python nginx orders-dotnet catalog-java frontend; do
  docker image inspect "booknook/$s:1.0" >/dev/null 2>&1 || { echo "missing image booknook/$s:1.0 - run ./build-images.sh"; exit 1; }
done
for c in postgres redis stats-go catalog-java orders-dotnet insights-python frontend nginx; do
  docker container inspect "$c" >/dev/null 2>&1 && { echo "a container named '$c' already exists - run ./teardown-manual.sh first"; exit 1; }
done
# One small env file shared by the two services that use Postgres (used with --env-file below)
mkdir -p env
printf 'DB_HOST=postgres\nDB_NAME=%s\nDB_USER=%s\n' "$DB_NAME" "$DB_USER" > env/db.env

# ---------- 1. networks and volumes ----------
echo ">>> 1. networks and volumes"
#   docker network create  -> make a user-defined bridge network (built-in DNS by container name)
#   --label lab=booknook   -> a sticky note for teardown
docker network create --label "$LABEL" "$NET_FRONT" >/dev/null
docker network create --label "$LABEL" "$NET_BACK"  >/dev/null
docker volume create --label "$LABEL" "$VOL_PG"     >/dev/null
docker volume create --label "$LABEL" "$VOL_REDIS"  >/dev/null

# ---------- 2. postgres ----------
echo ">>> 2. postgres"
docker run -d \
  --name postgres \
  --label "$LABEL" \
  --network "$NET_BACK" \
  --restart unless-stopped \
  --memory 256m \
  -e POSTGRES_DB="$DB_NAME" \
  -e POSTGRES_USER="$DB_USER" \
  -e POSTGRES_PASSWORD_FILE=/run/secrets/db_password \
  -v "$VOL_PG":/var/lib/postgresql/data \
  -v "$ROOT/secrets/db_password.txt":/run/secrets/db_password:ro \
  -v "$ROOT/db/init.sql":/docker-entrypoint-initdb.d/01-init.sql:ro \
  --health-cmd "pg_isready -U $DB_USER -d $DB_NAME" \
  --health-interval 5s --health-timeout 3s --health-retries 10 \
  "$PG_IMAGE" >/dev/null
#   -d                         -> detached: run in the background
#   --name postgres            -> the container's name; ALSO its DNS name on the network
#   --label lab=booknook       -> sticky note for teardown
#   --network lab-backend      -> join the backend network ONLY (the frontend can never see it)
#   --restart unless-stopped   -> restart after a crash or a Docker restart (not after "docker stop")
#   --memory 256m              -> hard memory limit: more than this and the kernel kills the container
#   -e POSTGRES_DB / _USER     -> database name and user to create on first start
#   -e POSTGRES_PASSWORD_FILE  -> "read the password from this FILE" (a path, not the password)
#   -v lab-pgdata:/var/lib/... -> NAMED volume: data survives removing the container
#   -v .../db_password.txt:...:ro -> bind mount of the secret file, :ro = read-only inside
#   -v .../init.sql:/docker-entrypoint-initdb.d/01-init.sql:ro -> tables + seed data, runs only on an EMPTY volume
#   --health-cmd ...           -> command Docker runs inside; exit 0 = healthy (official image has none built in)
#   --health-interval/-timeout/-retries -> run every 5 s, wait 3 s for an answer, 10 failures = unhealthy
#   "$PG_IMAGE"                -> image name pinned by digest; everything after it would be arguments for the program
wait_healthy postgres

# ---------- 3. redis ----------
echo ">>> 3. redis"
docker run -d \
  --name redis \
  --label "$LABEL" \
  --network "$NET_BACK" \
  --restart unless-stopped \
  --memory 128m \
  -v "$VOL_REDIS":/data \
  --health-cmd "redis-cli ping" \
  --health-interval 5s --health-timeout 3s --health-retries 10 \
  "$REDIS_IMAGE" redis-server --appendonly yes --maxmemory 64mb >/dev/null
#   -v lab-redisdata:/data     -> named volume where Redis writes its append-only file
#   (everything after the image name is the command line of the container:)
#   redis-server --appendonly yes --maxmemory 64mb -> save every write to disk; cap Redis memory at 64 MB
wait_healthy redis

# ---------- 4. stats-go ----------
echo ">>> 4. stats-go"
docker run -d \
  --name stats-go \
  --label "$LABEL" \
  --network "$NET_BACK" \
  --restart unless-stopped \
  --memory 64m \
  --read-only \
  -e REDIS_ADDR=redis:6379 \
  -e RATE_LIMIT="$RATE_LIMIT" \
  booknook/stats-go:1.0 >/dev/null
#   --read-only                -> the container's root filesystem cannot be written to (the Go binary never writes files)
#   -e REDIS_ADDR=redis:6379   -> "redis" is the container name from step 3, port 6379 is inside the network
#   -e RATE_LIMIT=120          -> max requests per IP per minute
#   (no HEALTHCHECK flags: the image already has a HEALTHCHECK baked in)
wait_healthy stats-go

# ---------- 5. catalog-java ----------
echo ">>> 5. catalog-java"
docker run -d \
  --name catalog-java \
  --label "$LABEL" \
  --network "$NET_BACK" \
  --restart unless-stopped \
  --memory 512m \
  --env-file env/db.env \
  -v "$ROOT/secrets/db_password.txt":/run/secrets/db_password:ro \
  booknook/catalog-java:1.0 >/dev/null
#   --memory 512m              -> the JVM reads this limit (MaxRAMPercentage=75 in the image)
#   --env-file env/db.env      -> load DB_HOST, DB_NAME, DB_USER from a file (one KEY=value per line)
#   -v ...db_password.txt:/run/secrets/db_password:ro -> Spring finds the password by itself in /run/secrets/
wait_healthy catalog-java

# ---------- 6. orders-dotnet ----------
echo ">>> 6. orders-dotnet"
docker run -d \
  --name orders-dotnet \
  --label "$LABEL" \
  --network "$NET_BACK" \
  --restart unless-stopped \
  --memory 256m \
  --env-file env/db.env \
  -e DB_PASSWORD_FILE=/run/secrets/db_password \
  -e CATALOG_URL=http://catalog-java:8080 \
  -e STATS_URL=http://stats-go:8081 \
  -v "$ROOT/secrets/db_password.txt":/run/secrets/db_password:ro \
  booknook/orders-dotnet:1.0 >/dev/null
#   -e DB_PASSWORD_FILE=...    -> the .NET code reads the password from this path
#   -e CATALOG_URL / STATS_URL -> where the other services live: container name + inside port
wait_healthy orders-dotnet

# ---------- 7. insights-python ----------
echo ">>> 7. insights-python"
docker run -d \
  --name insights-python \
  --label "$LABEL" \
  --network "$NET_BACK" \
  --restart unless-stopped \
  --memory 192m \
  -e CATALOG_URL=http://catalog-java:8080 \
  -e ORDERS_URL=http://orders-dotnet:5000 \
  booknook/insights-python:1.0 >/dev/null
wait_healthy insights-python

# ---------- 8. frontend (frontend network ONLY) ----------
echo ">>> 8. frontend"
docker run -d \
  --name frontend \
  --label "$LABEL" \
  --network "$NET_FRONT" \
  --restart unless-stopped \
  --memory 256m \
  booknook/frontend:1.0 >/dev/null
#   --network lab-frontend     -> the frontend is NOT on the backend network, so it cannot reach postgres
wait_healthy frontend

# ---------- 9. nginx: on BOTH networks, the only published port ----------
echo ">>> 9. nginx"
# nginx looks up ALL its upstream names the moment it starts, so it must already be on
# BOTH networks before it starts. "docker run" would start it at once, so we do it in 3 steps:
docker create \
  --name nginx \
  --label "$LABEL" \
  --network "$NET_BACK" \
  --restart unless-stopped \
  --memory 64m \
  -p "$NGINX_PORT":8080 \
  booknook/nginx:1.0 >/dev/null
#   docker create              -> make the container but do NOT start it yet
#   --network lab-backend      -> first network (a create/run can set one network here)
#   -p 8088:8080               -> publish: host port 8088 -> container port 8080. The ONLY -p in the whole lab.
docker network connect "$NET_FRONT" nginx    # add the second network to the stopped container
docker start nginx >/dev/null                # now start it: both networks are already there
wait_healthy nginx

echo
echo "BookNook is up:  http://localhost:$NGINX_PORT"
