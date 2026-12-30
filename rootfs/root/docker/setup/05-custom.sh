#!/usr/bin/env bash
# shellcheck shell=bash
# - - - - - - - - - - - - - - - - - - - - - - - - -
##@Version           :  202612241234-git
# @@Author           :  CasjaysDev
# @@Contact          :  CasjaysDev <docker-admin@casjaysdev.pro>
# @@License          :  WTFPL
# @@Copyright        :  Copyright 2026 CasjaysDev
# @@Created          :  Thu Dec 24 12:34:40 PM EST 2026
# @@File             :  05-custom.sh
# @@Description      :  script to run custom
# @@Changelog        :  newScript
# @@TODO             :  Refactor code
# @@Other            :  N/A
# @@Resource         :  N/A
# @@Terminal App     :  yes
# @@sudo/root        :  yes
# @@Template         :  templates/dockerfiles/init_scripts/05-custom.sh
# - - - - - - - - - - - - - - - - - - - - - - - - -
# shellcheck disable=SC1001,SC1003,SC2001,SC2003,SC2016,SC2031,SC2090,SC2115,SC2120,SC2155,SC2199,SC2229,SC2317,SC2329
# - - - - - - - - - - - - - - - - - - - - - - - - -
# Set bash options
set -eo pipefail
if [ "$DEBUGGER" = "on" ]; then
  echo "Enabling debugging"
  set -x"$DEBUGGER_OPTIONS"
fi
# - - - - - - - - - - - - - - - - - - - - - - - - -
# Set env variables
exitCode=0

# - - - - - - - - - - - - - - - - - - - - - - - - -
# Predefined actions

# - - - - - - - - - - - - - - - - - - - - - - - - -
# Main script
CUSTOM_PG_MAJOR="18"
CUSTOM_MARIADB_SERIES="11.8"
CUSTOM_MONGO_SERIES="8.0"
CUSTOM_VALKEY_VERSION="9.2.2"
CUSTOM_SQLD_VERSION="0.24.32"
CUSTOM_ARCH="$(dpkg --print-architecture)"
case "$CUSTOM_ARCH" in
amd64) CUSTOM_VALKEY_ARCH="x86_64" CUSTOM_SQLD_ARCH="x86_64" ;;
arm64) CUSTOM_VALKEY_ARCH="arm64" CUSTOM_SQLD_ARCH="aarch64" ;;
*)
  echo "Unsupported architecture: $CUSTOM_ARCH" >&2
  exit 69
  ;;
esac
export DEBIAN_FRONTEND=noninteractive
CUSTOM_WORK="$(mktemp -d)"

__download() {
  local url="$1" destination="$2"
  echo "Downloading $url"
  curl -q --http1.1 -fSL --retry 8 --retry-all-errors --retry-delay 2 \
    --retry-max-time 300 --connect-timeout 30 --max-time 300 \
    "$url" -o "$destination"
}

__mariadb_restore_install_db() {
  local install_db="/usr/bin/mariadb-install-db"
  local original="$CUSTOM_WORK/mariadb-install-db.original"
  if [ -f "$original" ]; then
    rm -- "$install_db"
    mv -- "$original" "$install_db"
  fi
}

__mariadb_skip_build_init() {
  local install_db="/usr/bin/mariadb-install-db"
  local original="$CUSTOM_WORK/mariadb-install-db.original"
  if [ ! -x "$install_db" ]; then
    echo "database: $install_db is missing after installing mariadb-server-core" >&2
    return 1
  fi
  mv -- "$install_db" "$original" || return
  trap __mariadb_restore_install_db EXIT
  printf '#!/bin/sh\nexit 0\n' >"$install_db"
  chmod 755 "$install_db"
}

# Keep package scripts from starting daemons during the build
printf '#!/bin/sh\nexit 101\n' >/usr/sbin/policy-rc.d
chmod 755 /usr/sbin/policy-rc.d

apt-get update
apt-get install -yy --no-install-recommends curl ca-certificates gnupg jq openssl locales tzdata tini xz-utils zstd pwgen iproute2 procps
locale-gen en_US.UTF-8

# Upstream package repositories
mkdir -p /etc/apt/keyrings /etc/postgresql-common/createcluster.d
__download https://apt.postgresql.org/pub/repos/apt/ACCC4CF8.asc /etc/apt/keyrings/postgresql.asc
__download https://mariadb.org/mariadb_release_signing_key.pgp /etc/apt/keyrings/mariadb.pgp
__download "https://pgp.mongodb.com/server-${CUSTOM_MONGO_SERIES}.asc" /etc/apt/keyrings/mongodb.asc
echo "deb [signed-by=/etc/apt/keyrings/postgresql.asc] https://apt.postgresql.org/pub/repos/apt noble-pgdg main" >/etc/apt/sources.list.d/pgdg.list
echo "deb [signed-by=/etc/apt/keyrings/mariadb.pgp] https://dlm.mariadb.com/repo/mariadb-server/${CUSTOM_MARIADB_SERIES}/repo/ubuntu noble main" >/etc/apt/sources.list.d/mariadb.list
echo "deb [signed-by=/etc/apt/keyrings/mongodb.asc] https://repo.mongodb.org/apt/ubuntu noble/mongodb-org/${CUSTOM_MONGO_SERIES} multiverse" >/etc/apt/sources.list.d/mongodb.list
# The entrypoint initializes the cluster, not the package
echo "create_main_cluster = false" >/etc/postgresql-common/createcluster.d/database.conf

