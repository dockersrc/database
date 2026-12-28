#!/usr/bin/env bash
set -eo pipefail

SERVICE_NAME="mssql"
if [ "${MSSQL_ENABLED:-yes}" != "yes" ] || [ ! -x /opt/mssql/bin/sqlservr ]; then
  # SERVICE_DISABLED is consumed by the outer init script after sourcing this file.
  # shellcheck disable=SC2034
  SERVICE_DISABLED="$SERVICE_NAME"
  # shellcheck disable=SC2317
  return 0 2>/dev/null || exit 0
fi
if [ -z "${MSSQL_SA_PASSWORD:-}" ]; then
  echo "mssql: no SA password was provided; set MSSQL_SA_PASSWORD or a shared password" >&2
  # shellcheck disable=SC2317
  return 78 2>/dev/null || exit 78
fi

DATA_DIR="${MSSQL_DATA_DIR:-/var/opt/mssql}"
LOG_DIR="/data/logs/mssql"
mkdir -p "$DATA_DIR" "$LOG_DIR" /run/init.d

(
  exec > >(tee -a "$LOG_DIR/mssql.log") 2>&1
  exec /usr/local/share/database/mssql-entrypoint.sh
) &
pid="$!"
printf '%s\n' "$pid" >/run/init.d/mssql.pid
printf '%s' "$SERVICE_NAME" >/run/init.d/mssql.service
