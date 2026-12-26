#!/usr/bin/env bash
set -euo pipefail

psql_() { docker compose exec -T postgres psql -U hookpost -d hookpost "$@"; }

psql_ -qc 'TRUNCATE events'

seq 300 | xargs -P 20 -I{} curl -s -o /dev/null \
  -X POST http://localhost:8080/events \
  -d '{"url":"http://127.0.0.1:9000/hook","payload":{"n":{}}}'

while true; do
  left=$(psql_ -tAc "SELECT count(*) FROM events WHERE status <> 'delivered'")
  echo "left: $left"
  [ "$left" -eq 0 ] && break
  sleep 1
done

psql_ -c "SELECT count(*), max(updated_at) - min(created_at) AS total FROM events"