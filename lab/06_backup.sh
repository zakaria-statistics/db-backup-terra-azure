DATA_MNT=/mnt/pgdata
BACK="${DATA_MNT}/backups/base-$(date -u +%F-%H%M%SZ)"
sudo -u postgres pg_basebackup -D "$BACK" -Fp -R -X none -c fast
# Rotate a WAL so the boundary is clean; give ~2s for archiver to copy it
sudo -u postgres psql -c "SELECT pg_switch_wal();"; sleep 2


# ==============================================test=============================================
test -d "$BACK" && echo "Base backup at: $BACK"
sudo -u postgres psql -x -c "SELECT archived_count,last_archived_wal,last_archived_time FROM pg_stat_archiver;"
ls -lh "${DATA_MNT}/wal-archive" | tail
