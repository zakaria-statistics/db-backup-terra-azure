# adjust if your data disk is different
DATA_MNT=/mnt/mysqldata
MYSQL_DATADIR=$DATA_MNT/data        # actual files live here
MYSQL_BIND=/var/lib/mysql           # MySQL will use this (bind-mounted)
BINLOG_DIR=$MYSQL_BIND/binlog       # under bind mount to avoid AppArmor issues
BACKUP_ROOT=$DATA_MNT/backups
sudo groupadd mysql
sudo useradd -r -g mysql -s /bin/false mysql
sudo install -d -o mysql -g mysql "$DATA_MNT" "$MYSQL_DATADIR" "$BACKUP_ROOT"

======================================================================

sudo apt-get update
sudo apt-get install -y mysql-server
sudo systemctl enable --now mysql
sudo mysql -e "SELECT VERSION();"


=======================================================================

# Stop, migrate, bind-mount
sudo systemctl stop mysql
sudo rsync -a $MYSQL_BIND/ $MYSQL_DATADIR/

# Persist the bind mount
grep -q "$MYSQL_DATADIR $MYSQL_BIND none bind 0 0" /etc/fstab || \
  echo "$MYSQL_DATADIR $MYSQL_BIND none bind 0 0" | sudo tee -a /etc/fstab

sudo mount -a
sudo chown -R mysql:mysql "$MYSQL_BIND" "$MYSQL_DATADIR"
sudo systemctl start mysql

# Verify
mount | grep "$MYSQL_BIND"
sudo ls -ld "$MYSQL_BIND" "$MYSQL_DATADIR"


=======================================================================

# binlog directory
sudo install -d -o mysql -g mysql "$BINLOG_DIR"

# Edit server config
sudo cp /etc/mysql/mysql.conf.d/mysqld.cnf /etc/mysql/mysql.conf.d/mysqld.cnf.bak

