# Project rule overrides

These override `AI.md` for this repo only.

- This image runs database services, although `AI.md` limits `dockersrc`
  images to OS and toolchain bases. It stays in `dockersrc/database`.
- No `VOLUME` instruction: data is disposable by default.
- Base image is Ubuntu (not Debian): MongoDB publishes no arm64 server
  package for Debian. Use an LTS release that every engine supports.
- Each engine is run by its official image's entrypoint script, vendored in
  `rootfs/usr/local/share/database/`.
- The init.d scripts are generated from `start-service`; only their
  variables differ. `DATABASE_SERVICE_TYPE` is `custom` with the database
  directory set to the service data directory, so the template adds no
  directories under `/data/db`. The scripts define no
  `*_local` hooks.
- SQL Server 2025 and the `sqlite3` CLI are installed by the custom package
  setup. SQL Server is installed and started only on amd64; SQLite is an
  embedded database engine and does not have a service or port.
- The custom MSSQL init script starts SQL Server in the foreground, with
  `/var/opt/mssql` as its data root and the shared password mapped to
  `MSSQL_SA_PASSWORD`. Its administrator name remains `sa`.
- Each init.d script runs the vendored entrypoint directly (sqld through
  `setpriv`), so each pid file name is unique. postgres sets
  `SERVICE_STOP_SIGNAL="INT"`.
- Init directories are per engine: `/docker-entrypoint-initdb.d/{engine}/`
  (the vendored scripts are edited to match).
- `.env.scripts` sets `ENV_PULL_URL`, `ENV_HEALTHCHECK` and the ports.
  `Dockerfile` has two hand edits that regeneration drops: the `PG_MAJOR`
  and `PGDATA` lines, and the healthcheck timing
  (`--start-period=2m --interval=10s --timeout=15s --retries=6`).
- `rootfs/usr/local/etc/docker/functions/database.sh` is repo-owned and
  sourced by `entrypoint.sh`. It sets the defaults
  `ENTRYPOINT_STREAM_LOGS=errors`, `ENTRYPOINT_STOP_SERVICES=yes` and
  `ENTRYPOINT_EXIT_ON_SERVICE_EXIT=yes`, and its `__entrypoint_local` hook
  maps `ROOT_USER` and `ROOT_PASS` to each engine. A shared user of `root`
  leaves PostgreSQL's superuser as `postgres`. The vendored MariaDB and
  Valkey scripts carry one edit each for this.
- With no supplied password, `__entrypoint_local` generates a random shared
  password into `/config/secrets` before starting services. The file is one
  password with mode `0644`; an existing valid file is reused. Preserve or
  mount `/config` to reuse it across container replacement.
- The database healthcheck requires a live init supervisor, a live init
  process and ready endpoint for every enabled server, and a successful
  in-memory SQLite query.
