LOG=/tmp/pitr-times.txt; : > "$LOG"

# T1
sudo -u postgres psql -d appdb -c "INSERT INTO customers VALUES (3,'Carol');"
date -u +"T1=%F %T" | tee -a "$LOG"

# T2 (we want to include Dan, so take the time AFTER the insert)
sudo -u postgres psql -d appdb -c "INSERT INTO customers VALUES (4,'Dan');"
date -u +"T2=%F %T" | tee -a "$LOG"

# T3
sudo -u postgres psql -d appdb -c "INSERT INTO customers VALUES (5,'Eve');"
date -u +"T3=%F %T" | tee -a "$LOG"

echo "Saved times:"; cat "$LOG"



# =============================================test=============================================
sudo -u postgres psql -d appdb -c "TABLE customers;"
# Expect ids 1..5 now
