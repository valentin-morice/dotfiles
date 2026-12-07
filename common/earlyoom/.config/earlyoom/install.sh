#!/usr/bin/env bash
# Install earlyoom's settings (earlyoom.default, next to this script) and
# restart it. Run:  sudo bash ~/.config/earlyoom/install.sh   (safe to re-run)
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "run with sudo" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
pacman -S --needed --noconfirm earlyoom
install -m 644 "$here/earlyoom.default" /etc/default/earlyoom
systemctl enable earlyoom.service
systemctl restart earlyoom.service
systemctl --no-pager --lines=0 status earlyoom.service
