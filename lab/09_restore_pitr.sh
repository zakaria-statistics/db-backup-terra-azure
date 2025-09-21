# compute target safely (T2 + 5s cushion; T2 has 'Z')
T2=$(awk -F= '/^T2=/{print $2}' /tmp/pitr-times.txt)
T_TARGET=$(date -u -d "${T2}Z + 5 seconds" '+%F %T'); echo "Target: $T_TARGET UTC"

# restore latest base (list as postgres to avoid perms)
BACK=$(sudo -u postgres bash -lc 'ls -1d /mnt/pgdata/backups/base-* | tail -1')
sudo -u postgres rsync -a "$BACK"/ "${PGDATA}"/

# write clean recovery settings; *do not* have standby.signal for archive PITR
sudo rm -f "${PGDATA}/standby.signal"
sudo bash -c "cat > '${PGDATA}/postgresql.auto.conf' <<EOF
restore_command = 'cp ${DATA_MNT}/wal-archive/%f %p'
recovery_target_time = '${T_TARGET}'
recovery_target_action = 'promote'
EOF"
sudo -u postgres touch "${PGDATA}/recovery.signal"

sudo systemctl start postgresql
sleep 5

sudo -u postgres psql -Atc "SELECT pg_is_in_recovery();"    # expect: f
sudo -u postgres psql -d appdb -c "TABLE customers;"         # expect: 1..4 (Eve absent)
