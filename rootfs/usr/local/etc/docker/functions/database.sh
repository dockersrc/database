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

__database_read_secret() {
  local file="$1" password="" extra=""
  if [ -L "$file" ] || [ ! -f "$file" ] || [ ! -r "$file" ]; then
    echo "database: $file must be a readable regular file" >&2
    return 78
  fi
  {
    IFS= read -r password || [ -n "$password" ] || {
      echo "database: $file is empty" >&2
      return 78
    }
    if IFS= read -r extra || [ -n "$extra" ]; then
      echo "database: $file must contain one password on one line" >&2
      return 78
    fi
  } <"$file"
  [ -n "$password" ] || {
    echo "database: $file is empty" >&2
    return 78
  }
  printf '%s' "$password"
}

__database_write_secret() {
  local file="/config/secrets" password="$1" temp=""
  if [ -L "$file" ] || { [ -e "$file" ] && [ ! -f "$file" ]; }; then
    echo "database: $file must be a regular file" >&2
    return 78
  fi
  mkdir -p /config || {
    echo "database: could not create /config for the shared password file" >&2
    return 1
  }
  temp="$(mktemp /config/.secrets.XXXXXX)" || {
    echo "database: could not create a temporary shared password file in /config" >&2
    return 1
  }
  if ! printf '%s\n' "$password" >"$temp" || ! chmod 644 "$temp"; then
    rm -- "$temp" || true
    echo "database: could not secure the shared password file in /config" >&2
    return 1
  fi
  if ! mv -f -- "$temp" "$file"; then
    rm -- "$temp" || true
    echo "database: could not save the shared password to $file" >&2
    return 1
  fi
}

__database_ensure_shared_password() {
  local password="" file="/config/secrets"
  password="$(__cred_password)" || return
  if [ -n "$password" ]; then
    return 0
  fi
  if [ -e "$file" ] || [ -L "$file" ]; then
    password="$(__database_read_secret "$file")" || return
    if [ "$(stat -c '%a' "$file" 2>/dev/null)" != 644 ]; then
      chmod 644 "$file" || {
        echo "database: could not set read permissions on $file" >&2
        return 1
      }
    fi
  else
    password="$(od -An -N32 -tx1 /dev/urandom | tr -d '[:space:]')Aa1!" || {
      echo "database: could not generate the shared password" >&2
      return 1
    }
    __database_write_secret "$password" || return
    echo "database: generated shared password in $file"
  fi
  ROOT_PASS_FILE="$file"
  export ROOT_PASS_FILE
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
  __database_ensure_shared_password || return "$?"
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
