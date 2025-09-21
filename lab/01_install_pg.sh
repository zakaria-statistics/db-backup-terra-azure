#!/usr/bin/env bash
set -euxo pipefail
PG_MAJOR="${PG_MAJOR:-17}"

# deps + common tools
sudo apt-get update
sudo apt-get install -y curl ca-certificates gnupg postgresql-common

# prevent package from creating a default cluster under /var/lib
echo "create_main_cluster = false" | sudo tee /etc/postgresql-common/createcluster.conf

# add PGDG repo
sudo install -d /usr/share/keyrings
curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc | sudo gpg --dearmor -o /usr/share/keyrings/pgdg.gpg
. /etc/os-release
echo "deb [signed-by=/usr/share/keyrings/pgdg.gpg] https://apt.postgresql.org/pub/repos/apt ${VERSION_CODENAME}-pgdg main" \
| sudo tee /etc/apt/sources.list.d/pgdg.list >/dev/null
sudo apt-get update

# install server+client with zero prompts (keep our local configs)
sudo env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 \
  apt-get -y \
  -o Dpkg::Options::="--force-confdef" \
  -o Dpkg::Options::="--force-confold" \
  install "postgresql-${PG_MAJOR}" "postgresql-client-${PG_MAJOR}"

# --- verify ---
dpkg -l | egrep "postgresql-${PG_MAJOR}|postgresql-client-${PG_MAJOR}"
pg_lsclusters || true  # should show no clusters (empty)
echo "Step 1 OK"

# =============================================test=============================================
dpkg -l | egrep "postgresql-17|postgresql-client-17"
pg_lsclusters   # expect: no rows

