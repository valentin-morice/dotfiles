# dotfiles

[![ci](https://github.com/valentin-morice/dotfiles/actions/workflows/ci.yml/badge.svg)](https://github.com/valentin-morice/dotfiles/actions/workflows/ci.yml)

Personal configuration for an **Arch Linux + sway (Wayland)** desktop, managed with [GNU Stow](https://www.gnu.org/software/stow/). Commits are SSH-signed. CI lints every shell script (shellcheck), vets + builds the Go mail daemon, and enforces light/dark palette parity.

<!-- Optional: drop a screenshot of the rice here -->
<!-- ![desktop](docs/screenshot.png) -->

## Stack

| Role | Tool |
|------|------|
| Window manager | sway (mod = <kbd>Super</kbd>) |
| Status bar | waybar |
| Launcher | rofi (`Super+d`) |
| Terminal | ghostty (`Super+Return`) |
| Notifications | dunst |
| Compositor | sway (built-in) |
| Mail alert | waybar `custom/mail` (Go IMAP helper) |
| Lock / idle | swaylock-effects + swayidle |
| Screenshots | grim + slurp |
| Clipboard | wl-clipboard + cliphist (text & images) |
| Color temperature | gammastep |
| System info | fastfetch |
| Shell | zsh + Oh My Zsh |
| Multiplexer | tmux |
| Git/Docker TUIs | lazygit, lazydocker |
| AI coding | Claude Code (custom statusline, `show-image` mod) |

Pick **sway** at the ly login screen.

Font: **JetBrainsMono Nerd Font**.

## Layout

One Stow package per tool, each mirroring `$HOME`, grouped into two Stow
*directories*: `common/` (WM-neutral) and `wayland/` (sway session).
For example `wayland/sway/.config/sway/config` → `~/.config/sway/config`
(stowed with `stow -d wayland sway`).

```
common/   applications  bash  bin  claude  fontconfig  ghostty  git  imap
          lazydocker  lazygit  nvim  startpage  systemd  theme  tmux  xdg  zsh
wayland/  gammastep  kanshi  portal  sway  waybar
```

The IMAP mail backend (`common/imap` → the `imap-daemon` Go module at
`~/.config/imap/`, plus its `imap.env` secret) is display-agnostic: it writes
`$XDG_RUNTIME_DIR/imap.txt`, which the `waybar` `custom/mail` module just reads.

`dunst`, `fastfetch`, `bluetuith`, and `qt6ct` have no package of their own — their configs are *generated* by `theme-render` from the active palette, not stowed. (`bluetuith` renders in truecolor so it can't follow the terminal palette, and it rewrites its config in HJSON on exit; the template carries its keybindings too, and it picks up colours on next launch.) The `sway` colours (`colors.conf`), and the whole `waybar` `config` + `style.css`, are likewise theme-rendered (gitignored). Each package ships the `~/.local/bin` helpers its config calls: `sway` → `idle.sh` (swayidle) + `screenshot` / `screenrecord` / `dropdown-term` / `keybind-help`; `waybar` → `launch.sh` + `waybar-mail` / `-dnd` / `-nightlight` / `-recording` / `-vpn` / `-window`. (`verify-wayland`, a session self-test, lives in the `bin` package.)

`nvim` follows the theme through its own colorscheme, `graphite` (`colors/graphite.lua` in the nvim package): `theme-render` renders the palette into `lua/theme/palette.lua` (gitignored, like ghostty's `colors`), and the colorscheme — plus a matching lualine theme — maps it onto the editor. One adaptive scheme serves both palettes; `Normal` is exactly the terminal's fg/bg so the editor is seamless in the terminal. Running instances recolour live: theme-render pushes `require("theme").reload()` over each instance's RPC socket (`$XDG_RUNTIME_DIR/nvim.*.0`), the same idea as zathura's D-Bus `SourceConfig` push. Before the first render the colorscheme falls back to an embedded copy of the dark palette, so a fresh clone starts clean.

`tmux` follows the theme the same way: `theme-render` renders the palette into `~/.config/tmux/theme.conf`, which only sets `@theme_*` user options (accent, green, secondary, muted + the pill text colour); `.tmux.conf` sources it and its status/border styles reference them as `#{@theme_*}`, expanded at draw time. A theme switch re-sources that one file into the running server, so every attached client recolours live. (Named ANSI colours weren't enough: `black` stays near-black on both palettes by design, so black-on-accent pills lost contrast on light.)

Packages bundle their own `~/.local/bin` helpers where the config needs them: `theme` ships `theme-switch`/`theme-render`/`lock`. These deploy automatically with their package.

`claude` also ships Claude Code mods under `~/.config/claude-mods/`, loaded by `CLAUDE_CODE_PLUGIN_DIRS` in `settings.json`. `show-image` gives Claude a `show` tool that draws a picture inline in the terminal under the tool call (Ghostty's kitty graphics; `magick` converts any format to a PNG cached in `~/.cache/claude-show-image/`). CI validates and tests every mod with `claude plugin validate` / `claude plugin test`.

`systemd` holds the `imap.service` user unit that runs the shared mail daemon (`imap-daemon`, built from the `common/imap` package), and `vpn-portforward.service` (Proton VPN port forwarding, optional — see Post-install). It's stowed by `install.sh`, but **enabling** it is left to you (it needs real IMAP credentials first — see Post-install).

`common/bin` holds the remaining personal `~/.local/bin` helpers that aren't tied to one config: volume/brightness/mic notifiers, the DND and VPN toggles, a clipboard notifier + history browser, the rofi menus (clipboard, power-profile, power, window, emoji) + their shared `rofi-card-theme.sh`, and the `verify-wayland` self-test. It **is** deployed by `install.sh` — the always-stowed `sway`/`waybar`/`dunst` configs bind and exec these helpers, so leaving it out would ship dead keys and menus.

## Install

```sh
git clone git@github.com:valentin-morice/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./install.sh
```

`install.sh` is idempotent: it installs every dependency (routing both repo and
AUR packages through your AUR helper), stows all packages, pins the repo-local
git signing identity, scaffolds the IMAP mail secret (chmod 600), builds the
`imap-daemon` mail backend, enables the `batsignal`/`thunar` session units, and
renders the theme. Re-run it any time. It requires an AUR helper (`paru`/`yay`)
to already be present, and should be run as your normal user — not with sudo. It
does **not** enable the mail daemon's user service (it'd restart-loop without
real credentials) — do that yourself after filling in `imap.env` (see
Post-install).

### Manual install

Without the script, stow each group (the `-d` flag is the Stow directory; the
target is `$HOME`):

```sh
stow -d common  -t ~ applications bash bin claude fontconfig ghostty git imap lazydocker lazygit nvim startpage systemd theme tmux xdg zsh
stow -d wayland -t ~ gammastep kanshi portal sway waybar
```

Stow one package with `stow -d <group> <name>`, remove one with `stow -d <group> -D <name>`. Then install the dependencies below and follow Post-install.

### Dependencies

Wayland core: `sway swaybg swayidle swaylock-effects waybar gammastep grim slurp jq wl-clipboard cliphist wtype rofi xorg-xwayland xdg-desktop-portal-wlr` (`swaylock-effects` is AUR; `rofi` is the launcher/dmenu backend; `cliphist` is the clipboard history, `wtype` lets the emoji picker type its pick)
Session plumbing the sway config execs: `awww` (wallpaper daemon, AUR) `gpu-screen-recorder` (screen recording) `kanshi` (output profiles) `dex` (XDG autostart) `polkit-gnome` (auth agent) `sway-audio-idle-inhibit-git` (AUR) `batsignal` (battery notifier, AUR) `xdg-user-dirs`
Apps + font: `chromium thunar thunar-volman gvfs zathura zathura-pdf-mupdf nsxiv vscodium-bin` (`vscodium-bin` is AUR) · `ttf-jetbrains-mono-nerd` — the font every config names
WM-neutral: `ghostty dunst fastfetch zsh tmux stow`
Hardware keys: `playerctl` (media) · `brightnessctl` (brightness, also used by the idle-dim) · a PulseAudio-compatible server for `pactl` volume control (e.g. `pipewire-pulse`)
Shell CLI: `zoxide fzf fd eza bat git-delta` (plus `nvm`, `bun`)
TUIs/other: `lazygit lazydocker` (`lazydocker` is AUR)
Editor: `neovim ripgrep unzip` — the `nvim` package is a LazyVim config (pickers need `ripgrep`/`fd`, the git UI is `lazygit`). Language servers, formatters and debuggers are **not** system packages: Mason installs them per-user under `~/.local/share/nvim/mason` on first use, extracting with `unzip`. `lua/config/options.lua` puts that bin dir on `PATH` at startup so Mason-managed tools resolve before Mason itself lazy-loads.
Build: `go` — compiles `imap-daemon`, the mail backend (see Post-install)
Theming: `xdg-desktop-portal-gtk gnome-themes-extra papirus-icon-theme` — live GTK light-dark on `theme-switch` (GTK3 via the xdg settings portal). Qt apps get the light/dark hint via `QT_QPA_PLATFORMTHEME=xdgdesktopportal`, which QtWebEngine content follows live, but a Qt Widgets window keeps its launch-time palette until restarted · `qt6ct` (optional: live palette for Qt apps that opt in, today qBittorrent via its `.desktop` override)
Signing/secrets: `1password` + `1password-cli` (SSH agent & commit signing)
`bin` helpers: `power-profiles-daemon` (rofi-profile) · `wl-clipboard` + `cliphist` + `imagemagick` (clip-notify / rofi-clip; imagemagick thumbnails image clips) · `libnotify` for `notify-send` (volume/brightness/mic notifiers) · `proton-vpn-cli` (optional: `vpn-toggle` / `rofi-vpn` + the waybar VPN icon, which hides itself without it) · `libnatpmp` + `qbittorrent` (optional: `vpn-portforward`, see Post-install) — `pactl`/`brightnessctl` are already listed above

## Post-install (not tracked in the repo)

`install.sh` automates the first and third items below (scaffolding `imap.env`,
building the helper, and pinning the local git identity). They're documented
here for the manual path and for reference. The **wallpaper** is always manual.

- **Mail backend** needs `~/.config/imap/imap.env` (gitignored, in the
  `common/imap` package). The script writes a template; fill in real values:
  ```sh
  IMAP_USER=you@example.com
  IMAP_HOST=imap.example.com
  IMAP_PASS=your-app-password
  ```
  Then build the daemon (Go required): `cd ~/.config/imap && go build -o ~/.local/bin/imap-daemon`. It's run by the tracked `imap.service` user unit (`systemd` package) — once `imap.env` holds real values, enable it:
  ```sh
  systemctl --user enable --now imap.service
  ```
  The daemon writes `$XDG_RUNTIME_DIR/imap.txt`; the waybar `custom/mail` module (`waybar-mail`, in the `waybar` package) just reads it — already in place, no extra step.
- **VPN port forwarding** (optional; Proton Plus or higher). The waybar VPN
  click opens a country picker (`rofi-vpn`, fastest P2P server in the picked
  country), right-click toggles the fastest P2P server; `vpn-portforward.service`
  (`systemd` package) keeps that server's forwarded port alive over NAT-PMP and
  sets it as qBittorrent's listen port. One-time setup:
  ```sh
  protonvpn signin
  protonvpn config set port-forwarding on
  systemctl --user enable --now vpn-portforward.service
  ```
  In qBittorrent: enable the Web UI on `127.0.0.1` port `18089` with *Bypass
  authentication for clients on localhost*, bind *Network interface* to
  `proton0` (so torrents can't leave outside the tunnel), and turn off
  UPnP / NAT-PMP. The port shows in the VPN icon's tooltip.
- **Wallpaper** is not included; drop one under `~/Pictures/Wallpapers/` (path set per-palette in `~/.config/theme/palettes/*.sh`).
- **Commit signing** uses a 1Password-held SSH key (`op-ssh-sign`). Because this repo *tracks its own `~/.gitconfig`* via symlink, a history rewrite (e.g. `git rebase`) rewinds that file mid-operation and breaks identity/signing. Fix on a fresh clone — set them in the repo's **local** config (the script reads these straight from the tracked gitconfig):
  ```sh
  git config --local user.name "valentin"
  git config --local user.email "valentin@morice.live"
  git config --local user.signingkey "ssh-ed25519 AAAA…"
  git config --local gpg.format ssh
  git config --local gpg.ssh.program /opt/1Password/op-ssh-sign
  git config --local commit.gpgsign true
  ```

## Conventions

Helper sources live under `~/.config/<tool>/`; built binaries go to `~/.local/bin/`.
