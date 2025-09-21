sudo -u postgres createdb appdb -O postgres || true
sudo -u postgres psql -d appdb -c "CREATE TABLE IF NOT EXISTS customers(id int primary key, name text);"
sudo -u postgres psql -d appdb -c "INSERT INTO customers VALUES (1,'Alice'),(2,'Bob') ON CONFLICT DO NOTHING;"


# ==============================================test=============================================
sudo -u postgres psql -d appdb -c "TABLE customers;"
