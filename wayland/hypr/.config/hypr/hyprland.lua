-- Hyprland 0.57 config (Lua). A port of ~/.config/sway/config: same keys, same
-- apps, same session services; sway stays installed as the other ly login.
--
-- Shell: Quickshell (bar, menus, notifications, launcher, OSD) — compositor-
-- agnostic via Compositor.qml, started with the same systemd target as on sway.
-- Look: "subtle" — 12px corners like the Quickshell cards, short animations,
-- no blur, shadows on floating windows only. Each is one line below.
--
-- Check without logging in:  Hyprland --verify-config -c ~/.config/hypr/hyprland.lua
-- Theme colours come from colors.lua, rendered by theme-render (palettes).

local home = os.getenv("HOME")
local bin = home .. "/.local/bin/"
local mod = "SUPER"

-- theme-render writes { active = "#rrggbb", … }; Hyprland wants rgb(rrggbb).
local ok, colors = pcall(dofile, home .. "/.config/hypr/colors.lua")
if not ok then colors = { active = "#5294e2", inactive = "#222222", urgent = "#900000" } end
local function rgb(hex) return "rgb(" .. hex:gsub("^#", "") .. ")" end

---------------------------------------------------------------------------
-- Monitors (kanshi handles docked layouts, as on sway)
---------------------------------------------------------------------------
-- Scale 1 everywhere, like sway: "auto" picked 1.5 for the 13" 1920x1200
-- panel and blew the whole interface up.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", "24")

---------------------------------------------------------------------------
-- Look & feel
---------------------------------------------------------------------------
hl.config({
    general = {
        -- sway: gaps inner 10 → 5 per side here (10 between windows).
        gaps_in = 5,
        -- The Quickshell bar reserves 38px (tuned for sway's `gaps top -6`);
        -- top 4 puts windows 10px under the 32px bar, like every other edge.
        gaps_out = { top = 4, right = 10, bottom = 10, left = 10 },
        border_size = 2,
        col = {
            active_border = rgb(colors.active),
            inactive_border = rgb(colors.inactive),
        },
        layout = "dwindle",
        resize_on_border = false,
    },
    decoration = {
        rounding = 8,                   -- = Quickshell rows/buttons (12 felt too round on windows)
        -- Soft drop shadow like the Quickshell cards' (black, ~6px down),
        -- lighter on unfocused windows. Tiled windows opt out (rule
        -- "tiled-no-shadow" below), so only floating ones get it.
        shadow = {
            enabled = true,
            range = 32,
            render_power = 3,
            offset = { 0, 6 },
            color = 0x47000000,             -- 28% black
            color_inactive = 0x29000000,    -- 16% black
        },
        blur = { enabled = false },     -- no blur (aesthetics rule)
    },
    animations = { enabled = true },
    -- Render a frame ahead so animation frames aren't dropped (the log showed
    -- "cannot commit when a page-flip is awaiting" on this AMD 780M).
    render = { new_render_scheduling = true },
    dwindle = { preserve_split = true },
    input = {
        kb_layout = "us",
        kb_options = "eurosign:5,lv3:ralt_switch",
        repeat_delay = 250,
        repeat_rate = 35,
        follow_mouse = 1,
        touchpad = {
            tap_to_click = true,
            natural_scroll = true,
            disable_while_typing = true,
        },
    },
    cursor = { inactive_timeout = 3 },  -- sway: seat * hide_cursor 3000
    binds = { workspace_back_and_forth = true },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,    -- awww draws the wallpaper
        focus_on_activate = true,       -- sway: focus_on_window_activation focus
        -- If hyprlock ever crashes, `lock` from another tty can take over
        -- the lock instead of leaving Hyprland's "lock failed" screen.
        allow_session_lock_restore = true,
        -- Any input lights a DPMS-off panel. idle.sh turns it off across a
        -- suspend and back on after resume; this is the fallback if that
        -- after-resume hook ever doesn't run (else: a black, locked screen).
        key_press_enables_dpms = true,
        mouse_move_enables_dpms = true,
    },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- Subtle motion: quick, short, no bounce.
-- "out" is a steep ease-out, fine for things that pop/fade in place. Anything
-- that TRAVELS (workspace slide, windows rearranging) uses "glide", a gentler
-- cubic ease-out: at 60Hz a 300ms move is ~18 frames, and the steep curve did
-- ~80% of the distance in the first 3–4, which read as flicker/jumping.
hl.curve("out", { type = "bezier", points = { {0.22, 1}, {0.36, 1} } })
hl.curve("glide", { type = "bezier", points = { {0.33, 1}, {0.68, 1} } })
hl.animation({ leaf = "global",     enabled = true, speed = 4, bezier = "out" })
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 3, bezier = "out", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2, bezier = "out", style = "popin 92%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3, bezier = "glide" })
hl.animation({ leaf = "border",     enabled = true, speed = 3, bezier = "out" })
hl.animation({ leaf = "fade",       enabled = true, speed = 3, bezier = "out" })
hl.animation({ leaf = "layers",     enabled = false })   -- Quickshell animates itself
-- monitorAdded zooms a newly connected output from 2x down to 1x (docking).
hl.animation({ leaf = "monitorAdded", enabled = false })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "glide", style = "slide" })

