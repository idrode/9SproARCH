#!/bin/sh
# coin-icons.sh DIR COIN...: the icons of these coins in DIR, as hyperV keeps
# them (PNG, 128 px), fetching those missing. A line for each: "ok COIN",
# "none COIN" (there is no icon) or "later COIN" (no network).
dir=$1; shift
mkdir -p "$dir" || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
for c; do
    case $c in ''|*[!A-Za-z0-9]*) echo "none $c"; continue;; esac
    [ -s "$dir/$c.png" ] && { echo "ok $c"; continue; }
    # 1000PEPE and kPEPE are PEPE
    n=$(printf %s "$c" | sed -E 's/^(1000000|1000|k)([A-Z])/\2/')
    curl -sf -m 15 --max-filesize 2000000 -o "$tmp/i.svg" "https://app.hyperliquid.xyz/coins/$n.svg" || { echo "later $c"; continue; }
    # a coin without icon gets the web page instead
    if rsvg-convert -w 128 -h 128 -a "$tmp/i.svg" -o "$tmp/i.png" 2>/dev/null && [ -s "$tmp/i.png" ]; then
        cp "$tmp/i.png" "$dir/.$c.$$" && mv "$dir/.$c.$$" "$dir/$c.png" && echo "ok $c"
    else echo "none $c"; fi
done
