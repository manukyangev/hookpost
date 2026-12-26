# hookpost

Reliable webhook delivery service built with Erlang/OTP and PostgreSQL.

## Features

- **HTTP API** powered by [Cowboy](https://ninenines.eu/) (`POST /events`, `GET /events/:id`)
- **PostgreSQL persistence** using `epgsql` and a `pooler`-managed connection pool (`hookpost_db_pool`)
- **Concurrent worker pool** (`hookpost_worker_sup` + `hookpost_worker`) with configurable concurrency
- **Atomic job claiming** via `FOR UPDATE SKIP LOCKED` and a 30-second lease (stored in `next_attempt_at`) to recover from worker crashes
- **Exponential backoff with jitter** on failed deliveries (`power(2, attempts - 1) + random()` seconds), marking events `dead` after `max_attempts`

## Requirements

- Erlang/OTP 28+ and `rebar3`
- Docker & Docker Compose (for local PostgreSQL and `dbmate` migrations)

## Quick Start

1. **Create `.env` from the example:**

   ```bash
   cp .env.example .env
   ```

   > Note: `docker-compose.yml` binds PostgreSQL to `127.0.0.1:5433` on the host, so set `DB_PORT=5433` and a non-default `DB_PASSWORD` in `.env` when using Docker Compose.

2. **Start PostgreSQL and apply migrations:**

   ```bash
   docker compose up -d
   ```

   This starts `postgres:18` and runs `dbmate` migrations from `db/migrations/`.

3. **Start the application:**

   ```bash
   make shell
   ```

## HTTP API

### Enqueue an event

```http
POST /events
Content-Type: application/json

{
  "url": "https://example.com/webhook",
  "payload": {"event": "user.created", "id": 42}
}
```

- **`202 Accepted`**: `{"id": 1}`
- **`400 Bad Request`**: invalid JSON or missing/non-string `url` / `payload`
- **`413 Payload Too Large`**: request body exceeds Cowboy's default limit
- **`405 Method Not Allowed`**: unsupported HTTP method

### Get event status

```http
GET /events/:id
```

- **`200 OK`**: `{"id": 1, "url": "...", "payload": {...}, "status": "delivered"}`
- **`404 Not Found`**: event does not exist

Event statuses: `pending` → `running` → `delivered` | `failed` | `dead`.

Deliveries are sent as HTTP `POST` requests (`Content-Type: application/json`) with an `x-hookpost-event-id` header, a 5-second timeout, redirects disabled, and SSL host verification enabled.

Delivery is **at-least-once**: a receiver may get the same event twice and should deduplicate by `x-hookpost-event-id`.

## Configuration

### Environment Variables (`.env`)

| Variable | Description | Example |
|---|---|---|
| `DB_HOST` | PostgreSQL host | `127.0.0.1` |
| `DB_PORT` | PostgreSQL port | `5433` |
| `DB_USER` | PostgreSQL user | `hookpost` |
| `DB_PASSWORD` | PostgreSQL password | `change_me` |
| `DB_NAME` | PostgreSQL database name | `hookpost` |
| `HTTP_PORT` | HTTP server listen port | `8080` |

### Application Settings

Defaults are defined in `apps/hookpost/src/hookpost.app.src` and can be overridden in `config/sys.config`:

| Key | Default | Description |
|---|---|---|
| `worker_count` | `20` | Number of `hookpost_worker` processes |
| `max_attempts` | `5` | Maximum delivery attempts before marking `dead` |
| `worker_poll_interval_ms` | `1000` | Poll delay (ms) when no due events are found |
| `db_pool_init_count` | `3` | Initial `pooler` connection count |
| `db_pool_max_count` | `20` | Maximum `pooler` connection count |
| `db_pool_take_timeout_ms` | `5000` | Timeout (ms) waiting for a pool connection |

## Performance

All runs were local, on a single machine. Unless noted, 10,000 events were inserted directly into PostgreSQL with `scripts/bulk_test.sh` and a receiver with `DELAY=0`. Throughput is events delivered per second, from the first insert to the last update.

### Claim query optimization

The original claim condition combined two rules with `OR`, so PostgreSQL did not use the partial index: it scanned and sorted the whole table to pick one row. The lease expiry now lives in `next_attempt_at`, which leaves a single condition matching `events_due_idx`.

| At 10,000 pending rows | Before | After |
|---|---|---|
| Plan | `Seq Scan` + `Sort` | `Index Scan using events_due_idx` |
| `EXPLAIN ANALYZE` execution | 5.6 ms (`UPDATE` with subquery) | 0.105 ms (`SELECT` part only) |
| Throughput, 3 runs (events/s) | 183, 179, 176 | 300, 290, 199 |
| Median throughput | 179 | **290** (+62%) |

Throughput was measured with 20 workers and a pool of 20. The third run after the change (199) is an unexplained outlier.

### Worker count (before the query optimization)

Single runs, pool of 10:

| Workers | Total time | Events/s |
|---|---|---|
| 10 | 1m 23s | 120 |
| 20 | 1m 01s | 161 |
| 50 | 1m 04s | 154 |
| 100 | 1m 54s | 88 (claims failed with `no_db_connection`) |

Three runs each:

| Workers | Events/s | Median |
|---|---|---|
| 20 | 155, 153, 165 | 155 |
| 50 | 147, 164, 153 | 153 |

50 workers gave no gain over 20, so the default is 20.

### Pool size (before the query optimization)

20 workers:

| Max connections | Events/s | Median |
|---|---|---|
| 10 | 155, 153, 165 | 155 |
| 20 | 183, 179, 176 | 179 |
| 30 | 201, 193, 154, 186, 190 | 190 |

The default is 20: going to 30 added only about 6%.

### Receiver baseline

`hey -n 10000 -c 20` against `scripts/receiver.py` alone: 1,433 requests/s, p99 30.5 ms, all `200`. The receiver was therefore not the bottleneck.

### Crash recovery

The service was killed with `kill -9` during delivery and restarted; all events ended up `delivered`.

## Development & Testing

```bash
make test      # Source .env and run EUnit tests (rebar3 eunit)
make dialyzer  # Run Dialyzer static analysis (rebar3 dialyzer)
make fmt       # Format Erlang files with erlfmt (rebar3 fmt)
```

> `make test` includes end-to-end delivery and claim tests that require PostgreSQL running with migrations applied.

### Load & Bulk Testing Scripts

Helper scripts are available under `scripts/`:

- `scripts/receiver.py`: Local HTTP receiver listening on `127.0.0.1:9000` (configurable response delay via `DELAY` env var, default `0.2s`).
- `scripts/load_test.sh`: Sends 300 `POST /events` requests (20 concurrent) and waits until all are `delivered`.
- `scripts/bulk_test.sh [N]`: Inserts `N` events (default `10000`) directly into PostgreSQL and reports throughput.

The bulk and load test scripts delete all existing events.

## Project Structure

```text
apps/hookpost/
  src/
    hookpost_app.erl            # Application start/stop and Cowboy routing
    hookpost_sup.erl            # Top-level supervisor
    hookpost_worker_sup.erl     # Worker pool supervisor
    hookpost_worker.erl         # Polling & HTTP delivery worker
    hookpost_db_pool.erl        # pooler-backed PostgreSQL connection pool
    hookpost_db.erl             # Event persistence, claiming, and retry updates
    hookpost_events_handler.erl # Cowboy HTTP handler for /events and /events/:id
    hookpost_env.erl            # Environment variable helpers
    hookpost_http.hrl           # HTTP status code macros
  test/                         # EUnit unit and integration tests
config/                         # sys.config and vm.args
db/migrations/                  # dbmate SQL migrations
scripts/                        # Local receiver and load/bulk test scripts
```

## License

Apache License 2.0 — see [LICENSE.md](LICENSE.md).