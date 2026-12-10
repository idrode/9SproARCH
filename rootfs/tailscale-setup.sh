#!/bin/sh
# Installs Tailscale on the phone. Run once with sudo; then `tailscale login`
# as the normal user (made tailscaled's operator here, so the quick settings
# button can turn it on and off without root).
set -e
[ "$(id -u)" = 0 ] && [ -n "$SUDO_USER" ] || { echo "run it with sudo" >&2; exit 1; }
here=$(dirname "$(readlink -f "$0")")
pacman -S --needed --noconfirm tailscale
install -Dm644 "$here/systemd/tailscaled.service.d/nx769j.conf" \
    /etc/systemd/system/tailscaled.service.d/nx769j.conf
systemctl daemon-reload
systemctl enable tailscaled
systemctl restart tailscaled
tailscale set --operator="$SUDO_USER"
echo "OK: tailscaled $(systemctl is-active tailscaled). Now: tailscale login"