sudo awk '
  BEGIN{inmysqld=0}
  /^\[mysqld\]/{inmysqld=1; print; next}
  /^\[/{inmysqld=0}
  {print}
  END{
    if(!inmysqld) print ""
    print "[mysqld]"
    print "server_id = 1"
    print "log_bin = '"$BINLOG_DIR"'/mysql-bin"
    print "binlog_format = ROW"
    print "binlog_row_image = FULL"
    print "binlog_expire_logs_seconds = 604800"
    print "sync_binlog = 1"
    print "innodb_flush_log_at_trx_commit = 1"
  }' /etc/mysql/mysql.conf.d/mysqld.cnf.bak | sudo tee /etc/mysql/mysql.conf.d/mysqld.cnf >/dev/null

sudo systemctl restart mysql

# Sanity
sudo mysql -e "SHOW VARIABLES LIKE 'log_bin%';"
sudo mysql -e "SHOW VARIABLES LIKE 'binlog_format';"
sudo mysql -e "SHOW MASTER STATUS;"

=======================================================================

sudo mysql <<'SQL'
SET GLOBAL time_zone = '+00:00';
CREATE DATABASE IF NOT EXISTS appdb;
USE appdb;
CREATE TABLE IF NOT EXISTS customers(
  id INT PRIMARY KEY,
  name VARCHAR(64) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO customers (id,name) VALUES (1,'Alice'),(2,'Bob')
ON DUPLICATE KEY UPDATE name=VALUES(name);
SQL

sudo mysql -e "SELECT * FROM appdb.customers;"

=======================================================================

# Add Percona repo and install xtrabackup
sudo apt-get install -y curl gnupg2 lsb-release
curl -fsSLO https://repo.percona.com/apt/percona-release_latest.jammy_all.deb
sudo dpkg -i percona-release_latest.jammy_all.deb
sudo percona-release enable-only tools release
sudo apt-get update
sudo apt-get install -y percona-xtrabackup-80
xtrabackup --version


=======================================================================


sudo mysql -e "
CREATE USER IF NOT EXISTS 'xbk'@'localhost' IDENTIFIED BY 'Str0ng!Pass';
GRANT RELOAD, PROCESS, LOCK TABLES, REPLICATION CLIENT ON *.* TO 'xbk'@'localhost';
GRANT BACKUP_ADMIN ON *.* TO 'xbk'@'localhost';
GRANT SELECT ON performance_schema.keyring_component_status TO 'xbk'@'localhost';
GRANT SELECT ON performance_schema.log_status TO 'xbk'@'localhost';
GRANT SELECT ON performance_schema.replication_group_members TO 'xbk'@'localhost';
FLUSH PRIVILEGES;
"
sudo mysql -e "SHOW GRANTS FOR 'xbk'@'localhost';"

=======================================================================

TS=$(date -u +%F-%H%M%SZ)
FULL_DIR="$BACKUP_ROOT/full-$TS"

# Full backup (note the quoted password as requested)
sudo xtrabackup --backup --user=xbk --password='Str0ng!Pass' --target-dir="$FULL_DIR"

# Prepare (apply redo) so it's restore-ready
sudo xtrabackup --prepare --target-dir="$FULL_DIR"

# Record start binlog coords from the backup
echo "== xtrabackup_binlog_info =="
sudo cat "$FULL_DIR/xtrabackup_binlog_info"
read START_FILE START_POS < <(sudo awk '{print $1,$2}' "$FULL_DIR/xtrabackup_binlog_info")
echo "Start from: $START_FILE @ $START_POS"


=======================================================================


LOG=/tmp/mysql-pitr-times.txt; : > "$LOG"

# Carol
sudo mysql -e "INSERT INTO appdb.customers (id,name) VALUES (3,'Carol')
               ON DUPLICATE KEY UPDATE name=VALUES(name);"
T1=$(sudo mysql -Nse "SELECT DATE_FORMAT(UTC_TIMESTAMP(), '%Y-%m-%dT%H:%i:%sZ');")
echo "T1=$T1" | tee -a "$LOG"

# Dan
sudo mysql -e "INSERT INTO appdb.customers (id,name) VALUES (4,'Dan')
               ON DUPLICATE KEY UPDATE name=VALUES(name);"
T2=$(sudo mysql -Nse "SELECT DATE_FORMAT(UTC_TIMESTAMP(), '%Y-%m-%dT%H:%i:%sZ');")
echo "T2=$T2" | tee -a "$LOG"

# Eve
sudo mysql -e "INSERT INTO appdb.customers (id,name) VALUES (5,'Eve')
               ON DUPLICATE KEY UPDATE name=VALUES(name);"
T3=$(sudo mysql -Nse "SELECT DATE_FORMAT(UTC_TIMESTAMP(), '%Y-%m-%dT%H:%i:%sZ');")
echo "T3=$T3" | tee -a "$LOG"

sudo mysql -e "SELECT * FROM appdb.customers ORDER BY id;"
cat "$LOG"

# IMPORTANT: close current binlog so Eve lives in a CLOSED file
sudo mysql -e "FLUSH LOGS;"; sleep 2
sudo mysql -e "SHOW BINARY LOGS;"
sudo ls -1 "$BINLOG_DIR" | tail



=======================================================================

sudo mysql -e "DROP DATABASE appdb;"
sudo mysql -e "SHOW DATABASES LIKE 'appdb';"   # should be empty


=======================================================================

# Stop MySQL and wipe everything EXCEPT the binlog directory



FULL_DIR=$(ls -1dt /mnt/mysqldata/backups/full-* | head -1)
echo "FULL_DIR=$FULL_DIR"

sudo systemctl stop mysql

# Snapshot binlogs OUTSIDE the datadir
BIN_SNAP=/mnt/mysqldata/binlog-snap-$(date -u +%F-%H%M%SZ)
sudo install -d -o mysql -g mysql "$BIN_SNAP"
sudo cp -av /var/lib/mysql/binlog/. "$BIN_SNAP"/
sudo ls -l "$BIN_SNAP" | tail -n +1


sudo find /var/lib/mysql -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
sudo test -z "$(sudo ls -A /var/lib/mysql)" && echo "datadir is empty"

# Copy back from the prepared full backup

sudo xtrabackup --defaults-file=/etc/mysql/my.cnf --copy-back --datadir="$MYSQL_BIND" --target-dir="$FULL_DIR"
sudo chown -R mysql:mysql "$MYSQL_BIND"



# Base is back (Alice,Bob only)
sudo systemctl start mysql
sudo systemctl is-active mysql
sudo mysql -e "SHOW DATABASES; SHOW VARIABLES LIKE 'datadir';"
sudo mysql -e "SELECT * FROM appdb.customers ORDER BY id;" 2>/dev/null || echo "appdb not yet visible (depends on backup timing)"

read START_FILE START_POS < <(sudo awk '{print $1,$2}' "$FULL_DIR/xtrabackup_binlog_info")
echo "Start from: $START_FILE @ $START_POS"

=======================================================================


# Stop time after Dan
T2=$(awk -F= '/^T2=/{print $2}' "$LOG")
STOP=$(date -u -d "$T2 + 5 seconds" '+%F %T'); echo "Stop at: $STOP UTC"

# Replay from the backup's start coords across the preserved binlogs
sudo bash -lc "mysqlbinlog --start-position=$START_POS --stop-datetime='$STOP' \
  $BIN_SNAP/$START_FILE $BIN_SNAP/mysql-bin.* | mysql"

sudo mysql -e "SELECT * FROM appdb.customers ORDER BY id;"   # expect ids 1..4

=======================================================================
