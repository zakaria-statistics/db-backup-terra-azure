PG_MAJOR=17
PPGDATA="${DATA_MNT}/${PG_MAJOR}/main"
sudo systemctl stop postgresql

# safest way: delete only contents (including dotfiles), not the directory
sudo find "$PGDATA" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
sudo test -z "$(sudo ls -A "$PGDATA")" && echo "PGDATA empty"
