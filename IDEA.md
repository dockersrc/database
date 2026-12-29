# database

## Purpose

A single all-in-one database server image for CI/CD and local testing.
Instead of running one container per database, a user points everything
at one address.

## Engines

- PostgreSQL (port 5432)
- MariaDB, also serving MySQL clients (port 3306)
- MongoDB (port 27017)
- Valkey, also serving Redis clients (port 6379)
- sqld, the libSQL/Turso server (port 8080)
- SQL Server (port 1433, amd64 only)
- SQLite through the `sqlite3` command-line engine; SQLite is embedded and has no server port

## Requirements

- All engines start by default.
- Drop-in replacement: the usual environment variables of each engine's
  official image are supported.
- Data is not persistent by default; a user may mount storage to keep it.
- All environment variables supported by each official image work here,
  including their `_FILE` forms where the official image has them.
- Password and authentication behavior matches each official image,
  including refusing to start where the official image would. If no
  password is supplied, one random shared password is generated before
  database startup and saved to `/config/secrets` with mode `0644`.
  Existing files are reused on restart; keep or mount `/config` across
  container replacement to reuse the password.
- SQL Server uses its fixed `sa` administrator login and starts only on amd64.
- `ROOT_USER` and `ROOT_PASS` set the shared login where an engine permits
  it. SQL Server keeps its fixed `sa` login. Any one password is shared
  with engines that have none; an engine's own variables win.
- Health is successful only after the init supervisor and every enabled
  database server are running and accepting connections; SQLite must execute
  a query successfully.
