# Dark theme palette. Sourced via load.sh and consumed by theme-render
# through envsubst. To add a theme, copy this file to palettes/<name>.sh,
# change the values, and run `theme-switch <name>`.

# Backgrounds / foregrounds
export THEME_bg=#0d0d0d
export THEME_bg_alt=#141414
export THEME_bg_alt2=#1a1a1a
export THEME_bg_sel=#1c1c1c
# Distinct-region fill for the waybar workspace group + tray — bg_alt (the
# terminal bg) sits almost on top of bg in dark, so those sections vanished.
# bg_hover is the workspace :hover state (a step further from bg).
export THEME_bg_section=#202020
export THEME_bg_hover=#2e2e2e
export THEME_fg=#ffffff
export THEME_fg_soft=#d4d4d4
export THEME_muted=#888888
export THEME_muted_dim=#6e6e6e
export THEME_muted_warm=#aaaaaa
export THEME_highlight=#6c6c6c

# Accents
export THEME_accent=#5294e2
export THEME_secondary=#e0a552
export THEME_urgent=#ff5555

# Frozen prefix colours — IDENTICAL across light/dark by design. The waybar
# accent/muted text prefixes (VOL/WIFI/BT/BAT/MAIL + the MUTED/OFFLINE/… state
# words) live in the *config*, which has no flicker-free in-place reload. Pinning
# them to one cross-theme value keeps the rendered config byte-identical between
# themes, so a theme switch only rewrites the CSS — which waybar live-applies via
# reload_style_on_change with no reset. Mid-blue / mid-grey read on both grounds.
export THEME_accent_fixed=#3a7bc8
export THEME_muted_fixed=#808488
# Frozen secondary (gold) counterpart to accent_fixed — a deep gold that reads
# on both grounds (bright on near-black, dark enough on near-white).
export THEME_secondary_fixed=#c0851f
# Frozen red — the REC recording label. One value for both grounds (bright enough
# on near-black, dark enough on near-white), like the other *_fixed prefixes.
export THEME_urgent_fixed=#d63b30

# Terminal ANSI 16-color palette (consumed by ghostty.colors.tmpl).
# black stays dark and white stays light in BOTH themes so palette-driven TUIs
# (nmtui/newt, bluetooth TUIs) that paint with ANSI 0/7 stay legible; the six
# hues track the theme accents. blue == accent by design.
# ansi_black = the terminal background (THEME_bg_alt): curses apps that paint
# their background "black" (cmatrix) then blend into ghostty instead of
# showing a slightly lighter block. Was #1a1a1a.
export THEME_ansi_black=#141414
export THEME_ansi_red=#ff5555
export THEME_ansi_green=#6cc08b
export THEME_ansi_yellow=#e0a552
export THEME_ansi_blue=#5294e2
export THEME_ansi_magenta=#b48ead
export THEME_ansi_cyan=#5fb3c4
export THEME_ansi_white=#d4d4d4
export THEME_ansi_bright_black=#888888
export THEME_ansi_bright_red=#ff7b7b
export THEME_ansi_bright_green=#87d0a3
export THEME_ansi_bright_yellow=#ecc07d
export THEME_ansi_bright_blue=#6ba3e8
export THEME_ansi_bright_magenta=#c8a0c8
export THEME_ansi_bright_cyan=#7fc8d6
export THEME_ansi_bright_white=#ffffff

# "Visible but not focused" tint — the other screen's current workspace in
# waybar, and sway's client.focused_inactive titlebar. One key for both so the
# bar block and the window border carry the SAME cue: solid THEME_accent is the
# screen holding keyboard focus, this dimmer accent is the one that isn't.
# Roughly accent blended ~35% into bg_section, which keeps it unmistakably the
# accent hue while sitting well below the focused block. THEME_fg is the text
# colour over it in both consumers, so it must stay dark on the dark palette and
# pale on the light one.
export THEME_accent_muted=#31465f

# Borders
export THEME_border=#1f1f1f
export THEME_border_inactive=#333333
# Unfocused window border: a clear step lighter than the window (#141414), the
# mirror of light's step darker. #222222 sat too close and barely showed.
export THEME_border_unfocused=#333333
export THEME_border_med=#444444
export THEME_urgent_dark=#900000
# Text on the urgent (dark-red) titlebar. A dedicated key, not THEME_fg, so it
# stays legible on both palettes (fg is near-black on the light theme -> ~2:1).
export THEME_urgent_text=#ffffff
# Text on the FOCUSED (accent-fill) titlebar. Not THEME_fg: white-on-accent was
# only ~3.1:1 (dark accent is a light-ish blue), so the window title read weakly.
# The near-black bg colour on that lighter blue is ~6:1 — the same bg-on-accent
# trick waybar uses for its active workspace pill.
export THEME_accent_text=#0d0d0d

# Bare (no #) RRGGBBAA forms — swaynag.config.tmpl appends an alpha byte to each
# (bar bg, message text, and the accent/urgent bottom stroke + flat button
# labels). swaynag is the only consumer.
export THEME_fg_bare=ffffff
export THEME_bg_bare=0d0d0d
export THEME_accent_bare=5294e2
export THEME_urgent_bare=ff5555

# GTK / Qt. GTK3 reloads reliably only on a theme-NAME change, so dark uses the
# named Adwaita-dark (needs gnome-themes-extra) rather than the prefer-dark flag
# alone; GTK4/libadwaita + Qt follow gsettings color-scheme / the portal.
export THEME_gtk_theme=Adwaita-dark
export THEME_gtk_prefer_dark=1
export THEME_gtk_icon=Papirus-Dark
export THEME_gtk_color_scheme=prefer-dark

# VSCodium theme applied by theme-render (Claude Code follows the terminal via "auto")
export THEME_vscode="Dark 2026"

# git delta decoration colours follow the terminal light/dark (rendered into a
# git include; see delta.gitconfig.tmpl). Set the matching key "true".
export THEME_delta_dark=true
export THEME_delta_light=false

# Wallpaper (applied by theme-render)
export THEME_wallpaper="$HOME/Pictures/Wallpapers/harald-pliessnig-YSTegVN35Ss-unsplash.jpg"
