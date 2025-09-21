# Prep archive & backup dirs (once)
DATA_MNT=/mnt/pgdata
sudo -u postgres mkdir -p "${DATA_MNT}/wal-archive" "${DATA_MNT}/backups"
sudo chown -R postgres:postgres "${DATA_MNT}"

# Set parameters (Debian-friendly)
sudo pg_conftool 17 main set wal_level        'replica'
sudo pg_conftool 17 main set archive_mode     'on'
sudo pg_conftool 17 main set archive_command  "test ! -f ${DATA_MNT}/wal-archive/%f && cp %p ${DATA_MNT}/wal-archive/%f"
sudo pg_conftool 17 main set archive_timeout  '60s'

# Restart ⏱️ ~2–3s
sudo systemctl restart postgresql


# =============================================test=============================================
sudo -u postgres psql -c "SHOW wal_level; SHOW archive_mode; SHOW archive_command; SHOW archive_timeout;"
# Stats before
sudo -u postgres psql -x -c "SELECT archived_count,last_archived_wal,last_archived_time FROM pg_stat_archiver;"
# Force a rotation and wait ~2s
sudo -u postgres psql -c "SELECT pg_switch_wal();"; sleep 2
# Stats after + file exists?
sudo -u postgres psql -x -c "SELECT archived_count,last_archived_wal,last_archived_time FROM pg_stat_archiver;"
ls -lh "${DATA_MNT}/wal-archive" | tail
