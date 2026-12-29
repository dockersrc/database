## 👋 Welcome to database 🚀

All-in-one database image for CI/CD and local testing:
PostgreSQL, MariaDB (MySQL), MongoDB, Valkey (Redis), sqld (libSQL/Turso),
SQL Server, and the embedded SQLite engine.

## Run

All engines start. PostgreSQL and MariaDB need a password setting,
as their official images do, or the container stops. Any password
under Shared login covers both.

```shell
docker run -d \
  --name casjaysdev-database-latest \
  -e MSSQL_SA_PASSWORD='TestPass123!' \
  -e POSTGRES_PASSWORD=test \
  -e MARIADB_ROOT_PASSWORD=test \
  -p 127.0.0.1:5432:5432 \
  -p 127.0.0.1:3306:3306 \
  -p 127.0.0.1:27017:27017 \
  -p 127.0.0.1:6379:6379 \
  -p 127.0.0.1:8080:8080 \
  -p 127.0.0.1:1433:1433 \
  casjaysdev/database:latest
```

A password given to one engine is shared with all of them, so this
example also turns authentication on for MongoDB, Valkey and sqld.
Without any password, those three accept connections without
authentication. Keep the ports on `127.0.0.1` or a private network.

## via docker-compose

```yaml
services:
  database:
    image: casjaysdev/database:latest
    environment:
      - POSTGRES_PASSWORD=test
      - MARIADB_ROOT_PASSWORD=test
      - MSSQL_SA_PASSWORD=TestPass123!
    ports:
      - "127.0.0.1:5432:5432"
      - "127.0.0.1:3306:3306"
      - "127.0.0.1:27017:27017"
      - "127.0.0.1:6379:6379"
      - "127.0.0.1:8080:8080"
      - "127.0.0.1:1433:1433"
```

## Shared login

Set `ROOT_USER` and `ROOT_PASS` once and every engine uses them. A
variable set for one engine always wins for that engine.

| Engine     | User                         | Password variable            |
|------------|------------------------------|------------------------------|
| PostgreSQL | `ROOT_USER`, else `postgres` | `POSTGRES_PASSWORD`          |
| MariaDB    | `root`, plus `ROOT_USER`     | `MARIADB_ROOT_PASSWORD`      |
| MongoDB    | `ROOT_USER`, else `root`     | `MONGO_INITDB_ROOT_PASSWORD` |
| Valkey     | `default`                    | `VALKEY_PASSWORD`            |
| sqld       | `ROOT_USER`, else `root`     | `SQLD_HTTP_AUTH`             |
| SQL Server | `sa` (fixed by SQL Server)   | `MSSQL_SA_PASSWORD`          |

- `ROOT_USER_FILE` and `ROOT_PASS_FILE` read the value from a file.
  Setting both `ROOT_PASS` and `ROOT_PASS_FILE` stops the container.
- A `ROOT_USER` of `root` leaves PostgreSQL's superuser as `postgres`.
- If no password source is set, startup creates one random shared password
  in `/config/secrets` before launching the databases. The file contains
  only the password and has mode `0644` so any container user can read it.
  An existing file is reused on restart. To keep it across container
  replacement, preserve or mount `/config`. CI can read it while the
  container starts with `docker exec <container> cat /config/secrets`, then
  wait for Docker health before running database tests.
- Without `ROOT_PASS`, the shared password is the first one found in:
  `MSSQL_SA_PASSWORD`, `POSTGRES_PASSWORD`, `MARIADB_ROOT_PASSWORD`,
  `MYSQL_ROOT_PASSWORD`, `MONGO_INITDB_ROOT_PASSWORD`, `VALKEY_PASSWORD`
  (each also as `_FILE`), `--requirepass` in
  `VALKEY_EXTRA_FLAGS`, then a `basic:`
  value of `SQLD_HTTP_AUTH`.