-- 3-finger swipe between workspaces, following the fingers (sway: bindgesture).
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.config({
    gestures = {
        -- Finger travel for a full switch, settled by feel at 200 (default 300
        -- went too far; 150 and 170 were too snappy). The quick-flick
        -- threshold stays at its default (30); lowering it made light
        -- accidental flicks switch.
        workspace_swipe_distance = 200,
    },
})

---------------------------------------------------------------------------
-- Session start (sway: the exec / exec_always lines)
---------------------------------------------------------------------------
hl.on("hyprland.start", function()
    -- Same systemd target as sway, so Quickshell, batsignal, thunar… start.
    -- SWAYSOCK may linger in the user manager from a sway session: drop it, or
    -- Quickshell would think it's on sway.
    hl.exec_cmd("systemctl --user unset-environment SWAYSOCK; "
        .. "systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE HYPRLAND_INSTANCE_SIGNATURE && "
        .. "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE HYPRLAND_INSTANCE_SIGNATURE && "
        .. "systemctl --user start sway-session.target")
    hl.exec_cmd("dex --autostart --environment Hyprland")
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd(bin .. "theme-render --no-reload")
    hl.exec_cmd(bin .. "clip-notify")
    hl.exec_cmd("gammastep")
    hl.exec_cmd("playerctld daemon")
    hl.exec_cmd(bin .. "toggle-mic-mute --sync")
    hl.exec_cmd("/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1")
    hl.exec_cmd(home .. "/.config/sway/idle.sh")   -- swayidle works on Hyprland too
    hl.exec_cmd("sway-audio-idle-inhibit")
    hl.exec_cmd("kanshi")
    hl.exec_cmd("ghostty --class=ghostty.dropdown")
end)

---------------------------------------------------------------------------
-- Keys (same as sway)
---------------------------------------------------------------------------
local function run(cmd) return hl.dsp.exec_cmd(cmd) end

