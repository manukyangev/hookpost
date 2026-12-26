#!/usr/bin/env bash
set -euo pipefail
N=${1:-10000}

psql_() { docker compose exec -T postgres psql -U hookpost -d hookpost "$@"; }

psql_ -qc "TRUNCATE events"
psql_ -qc "INSERT INTO events (url, payload)
  SELECT 'http://127.0.0.1:9000/hook', '{}' FROM generate_series(1, $N)"
psql_ -qc "ANALYZE events"

while [ "$(psql_ -tAc "SELECT EXISTS (SELECT 1 FROM events
    WHERE status IN ('pending','running','failed'))")" = t ]; do
  sleep 5
done

psql_ -c "SELECT status, count(*),
  max(updated_at) - min(created_at) AS total,
  round($N / extract(epoch FROM max(updated_at) - min(created_at))) AS per_sec
  FROM events GROUP BY status"