apt-get update
apt-get install -yy --no-install-recommends "postgresql-${CUSTOM_PG_MAJOR}" mariadb-server-core mariadb-client mongodb-org-server mongodb-mongosh mongodb-database-tools
if [ "$CUSTOM_ARCH" = "arm64" ]; then
  # The official entrypoint initializes this disposable data directory at runtime.
  # Skip the redundant package bootstrap, which is very slow under QEMU.
  __mariadb_skip_build_init
fi
apt-get install -yy --no-install-recommends mariadb-server
if [ "$CUSTOM_ARCH" = "arm64" ]; then
  __mariadb_restore_install_db
  trap - EXIT
fi

apt-get install -yy --no-install-recommends sqlite3
mkdir -p /var/lib/sqlite

if [ "$CUSTOM_ARCH" = "amd64" ]; then
  mkdir -p /usr/share/keyrings
  __download https://packages.microsoft.com/keys/microsoft.asc "$CUSTOM_WORK/microsoft.asc"
  gpg --batch --yes --dearmor -o /usr/share/keyrings/microsoft-prod.gpg "$CUSTOM_WORK/microsoft.asc"
  __download https://packages.microsoft.com/config/ubuntu/24.04/mssql-server-2025.list \
    /etc/apt/sources.list.d/mssql-server-2025.list
  apt-get update
  ACCEPT_EULA=Y MSSQL_PID=Developer apt-get install -yy --no-install-recommends mssql-server
fi

# Valkey release binaries
CUSTOM_VALKEY="valkey-${CUSTOM_VALKEY_VERSION}-noble-${CUSTOM_VALKEY_ARCH}.tar.gz"
(
  cd "$CUSTOM_WORK"
  __download "https://download.valkey.io/releases/${CUSTOM_VALKEY}" "$CUSTOM_VALKEY"
  __download "https://download.valkey.io/releases/${CUSTOM_VALKEY}.sha256" "${CUSTOM_VALKEY}.sha256"
  sha256sum -c "${CUSTOM_VALKEY}.sha256"
  tar -xzf "$CUSTOM_VALKEY"
  cp -a "${CUSTOM_VALKEY%.tar.gz}"/bin/. /usr/local/bin/
)

# sqld release binary
CUSTOM_SQLD="libsql-server-${CUSTOM_SQLD_ARCH}-unknown-linux-gnu.tar.xz"
(
  cd "$CUSTOM_WORK"
  CUSTOM_URL="https://github.com/tursodatabase/libsql/releases/download/libsql-server-v${CUSTOM_SQLD_VERSION}"
  __download "${CUSTOM_URL}/${CUSTOM_SQLD}" "$CUSTOM_SQLD"
  __download "${CUSTOM_URL}/${CUSTOM_SQLD}.sha256" "${CUSTOM_SQLD}.sha256"
  sha256sum -c "${CUSTOM_SQLD}.sha256"
  tar -xJf "$CUSTOM_SQLD"
  install -m 755 "$(find . -type f -name sqld | head -n1)" /usr/local/bin/sqld
)
ln -sf /usr/local/bin/sqld /bin/sqld 2>/dev/null || true

# Users and directories the official images provide
for CUSTOM_USER in valkey sqld; do
  id "$CUSTOM_USER" >/dev/null 2>&1 || useradd --system --user-group --no-create-home "$CUSTOM_USER"
done
if [ "$CUSTOM_ARCH" = "amd64" ]; then
  mkdir -p /var/opt/mssql
  chown mssql:mssql /var/opt/mssql
fi
chmod 755 /usr/local/share/database/mssql-entrypoint.sh /usr/local/etc/docker/init.d/06-mssql.sh
rm -rf /var/lib/mysql /etc/mysql/mariadb.conf.d/50-server.cnf /etc/mongod.conf
mkdir -p /var/lib/mysql /run/mysqld /var/lib/sqld /var/lib/postgresql /var/run/postgresql
mkdir -p /docker-entrypoint-initdb.d/postgres /docker-entrypoint-initdb.d/mariadb /docker-entrypoint-initdb.d/mongodb
chown mysql:mysql /var/lib/mysql /run/mysqld
chown sqld:sqld /var/lib/sqld
chown postgres:postgres /var/lib/postgresql /var/run/postgresql
chmod 3777 /var/run/postgresql
printf '[mariadbd]\nskip-name-resolve\nbind-address = *\n' >/etc/mysql/mariadb.conf.d/90-database.cnf
printf "listen_addresses = '*'\n" >>"/usr/share/postgresql/${CUSTOM_PG_MAJOR}/postgresql.conf.sample"

# Client and server tools on PATH for docker exec
ln -sf "/usr/lib/postgresql/${CUSTOM_PG_MAJOR}/bin/"* /usr/local/bin/

rm -rf "$CUSTOM_WORK" /usr/sbin/policy-rc.d


# - - - - - - - - - - - - - - - - - - - - - - - - -
# Set the exit code
exitCode=$?
# - - - - - - - - - - - - - - - - - - - - - - - - -
exit $exitCode
# - - - - - - - - - - - - - - - - - - - - - - - - -
# ex: ts=2 sw=2 et filetype=sh
# - - - - - - - - - - - - - - - - - - - - - - - - -
