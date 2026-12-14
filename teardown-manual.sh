#!/usr/bin/env bash
# teardown-manual.sh - remove everything run-manual.sh created.
# Usage: ./teardown-manual.sh            keeps the data volumes (books, counters)
#        ./teardown-manual.sh --volumes  ALSO deletes the volumes = deletes the data!
set -euo pipefail
LABEL="lab=booknook"

# 1. containers: find them by label (never by guessing names), stop politely, then remove
ids=$(docker ps -aq --filter "label=$LABEL")      # -a = include stopped ones, -q = ids only
if [ -n "$ids" ]; then
  docker stop --time 10 $ids >/dev/null           # SIGTERM first, SIGKILL after 10 s
  docker rm $ids >/dev/null
  echo "removed $(echo "$ids" | wc -l) container(s)"
fi

# 2. networks (only possible after every container on them is gone)
for n in $(docker network ls --filter "label=$LABEL" --format '{{.Name}}'); do
  docker network rm "$n" >/dev/null && echo "removed network $n"
done

# 3. volumes: only when asked
if [ "${1:-}" = "--volumes" ]; then
  for v in $(docker volume ls -q --filter "label=$LABEL"); do
    docker volume rm "$v" >/dev/null && echo "removed volume $v"
  done
else
  echo "volumes kept: $(docker volume ls -q --filter "label=$LABEL" | tr '\n' ' ')"
fi
