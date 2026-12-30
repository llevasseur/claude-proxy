# codex-proxy server

The local server turns final sanitized audit sidecars into a disposable SQLite view and serves the Bike dashboard API.
It listens on `127.0.0.1:4319` by default.

## Run

```sh
pnpm --filter @agent-proxy/codex-server start
```

Configuration:

- `HOST` and `CODEX_SERVER_PORT` select the listener; the port defaults to `4319`. The bare `PORT` is still read as a
  fallback for this package alone, so an existing launch keeps working — but prefer the scoped name, since one root
  `.env` binds a single exported `PORT` to more than one stack.
- `AUDIT_DIR` selects the directory containing immutable `*.audit.json` files. It defaults to `logs/audit`, which is
  where the proxy writes them.
- `DATABASE_PATH` selects SQLite and defaults to `logs/codex-proxy.db`.
- `PROXY_STATUS_PATH` selects the body-free proxy status file and defaults to `logs/proxy-status.json`.
- `REPORT_TZ` defines Today and defaults to `America/New_York`.
- `RECONCILE_INTERVAL_MS` and `SSE_KEEPALIVE_MS` control the scan and keepalive intervals.

Every relative path above resolves from the stack root, `stacks/codex/` — not from the launching cwd and not from the
repository root. Absolute values still win.

The server ingests existing files before listening, watches atomic renames for low-latency updates, and periodically
rescans so a missed filesystem event cannot make SQLite stale. A stored sidecar is not read again. Temporary filenames and anything other than
`*.audit.json` are ignored. Malformed or unsupported final sidecars are counted in `/api/health`; their contents are
never returned.

## API

- `GET /api/health` reports server, proxy, database, ingest, and SSE state.
- `GET /api/summary` reports Today's request and token totals plus complete USD cost or an explicit unavailable reason.
- `GET /api/usage` reports the subscription windows from the newest record that carried limits, in the shape of
  claude's `/api/usage`. Claude Notch reads it. A window that has reset since is reported at 0% used with
  `source: "reset"`. `unavailable` says why there are no windows at all.
- `GET /api/usage/stream` sends the same body as server-sent events.
- `GET /api/digests?days=N` reports the trailing N report days (1 to 365) in the shape of claude's `/api/trends`.
  `unpricedRequests` counts requests whose model has no catalogue price.
- `GET /api/events` sends an initial snapshot and monotonic live updates as server-sent events.

## Recovery

Final sidecars are the source of truth. Stop the server, delete only the file named by `DATABASE_PATH` (plus its
SQLite `-wal` and `-shm` companions if present), and restart. Startup recreates the schema and re-ingests every final
sidecar. Repeated scans and restarts do not increase totals.
