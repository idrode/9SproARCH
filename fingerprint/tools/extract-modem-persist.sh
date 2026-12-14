#!/bin/bash
# Read-only copy of the modem_a firmware (QTEE trusted apps) and the persist
# partition (factory calibration) into ~/fp-re.
set -euo pipefail
OUT=/home/ander/fp-re
mkdir -p "$OUT/firmware_mnt" "$OUT/persist"
MNT=$(mktemp -d)
mount -o ro /dev/disk/by-partlabel/modem_a "$MNT"
cp -a "$MNT/." "$OUT/firmware_mnt/"
umount "$MNT"
mount -o ro,noload /dev/disk/by-partlabel/persist "$MNT"
cp -a "$MNT/." "$OUT/persist/"
umount "$MNT"
rmdir "$MNT"
chown -R ander:ander "$OUT/firmware_mnt" "$OUT/persist"
chmod -R u+rwX "$OUT/firmware_mnt" "$OUT/persist"
echo "OK"; du -sh "$OUT/firmware_mnt" "$OUT/persist"
