#!/usr/bin/env bash
set -euxo pipefail
PG_MAJOR="${PG_MAJOR:-17}"
DATA_MNT="${DATA_MNT:-/mnt/pgdata}"
PGDATA="${DATA_MNT}/${PG_MAJOR}/main"
CONF_DIR="/etc/postgresql/${PG_MAJOR}/main"

# stop service if running (no error if not)
sudo systemctl stop postgresql || true

# drop existing 17/main if registered; otherwise remove stale conf dir
if pg_lsclusters | awk -v v="$PG_MAJOR" '$1==v && $2=="main"{found=1} END{exit !found}'; then
  sudo pg_dropcluster --stop "$PG_MAJOR" main --force
else
  sudo rm -rf "${CONF_DIR}"
fi

# ensure datadir exists, empty, owned by postgres
sudo rm -rf "${PGDATA}"
sudo install -d -o postgres -g postgres "${PGDATA}"

# create the cluster ON the persistent disk
sudo pg_createcluster --datadir "${PGDATA}" "${PG_MAJOR}" main

# (optional) start & enable service now; comment out if you prefer Step 4 later
sudo systemctl enable --now postgresql

# --- verify ---
pg_lsclusters
sudo -u postgres psql -Atc "SHOW data_directory;"
echo "Step 3 OK"
