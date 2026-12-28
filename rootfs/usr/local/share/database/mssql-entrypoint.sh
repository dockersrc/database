#!/usr/bin/env bash
set -Eeuo pipefail

if [ "${ACCEPT_EULA:-Y}" != "Y" ]; then
  echo "mssql: ACCEPT_EULA must be Y" >&2
  exit 78
fi
if [ -z "${MSSQL_SA_PASSWORD:-}" ]; then
  echo "mssql: set MSSQL_SA_PASSWORD, MSSQL_SA_PASSWORD_FILE, or a shared password" >&2
  exit 78
fi

export ACCEPT_EULA=Y
export MSSQL_PID="${MSSQL_PID:-Developer}"
export MSSQL_DATA_DIR="${MSSQL_DATA_DIR:-/var/opt/mssql/data}"
export MSSQL_LOG_DIR="${MSSQL_LOG_DIR:-/var/opt/mssql/log}"
export MSSQL_BACKUP_DIR="${MSSQL_BACKUP_DIR:-/var/opt/mssql/backup}"
mkdir -p /var/opt/mssql "$MSSQL_DATA_DIR" "$MSSQL_LOG_DIR" "$MSSQL_BACKUP_DIR"
chown -R mssql:mssql /var/opt/mssql

exec /opt/mssql/bin/sqlservr