- A shared password turns authentication on for MongoDB, Valkey and
  sqld, and sets SQL Server's `sa` password.
- SQL Server requires at least eight characters and characters from at
  least three character classes. `MSSQL_SA_PASSWORD` wins for SQL Server
  when set; otherwise it receives the shared password. `ROOT_USER` cannot
  rename SQL Server's `sa` login.

## Engines

| Engine        | Port  |
|---------------|-------|
| PostgreSQL 18 | 5432  |
| MariaDB 11.8  | 3306  |
| MongoDB 8.0   | 27017 |
| Valkey 9.2    | 6379  |
| sqld 0.24     | 8080 (gRPC 5001) |
| SQL Server 2025 Developer (amd64 only) | 1433 |
| SQLite CLI    | no server port |

## Engine variables

### PostgreSQL

These also accept a `_FILE` form:

- `POSTGRES_PASSWORD`
- `POSTGRES_USER` (`postgres`)
- `POSTGRES_DB` (the user name)
- `POSTGRES_INITDB_ARGS`

No `_FILE` form:

- `POSTGRES_HOST_AUTH_METHOD` (`trust` allows an empty password)
- `POSTGRES_INITDB_WALDIR`
- `PGDATA` (`/var/lib/postgresql/18/docker`)

### MariaDB

These also accept a `_FILE` form, and a `MYSQL_` name in place of
`MARIADB_`:

- `MARIADB_ROOT_PASSWORD`
- `MARIADB_ROOT_HOST` (`%`)
- `MARIADB_DATABASE`
- `MARIADB_USER`
- `MARIADB_PASSWORD`

These also accept a `_FILE` form:

- `MARIADB_ROOT_PASSWORD_HASH`
- `MARIADB_PASSWORD_HASH`
- `MARIADB_USER_HOST` (`%`)
- `MARIADB_REPLICATION_USER`
- `MARIADB_REPLICATION_PASSWORD`
- `MARIADB_REPLICATION_PASSWORD_HASH`
- `MARIADB_MASTER_HOST`
- `MARIADB_MASTER_PORT` (`3306`)

No `_FILE` form; the first three also accept a `MYSQL_` name
(`MYSQL_ALLOW_EMPTY_PASSWORD` for the first):

- `MARIADB_ALLOW_EMPTY_ROOT_PASSWORD`
- `MARIADB_RANDOM_ROOT_PASSWORD`
- `MARIADB_INITDB_SKIP_TZINFO`
- `MARIADB_AUTO_UPGRADE`
- `MARIADB_DISABLE_UPGRADE_BACKUP`
- `MARIADB_MYSQL_LOCALHOST_USER`
- `MARIADB_MYSQL_LOCALHOST_GRANTS`
- `MARIADB_HEALTHCHECK_GRANTS`

### MongoDB

- `MONGO_INITDB_ROOT_USERNAME` (also `_FILE`)
- `MONGO_INITDB_ROOT_PASSWORD` (also `_FILE`)
- `MONGO_INITDB_DATABASE`

### Valkey

- `VALKEY_EXTRA_FLAGS` — extra `valkey-server` options
- `VALKEY_PASSWORD` (also `_FILE`) — added by this image

### sqld

- `SQLD_NODE` (`primary`, `replica` or `standalone`)
- `SQLD_DB_PATH` (`iku.db`)
- `SQLD_HTTP_LISTEN_ADDR` (`0.0.0.0:8080`)
- `SQLD_GRPC_LISTEN_ADDR` (`0.0.0.0:5001`, primary only)
- `SQLD_PRIMARY_URL` (replica only)
- `SQLD_HTTP_AUTH` (`basic:` and base64 of `user:password`)
- `SQLD_AUTH_JWT_KEY`, `SQLD_AUTH_JWT_KEY_FILE` — either one stops the
  shared password from being applied to sqld

Other `SQLD_*` variables are read by the `sqld` server itself.

### SQL Server

