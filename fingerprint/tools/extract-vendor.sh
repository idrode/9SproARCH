#!/bin/bash
# Read-only extraction of the stock vendor/odm partitions from super (sda7)
# into ~/fp-re, to look for the Goodix fingerprint TA and HAL.
set -euo pipefail
OUT=/home/ander/fp-re
SUPER=/dev/disk/by-partlabel/super
mkdir -p "$OUT/img" "$OUT/vendor" "$OUT/odm"

lpdump "$SUPER" > "$OUT/lpdump.txt"
for p in vendor_a odm_a vendor_dlkm_a; do
  if grep -q "Name: $p\$" "$OUT/lpdump.txt"; then
    lpunpack -p "$p" "$SUPER" "$OUT/img/"
  fi
done

MNT=$(mktemp -d)
for p in vendor odm; do
  img="$OUT/img/${p}_a.img"
  [ -f "$img" ] || continue
  mount -o ro,loop "$img" "$MNT"
  cp -a "$MNT/." "$OUT/$p/"
  umount "$MNT"
done
rmdir "$MNT"
chown -R ander:ander "$OUT"
echo "OK"; du -sh "$OUT"/*