-- Apps & menus
hl.bind(mod .. " + Return",         run("ghostty"))
hl.bind(mod .. " + SHIFT + Return", run("wl-relabel -- firefox"))
hl.bind(mod .. " + SHIFT + F",      run("thunar"))
hl.bind(mod .. " + SHIFT + V",      run("codium"))
hl.bind(mod .. " + D",              run("qs ipc call launcher toggle || rofi -show drun -show-icons"))
hl.bind(mod .. " + C",              run(bin .. "rofi-clip"))
hl.bind(mod .. " + W",              run(bin .. "rofi-window"))
hl.bind(mod .. " + P",              run(bin .. "rofi-profile"))
hl.bind(mod .. " + N",              run("networkmanager_dmenu"))
hl.bind(mod .. " + SHIFT + N",      run(bin .. "rofi-vpn"))
hl.bind(mod .. " + B",              run(bin .. "rofi-bluetooth"))
hl.bind(mod .. " + Escape",         run(bin .. "rofi-power"))
hl.bind(mod .. " + period",         run(bin .. "emoji-picker"))
hl.bind(mod .. " + SHIFT + T",      run(bin .. "theme-switch toggle"))
hl.bind(mod .. " + SHIFT + D",      run(bin .. "dnd-toggle"))
hl.bind(mod .. " + SHIFT + G",      run(bin .. "nightlight-toggle"))
hl.bind(mod .. " + SHIFT + BackSpace", run("qs ipc call notifications hideToasts || dunstctl close-all"))
hl.bind(mod .. " + SHIFT + grave",  run("qs ipc call menu toggle notifications || dunstctl history-pop"))
hl.bind(mod .. " + SHIFT + X",      run("loginctl lock-session"))
hl.bind(mod .. " + M",              run(bin .. "toggle-mic-mute"))
hl.bind(mod .. " + SHIFT + M",      run("qs ipc call meeting toggle || " .. bin .. "meeting-record"))
-- $mod+? : Hyprland matches Shift combos by the UNSHIFTED key (its default
-- config binds SHIFT + 1, not SHIFT + exclam), so slash, not question.
hl.bind(mod .. " + SHIFT + slash",  run(bin .. "keybind-help"))

-- Media keys (work on the lock screen too)
local locked = { locked = true }
local lockedRepeat = { locked = true, repeating = true }
hl.bind("XF86AudioRaiseVolume",  run(bin .. "volume-notify up"),       lockedRepeat)
hl.bind("XF86AudioLowerVolume",  run(bin .. "volume-notify down"),     lockedRepeat)
hl.bind("XF86AudioMute",         run(bin .. "volume-notify mute"),     locked)
hl.bind("XF86AudioMicMute",      run(bin .. "toggle-mic-mute"),        locked)
hl.bind("XF86MonBrightnessUp",   run(bin .. "brightness-notify up"),   lockedRepeat)
hl.bind("XF86MonBrightnessDown", run(bin .. "brightness-notify down"), lockedRepeat)
hl.bind("XF86AudioPlay", run("playerctl --player=playerctld play-pause"), locked)
hl.bind("XF86AudioNext", run("playerctl --player=playerctld next"),       locked)
hl.bind("XF86AudioPrev", run("playerctl --player=playerctld previous"),   locked)

-- Screenshots / recording
hl.bind("Print",                 run(bin .. "screenshot ui"))     -- GNOME-style (Quickshell)
hl.bind("SHIFT + Print",         run(bin .. "screenshot full"))
hl.bind("CTRL + Print",          run(bin .. "screenshot output"))
hl.bind(mod .. " + SHIFT + Print", run(bin .. "screenshot window"))
hl.bind(mod .. " + Print",       run(bin .. "screenrecord"))

-- Windows: focus / move (hjkl and arrows), close, float, fullscreen
local dirs = { h = "left", j = "down", k = "up", l = "right",
               Left = "left", Down = "down", Up = "up", Right = "right" }
for key, dir in pairs(dirs) do
    hl.bind(mod .. " + " .. key,             hl.dsp.focus({ direction = dir }))
    hl.bind(mod .. " + SHIFT + " .. key,     hl.dsp.window.move({ direction = dir }))
end
hl.bind(mod .. " + SHIFT + Q",     hl.dsp.window.close())
hl.bind(mod .. " + F",             hl.dsp.window.fullscreen())
hl.bind(mod .. " + SHIFT + space", hl.dsp.window.float())
-- sway's split h / split v: choose where the NEXT window opens (dwindle
-- "preselect"), then open it. Without one, dwindle splits by the focused
-- window's shape (wide → side by side). $mod+t flips an existing split.
hl.bind(mod .. " + semicolon",     hl.dsp.layout("preselect r"))
hl.bind(mod .. " + V",             hl.dsp.layout("preselect d"))
hl.bind(mod .. " + T",             hl.dsp.layout("togglesplit"))
-- sway's tabbed/stacking layouts → Hyprland groups (tabs).
hl.bind(mod .. " + E",             hl.dsp.group.toggle())
hl.bind(mod .. " + S",             hl.dsp.group.toggle())

