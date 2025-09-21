#!/usr/bin/env bash
set -euxo pipefail
DATA_MNT="${DATA_MNT:-/mnt/pgdata}"
AZ_LUN="${AZ_LUN:-/dev/disk/azure/scsi1/lun0}"

# resolve real device (e.g., /dev/sdc)
DEV="$(readlink -f "${AZ_LUN}")"
echo "Base device: ${DEV}"

# create single GPT partition if missing
if [ ! -b "${DEV}1" ]; then
  sudo parted -s "${DEV}" mklabel gpt mkpart primary ext4 0% 100%
  sudo partprobe "${DEV}" || true
  sudo udevadm settle
  for i in {1..30}; do [ -b "${DEV}1" ] && break; sleep 1; done
fi

# make ext4 filesystem if none exists yet
if [ -z "$(sudo blkid -s TYPE -o value ${DEV}1)" ]; then
  sudo mkfs.ext4 -F "${DEV}1"
fi

# mount at /mnt/pgdata and persist in fstab
sudo mkdir -p "${DATA_MNT}"
UUID="$(sudo blkid -s UUID -o value "${DEV}1")"
grep -q "${UUID}" /etc/fstab || echo "UUID=${UUID} ${DATA_MNT} ext4 defaults,nofail 0 2" | sudo tee -a /etc/fstab
sudo mount -a
sudo chown -R postgres:postgres "${DATA_MNT}"

# --- verify ---
lsblk -o NAME,PATH,SIZE,FSTYPE,MOUNTPOINT "${DEV}"
df -h "${DATA_MNT}"
grep "${DATA_MNT}" /etc/fstab
echo "Step 2 OK"

# =================================test=============================================
lsblk -o NAME,PATH,SIZE,FSTYPE,MOUNTPOINT "$(readlink -f /dev/disk/azure/scsi1/lun0)"
df -h /mnt/pgdata
grep /mnt/pgdata /etc/fstab
# expect: ... sdc1 ext4 mounted on /mnt/pgdata; fstab has a UUID line