- `MSSQL_SA_PASSWORD` (also `_FILE`); required unless another engine
  supplied a shared password
- `MSSQL_PID` (`Developer`)
- `ACCEPT_EULA` (`Y`)
- `MSSQL_DATA_DIR` (`/var/opt/mssql/data`)
- `MSSQL_LOG_DIR` (`/var/opt/mssql/log`)
- `MSSQL_BACKUP_DIR` (`/var/opt/mssql/backup`)

SQL Server is included on amd64 only. Its fixed administrator login is
`sa`; `ROOT_USER` does not rename it. On arm64 the SQL Server package and
service are absent.

### SQLite

SQLite is embedded, so it does not listen on a port or run as a service.
The `sqlite3` command is installed, and database files can be placed under
`/var/lib/sqlite` or another path supplied by the test.

## Container variables

| Variable                          | Default | Purpose                 |
|-----------------------------------|---------|-------------------------|
| `ENTRYPOINT_STREAM_LOGS`          | `errors` | See Logs               |
| `ENTRYPOINT_STOP_SERVICES`        | `yes`   | Stop engines cleanly    |
| `ENTRYPOINT_EXIT_ON_SERVICE_EXIT` | `yes`   | Exit when an engine dies |
| `ENTRYPOINT_STOP_TIMEOUT`         | `8`     | Seconds to wait on stop |
| `ENTRYPOINT_MESSAGE`              | `yes`   | Startup messages        |

`POSTGRES_ENABLED`, `MARIADB_ENABLED`, `MONGODB_ENABLED`,
`VALKEY_ENABLED` and `SQLD_ENABLED` turn an engine off when set to
anything other than `yes`. `MSSQL_ENABLED` does the same on amd64. The
healthcheck skips a disabled engine and skips SQL Server on arm64.

## Init scripts

Each engine reads its own directory, not the shared root directory:

- `/docker-entrypoint-initdb.d/postgres/`
- `/docker-entrypoint-initdb.d/mariadb/`
- `/docker-entrypoint-initdb.d/mongodb/`

## Logs

Engine output goes to `docker logs` and to
`/data/logs/<engine>/<engine>.log`. `ENTRYPOINT_STREAM_LOGS` changes this:

- `all`: everything live in both places
- `errors` (default): everything in the files, only error output in `docker logs`
- `yes`: standard output goes to the files, which are followed from
  their last 50 lines once all engines have started; error output goes
  straight to `docker logs`
- `no`: standard output goes to the files only, error output to
  `docker logs` only

## Stop and failure

`docker stop` shuts every engine down and the container exits 0. If a
running engine exits on its own, the others are stopped and the container
exits 1. An engine that fails to start also makes the container exit 1.

`ENTRYPOINT_STOP_SERVICES=no` and `ENTRYPOINT_EXIT_ON_SERVICE_EXIT=no`
turn this handling off.

## Data

Nothing is persistent by default. To keep data, mount:

- `/var/lib/postgresql` (PostgreSQL)
- `/var/lib/mysql` (MariaDB)
- `/data/db` (MongoDB)
- `/data/valkey` (Valkey)
- `/var/lib/sqld` (sqld)
- `/var/opt/mssql` (SQL Server; amd64 only)
- `/var/lib/sqlite` (SQLite database files)

## Health

The container reports healthy after the init supervisor is running, every
enabled server has a live init process and accepts connections, and SQLite
can execute a query. SQL Server is skipped on arm64 because its server
binary is not included there.

## Build

```shell
git clone "https://github.com/dockersrc/database" "$HOME/Projects/github/dockersrc/database"
cd "$HOME/Projects/github/dockersrc/database" && buildx all
```

## Authors

🤖 casjay: [Github](https://github.com/casjay) 🤖
⛵ casjaysdev: [Github](https://github.com/dockersrc) [Docker](https://hub.docker.com/u/casjaysdev) ⛵