-- Mouse: $mod + drag moves, $mod + right-drag resizes (sway: floating_modifier)
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Workspaces 1–8: 1–4 live on the laptop panel, 5–8 prefer the external
-- monitor, like sway's `workspace N output`. The 1–4 pin also steers the
-- "emptym" picks below (qBittorrent): on the external they skip 1–4.
for i = 1, 8 do
    hl.bind(mod .. " + " .. i,         hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i, follow = false }))
end
for i = 1, 4 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "eDP-1" })
end
for i = 5, 8 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "desc:Lenovo Group Limited L24i-4A URHNYW8T" })
end

-- App switcher, macOS Cmd+Tab style (Quickshell's Switcher.qml): hold $mod,
-- Tab / Shift+Tab (or ← →) to pick an app, ↓ for its windows, let go of $mod
-- to switch; $mod+Escape cancels. A quick tap flips to the previous app
-- without showing anything. Steps go to Quickshell as custom socket2 events, not `qs ipc`
-- calls: those are separate processes, so on a fast tap the commit could
-- overtake the first step; events arrive in the order Hyprland sent them.
-- The submap holds the cycling keys; Switcher treats it ending without a
-- commit as a cancel, and resets it itself after a commit.
local function switcher(step)
    return function()
        hl.dispatch(hl.dsp.event("switcher " .. step))
        hl.dispatch(hl.dsp.submap("switcher"))
    end
end
hl.bind(mod .. " + Tab",         switcher("next"))
hl.bind(mod .. " + SHIFT + Tab", switcher("prev"))
-- Letting go of $mod commits. Bound here, not in the submap: a release bind
-- is armed when its key goes DOWN, and $mod went down before the submap
-- existed, so one in the submap never fired (tested 2026-12-06). Fires on
-- every $mod release; Switcher ignores a commit with no switch in progress
-- and resets the submap after one. Transparent + non-consuming: apps still
-- see $mod go down and up.
hl.bind(mod .. " + Super_L", hl.dsp.event("switcher commit"),
    { release = true, transparent = true, non_consuming = true })
hl.define_submap("switcher", function()
    local function step(s) return hl.dsp.event("switcher " .. s) end
    hl.bind(mod .. " + Tab",         step("next"), { repeating = true })
    hl.bind(mod .. " + SHIFT + Tab", step("prev"), { repeating = true })
    -- Arrows / hjkl: ← → apps, ↓ ↑ the selected app's windows.
    for key, s in pairs({ Right = "right", Left = "left", Down = "down", Up = "up",
                          l = "right", h = "left", j = "down", k = "up" }) do
        hl.bind(mod .. " + " .. key, step(s), { repeating = true })
    end
    hl.bind(mod .. " + Escape",      hl.dsp.submap("reset"))
end)

-- Scratchpad (sway: move scratchpad / scratchpad show) → a special workspace
hl.bind(mod .. " + SHIFT + minus", hl.dsp.window.move({ workspace = "special:scratch", follow = false }))
hl.bind(mod .. " + minus",         hl.dsp.workspace.toggle_special("scratch"))

-- Dropdown terminal ($mod+`): its own special workspace, started at login.
hl.window_rule({
    name = "dropdown-term",
    match = { class = "^ghostty\\.dropdown$" },
    workspace = "special:dropdown silent",
    float = true,
    size = { 1600, 700 },
    center = true,
})
-- Via dropdown-term, which respawns the terminal if it was closed (Ctrl-D)
-- before toggling, so $mod+` never turns into a dead key.
hl.bind(mod .. " + grave", run(bin .. "dropdown-term"))

-- Reload / exit
hl.bind(mod .. " + SHIFT + C", hl.dsp.reload_config())
hl.bind(mod .. " + SHIFT + R", hl.dsp.reload_config())
hl.bind(mod .. " + SHIFT + E", run(bin .. "rofi-confirm 'Exit Hyprland' " .. bin .. "session-exit logout 'End the Wayland session?'"))

-- Resize mode ($mod+r), like sway's
hl.bind(mod .. " + R", hl.dsp.submap("resize"))
hl.define_submap("resize", function()
    local step = 30
    local grow = { h = { -step, 0 }, l = { step, 0 }, j = { 0, step }, k = { 0, -step },
                   Left = { -step, 0 }, Right = { step, 0 }, Down = { 0, step }, Up = { 0, -step } }
    for key, d in pairs(grow) do
        hl.bind(key, hl.dsp.window.resize({ x = d[1], y = d[2], relative = true }), { repeating = true })
    end
    hl.bind("Return", hl.dsp.submap("reset"))
    hl.bind("Escape", hl.dsp.submap("reset"))
    hl.bind(mod .. " + R", hl.dsp.submap("reset"))
end)

-- Laptop lid: keyboard backlight off while closed (sway: bindswitch).
-- No hl.monitor() here. kanshi's last applied layout (`eDP-1 enable`) wins
-- over a rule's `disabled`, so the panel never went off; the scale-less rule
-- only re-applied eDP-1 at auto scale (1.5) on close, and open set it back to
-- 1: the lock screen and windows came up big, flashed and shrank. Undocked,
-- logind suspends on lid close anyway.
hl.bind("switch:on:Lid Switch",  run(bin .. "kbd-backlight-lid close"), locked)
hl.bind("switch:off:Lid Switch", run(bin .. "kbd-backlight-lid open"),  locked)

---------------------------------------------------------------------------
-- Window rules (sway: for_window)
---------------------------------------------------------------------------
-- Unlike sway, class/title patterns must match the WHOLE string (RE2
-- FullMatch), so a prefix needs a trailing ".*" and ^/$ are redundant.
local function float_center(name, match, w, h)
    local r = { name = name, match = match, float = true, center = true }
    if w then r.size = { w, h } end
    hl.window_rule(r)
end
float_center("netmenu",      { class = "^ghostty\\.netmenu$" }, 900, 600)
float_center("keybind-help", { class = "^ghostty\\.keybind-help$" }, 1000, 820)
-- Quickshell's Settings window (SettingsWindow.qml, the menus' "… Settings…").
float_center("qs-settings",  { class = "^org\\.quickshell$", title = "^Settings$" }, 780, 560)
float_center("polkit",       { class = "^polkit-gnome-authentication-agent-1$" })
float_center("portal-gtk",   { class = "^xdg-desktop-portal-gtk$" })
float_center("print-settings", { class = "^system-config-printer$", title = "^Print Settings - .*" }, 900, 600)
float_center("gscan2pdf",    { class = "^net\\.sourceforge\\.gscan2pdf$" })
float_center("chromium-taskmgr", { class = "^chromium-taskmanager$" }, 900, 600)
float_center("chromium-devtools", { class = "^chromium-devtools$" }, 1200, 800)
-- Fallback for a chromium started outside wl-relabel (see the sway config).
float_center("chromium-devtools-title", { class = "^chromium$", title = "^DevTools - .*" }, 1200, 800)

-- Thunderbird. Compose windows float, centred, wherever you are. Every other Thunderbird
-- window goes to a workspace of its own, like qBittorrent below: "emptym" is
-- the first empty workspace this monitor may use. Titles can't tell the main
-- window from a message window (both end "- Mozilla Thunderbird"), so the rule
-- sends each one to a free workspace, and a window opening while another
-- Thunderbird window already has one (a message opened from the mail menu)
-- is moved over to it, focused.
-- Class: the Wayland app id, or "thunderbird" (the desktop file's
-- StartupWMClass) if it ever runs under XWayland.
local tb = "^(org\\.mozilla\\.Thunderbird|thunderbird)$"
local function isTb(w) return w.class == "org.mozilla.Thunderbird" or w.class == "thunderbird" end
-- Compose: Thunderbird's own default size is cramped (~640x400), so a
-- comfortable fixed size, centred.
float_center("thunderbird-compose", { class = tb, title = "^Write:.*" }, 1100, 820)
hl.window_rule({ name = "thunderbird-workspace", match = { class = tb, title = "negative:^Write:.*" }, workspace = "emptym" })
hl.on("window.open", function(w)
    if not isTb(w) or w.title:find("^Write:") then return end
    for _, other in ipairs(hl.get_windows({ mapped = true })) do
        local ws = other.workspace
        if isTb(other) and not other.title:find("^Write:") and ws
            and not ws.special and not (w.workspace and w.workspace.id == ws.id) then
            hl.dispatch(hl.dsp.window.move({ workspace = ws.id, window = w }))
            hl.dispatch(hl.dsp.focus({ window = w }))
            return
        end
    end
end)
-- Shadows are for floating windows (decoration.shadow above).
hl.window_rule({ name = "tiled-no-shadow", match = { float = false }, no_shadow = true })
hl.window_rule({ name = "browser-popups", match = { class = "^(chromium|firefox)-popup$" }, float = true })

-- Picture-in-picture: floating, on every workspace. Chromium has two: the
-- wl-relabel identity (Wayland) and the XWayland one.
hl.window_rule({ name = "firefox-pip",  match = { class = "^firefox$", title = "^Picture-in-Picture$" }, float = true, pin = true })
hl.window_rule({ name = "chromium-pip", match = { class = "^chromium-pip$" }, float = true, pin = true })
hl.window_rule({ name = "chromium-pip-x11", match = { class = "^Chromium$", title = "^Picture[- ]in[- ]picture.*" }, float = true, pin = true })

-- Keep the screen awake for fullscreen video
hl.window_rule({ name = "video-awake", match = { class = "^(firefox|chromium|Chromium)$" }, idle_inhibit = "fullscreen" })

-- Android emulator floats; the phone centred. (sway also re-docked the
-- toolbar against the phone during boot; not ported.)
hl.window_rule({ name = "emulator", match = { class = "^Emulator$" }, float = true })
hl.window_rule({ name = "emulator-phone", match = { class = "^Emulator$", title = "^Android Emulator.*" }, center = true })

-- qBittorrent. The main window's title always contains "qBittorrent v<ver>"
-- (speeds may prefix it), already at map time; every other qBittorrent window
-- shares its class, so the title tells them apart.
--
-- Main window: on a workspace of its own, like mpv-workspace does for videos.
-- "emptym" is the first empty workspace this monitor may use, so 1–4 on the
-- panel and 5–8 on the external (the workspace rules above); the current one
-- if it's already empty. The rule re-fires on every map, so restoring it from
-- the tray also lands on a free workspace.
local qbt = "^org\\.qbittorrent\\.qBittorrent$"
local qbtMain = ".*qBittorrent v[0-9].*"
hl.window_rule({ name = "qbt-main", match = { class = qbt, title = qbtMain }, workspace = "emptym" })
-- The add-torrent dialog (magnet/.torrent from the browser) is parentless, so
-- it would tile wherever you are: float it, and send it to the main window's
-- workspace, focused. With qBittorrent in the tray there's no main window, and
-- it just floats where you are.
hl.window_rule({ name = "qbt-dialogs", match = { class = qbt, title = "negative:" .. qbtMain }, float = true })
hl.on("window.open", function(w)
    if w.class ~= "org.qbittorrent.qBittorrent" or w.title:find("qBittorrent v%d") then return end
    for _, main in ipairs(hl.get_windows({ mapped = true })) do
        local ws = main.workspace
        if main.class == w.class and main.title:find("qBittorrent v%d") and ws
            and not ws.special and not (w.workspace and w.workspace.id == ws.id) then
            hl.dispatch(hl.dsp.window.move({ workspace = ws.id, window = w }))
            hl.dispatch(hl.dsp.focus({ window = w }))
            return
        end
    end
end)
