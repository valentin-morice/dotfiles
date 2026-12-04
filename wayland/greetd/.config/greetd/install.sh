#!/usr/bin/env bash
# Boot splash + login screen, in one go:
#   1. Plymouth (bgrt theme: the ASUS firmware logo + spinner) in the initramfs
#   2. GRUB: `splash` + quieter kernel line, menu hidden (hold Esc to get it)
#   3. greetd + a Quickshell greeter (under a bare Hyprland) replacing ly
#
# Run:   sudo bash ~/.config/greetd/install.sh        (safe to re-run)
# Source: this folder (dotfiles wayland/greetd); installs copies into /etc/greetd
# because the greeter user cannot read ~.
# Takes effect on the next boot. Originals are kept as *.pre-splash.
#
# Undo the login switch:  systemctl disable greetd && systemctl enable ly@tty1
# If the greeter won't come up: Ctrl+Alt+F2 gives a plain tty login.

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)

[[ $EUID -eq 0 ]] || { echo "run with sudo" >&2; exit 1; }
user=${SUDO_USER:?run with sudo from your own account, not a root shell}
home=$(getent passwd "$user" | cut -d: -f6)
ushell=$(getent passwd "$user" | cut -d: -f7)
qs_src=$home/.config/quickshell

for f in Theme.qml Label.qml Icon.qml TextField.qml IconButton.qml; do
    [[ -f $qs_src/$f ]] || { echo "missing $qs_src/$f" >&2; exit 1; }
done

backup() { [[ -e $1 && ! -e $1.pre-splash ]] && cp -a "$1" "$1.pre-splash" || true; }
step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

step "Packages"
pacman -S --needed --noconfirm plymouth greetd

step "mkinitcpio: plymouth hook after udev"
conf=/etc/mkinitcpio.conf
backup "$conf"
if ! grep -qE '^HOOKS=.*\bplymouth\b' "$conf"; then
    sed -i -E '/^HOOKS=/ s/\budev\b/udev plymouth/' "$conf"
fi
grep -E '^HOOKS=' "$conf"

step "Plymouth theme: bgrt"
plymouth-set-default-theme bgrt

step "GRUB: splash, quiet boot, hidden menu"
grub=/etc/default/grub
backup "$grub"
for arg in quiet splash rd.udev.log_level=3 vt.global_cursor_default=0; do
    if ! grep -qE "^GRUB_CMDLINE_LINUX_DEFAULT=.*[ \"]${arg//./\\.}[ \"]" "$grub"; then
        sed -i -E "/^GRUB_CMDLINE_LINUX_DEFAULT=/ s/\"\$/ $arg\"/" "$grub"
    fi
done
# 1s, not 0: with 0 GRUB never looks for the Esc key, and a way back to the
# menu matters while kernel options are still being tried.
sed -i -E 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=1/; s/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=hidden/' "$grub"
grep -E '^GRUB_(CMDLINE_LINUX_DEFAULT|TIMEOUT|TIMEOUT_STYLE)=' "$grub"

step "Greeter files in /etc/greetd"
dest=/etc/greetd/quickshell
install -d -m755 "$dest"
for f in Theme.qml Label.qml Icon.qml TextField.qml IconButton.qml; do
    install -m644 "$qs_src/$f" "$dest/$f"
done
# palette.json is 600 in your config (greeter can't read it there); the
# greeter keeps the colours of the theme active when this script ran.
[[ -f $qs_src/palette.json ]] && install -m644 "$qs_src/palette.json" "$dest/palette.json"
# The active theme's wallpaper (THEME_wallpaper, as theme-render/lock use it),
# copied in for the same reason. Missing → plain palette background.
wall=$(runuser -u "$user" -- env HOME="$home" sh -c '. "$HOME/.config/theme/load.sh" 2>/dev/null; printf %s "${THEME_wallpaper:-}"' || true)
wname=""
rm -f "$dest"/wallpaper.*
if [[ -n $wall && -r $wall ]]; then
    wname="wallpaper.${wall##*.}"
    install -m644 "$wall" "$dest/$wname"
fi
# Avatar: ~/.face (the usual login-screen convention), else AccountsService's
# icon. ~/.face has no extension, so name the copy by its real type.
aname=""
rm -f "$dest"/avatar.*
for face in "$home/.face" "/var/lib/AccountsService/icons/$user"; do
    [[ -r $face ]] || continue
    case $(file -b --mime-type "$face") in
        image/png) ext=png ;; image/jpeg) ext=jpg ;; image/webp) ext=webp ;; *) continue ;;
    esac
    aname="avatar.$ext"
    install -m644 "$face" "$dest/$aname"
    break
done
sed -e "s|@USER@|$user|; s|@SHELL@|$ushell|; s|@WALLPAPER@|$wname|; s|@AVATAR@|$aname|" "$here/shell.qml" > "$dest/shell.qml"
chmod 644 "$dest/shell.qml"

bg=$(grep -oE '"bg": *"#[0-9a-fA-F]{6}"' "$dest/palette.json" 2>/dev/null | grep -oE '[0-9a-fA-F]{6}' || echo 0d0d0d)
sed "s|@BG@|$bg|" "$here/hyprland.lua" > /etc/greetd/hyprland.lua
chmod 644 /etc/greetd/hyprland.lua

backup /etc/greetd/config.toml
# greetd runs the command via sh -c with tty1 as stdout: silence the greeter's
# Hyprland or its logs show between greeter and session.
cat > /etc/greetd/config.toml <<'EOF'
[terminal]
vt = 1

[default_session]
command = "start-hyprland -- -c /etc/greetd/hyprland.lua >/dev/null 2>&1"
user = "greeter"
EOF

# Hyprland and Quickshell write cache/state under the greeter's home.
ghome=$(getent passwd greeter | cut -d: -f6)
if [[ -n $ghome && $ghome != / && $ghome != /nonexistent ]]; then
    install -d -m755 -o greeter -g greeter "$ghome"
fi

runuser -u greeter -- Hyprland --verify-config -c /etc/greetd/hyprland.lua || {
    echo "greeter Hyprland config failed to verify; stopping before the switch" >&2
    exit 1
}

step "Rebuilding initramfs + grub.cfg"
mkinitcpio -P
grub-mkconfig -o /boot/grub/grub.cfg

step "Login manager: ly -> greetd (from next boot)"
systemctl disable ly@tty1.service 2>/dev/null || true
systemctl enable greetd.service

cat <<EOF

Done. Reboot to see it: firmware logo -> Plymouth -> greeter -> $user's session.
Preview the greeter now, from your session:  qs -p $dest   (Esc quits)
After a theme switch, re-run this script to refresh the greeter's colours + wallpaper
(same after changing ~/.face, your avatar).
EOF
