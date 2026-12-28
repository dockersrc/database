#!/usr/bin/env bash
# shellcheck shell=bash
# Map ROOT_USER and ROOT_PASS to the variables of every engine.
# A variable set for one engine always wins over the shared value.

# true when NAME or NAME_FILE is set
__cred_has() {
  local name="$1" file="$1_FILE"
  [ -n "${!name:-}" ] || [ -n "${!file:-}" ]
}

# print the value of NAME, reading NAME_FILE when that form is used
__cred_value() {
  local name="$1" file="$1_FILE"
  if [ -n "${!name:-}" ]; then
    printf '%s' "${!name}"
  elif [ -n "${!file:-}" ]; then
    if [ ! -r "${!file}" ]; then
      echo "database: $file names a file that cannot be read: ${!file}" >&2
      return 66
    fi
    printf '%s' "$(<"${!file}")"
  fi
}

# the first password given to any engine is shared with the others
__cred_password() {
  local name="" value="" flags=""
  for name in ROOT_PASS MSSQL_SA_PASSWORD POSTGRES_PASSWORD MARIADB_ROOT_PASSWORD MYSQL_ROOT_PASSWORD MONGO_INITDB_ROOT_PASSWORD VALKEY_PASSWORD; do
    value="$(__cred_value "$name")" || return
    if [ -n "$value" ]; then
      printf '%s' "$value"
      return 0
    fi
  done
  flags=" ${VALKEY_EXTRA_FLAGS:-} "
  if [[ "$flags" =~ [[:space:]]--requirepass[[:space:]]+([^[:space:]]+) ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  if [[ "${SQLD_HTTP_AUTH:-}" == basic:* ]]; then
    value="$(base64 -d <<<"${SQLD_HTTP_AUTH#basic:}" 2>/dev/null)" || return 0
    [[ "$value" == *:* ]] && printf '%s' "${value#*:}"
  fi
  return 0
}

# the official MariaDB variables cannot create a second account with full rights
__cred_mariadb_user() {
  local user="$1" password="$2" dir="/run/database/mariadb-init" sql=""
  user="${user//\\/\\\\}"
  user="${user//\'/\'\'}"
  password="${password//\\/\\\\}"
  password="${password//\'/\'\'}"
  sql="$dir/root-user.sql"
  mkdir -p "$dir"
  (
    umask 077
    printf "CREATE USER IF NOT EXISTS '%s'@'%%' IDENTIFIED BY '%s';\n" "$user" "$password"
    printf "GRANT ALL PRIVILEGES ON *.* TO '%s'@'%%' WITH GRANT OPTION;\n" "$user"
  ) >"$sql"
  chown mysql "$sql"
}

__database_credentials() {
  local user="" password="" mariadb_user=""
  if [ -n "${ROOT_PASS:-}" ] && [ -n "${ROOT_PASS_FILE:-}" ]; then
    echo "database: set ROOT_PASS or ROOT_PASS_FILE, not both" >&2
    return 78
  fi
  user="$(__cred_value ROOT_USER)" || return
  user="${user:-root}"
  password="$(__cred_password)" || return

  if [ -x /opt/mssql/bin/sqlservr ]; then
    MSSQL_ENABLED="${MSSQL_ENABLED:-yes}"
    if [ -n "${MSSQL_SA_PASSWORD:-}" ] && [ -n "${MSSQL_SA_PASSWORD_FILE:-}" ]; then
      echo "database: set MSSQL_SA_PASSWORD or MSSQL_SA_PASSWORD_FILE, not both" >&2
      return 78
    fi
    if __cred_has MSSQL_SA_PASSWORD; then
      MSSQL_SA_PASSWORD="$(__cred_value MSSQL_SA_PASSWORD)" || return
      export MSSQL_SA_PASSWORD
    elif [ -n "$password" ]; then
      export MSSQL_SA_PASSWORD="$password"
    fi
  else
    export MSSQL_ENABLED=no
  fi

  # PostgreSQL keeps its own superuser name when the shared user is root
  if [ "$user" != "root" ] && ! __cred_has POSTGRES_USER; then
    export POSTGRES_USER="$user"
  fi
  [ -n "$password" ] || return 0

  if ! __cred_has POSTGRES_PASSWORD; then
    export POSTGRES_PASSWORD="$password"
  fi

  if ! __cred_has MARIADB_ROOT_PASSWORD && ! __cred_has MYSQL_ROOT_PASSWORD && ! __cred_has MARIADB_ROOT_PASSWORD_HASH &&
    [ -z "${MARIADB_ALLOW_EMPTY_ROOT_PASSWORD:-}${MYSQL_ALLOW_EMPTY_PASSWORD:-}${MARIADB_RANDOM_ROOT_PASSWORD:-}${MYSQL_RANDOM_ROOT_PASSWORD:-}" ]; then
    export MARIADB_ROOT_PASSWORD="$password"
  fi
  mariadb_user="$(__cred_value MARIADB_USER)" || return
  [ -n "$mariadb_user" ] || mariadb_user="$(__cred_value MYSQL_USER)" || return
  if [ "$user" != "root" ] && [ "$user" != "$mariadb_user" ]; then
    __cred_mariadb_user "$user" "$password" || return
  fi

  if ! __cred_has MONGO_INITDB_ROOT_PASSWORD; then
    export MONGO_INITDB_ROOT_PASSWORD="$password"
  fi
  if ! __cred_has MONGO_INITDB_ROOT_USERNAME; then
    export MONGO_INITDB_ROOT_USERNAME="$user"
  fi

  if ! __cred_has VALKEY_PASSWORD; then
    if [[ " ${VALKEY_EXTRA_FLAGS:-} " != *" --requirepass "* ]] && [[ " ${VALKEY_EXTRA_FLAGS:-} " != *" --aclfile "* ]]; then
      export VALKEY_PASSWORD="$password"
    fi
  elif [ -z "${VALKEY_PASSWORD:-}" ]; then
    VALKEY_PASSWORD="$(__cred_value VALKEY_PASSWORD)" || return
    export VALKEY_PASSWORD
  fi

  if [ -z "${SQLD_HTTP_AUTH:-}" ] && ! __cred_has SQLD_AUTH_JWT_KEY; then
    SQLD_HTTP_AUTH="basic:$(printf '%s:%s' "$user" "$password" | base64 -w0)"
    export SQLD_HTTP_AUTH
  fi
}

# Every engine keeps full logs on disk and streams errors to the container output.
export ENTRYPOINT_STREAM_LOGS="${ENTRYPOINT_STREAM_LOGS:-errors}"
export ENTRYPOINT_STOP_SERVICES="${ENTRYPOINT_STOP_SERVICES:-yes}"
export ENTRYPOINT_EXIT_ON_SERVICE_EXIT="${ENTRYPOINT_EXIT_ON_SERVICE_EXIT:-yes}"

# called by entrypoint.sh once, before the engines start
__entrypoint_local() {
  local file=""
  rm -rf "/run/database"
  for file in /docker-entrypoint-initdb.d/*; do
    [ -f "$file" ] || continue
    echo "database: ignoring $file, move it into the postgres, mariadb or mongodb subdirectory" >&2
  done
  # the template can fill these from DATABASE_* without exporting them
  for file in POSTGRES_USER POSTGRES_PASSWORD MARIADB_ROOT_PASSWORD MARIADB_USER MARIADB_PASSWORD MARIADB_DATABASE MONGO_INITDB_ROOT_PASSWORD; do
    [ -z "${!file:-}" ] || export "${file?}"
  done
  __database_credentials
}
