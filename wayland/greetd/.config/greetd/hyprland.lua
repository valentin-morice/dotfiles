-- Hyprland as the greetd greeter's compositor: one fullscreen Quickshell
-- (/etc/greetd/quickshell) and nothing else. When Quickshell exits (after
-- handing the session to greetd, or on a crash), this Hyprland exits too and
-- greetd moves on. Installed by install.sh; @BG@ is the palette's bg.
--
-- Check: Hyprland --verify-config -c /etc/greetd/hyprland.lua

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", "24")

hl.config({
    general = { gaps_in = 0, gaps_out = 0, border_size = 0 },
    decoration = { shadow = { enabled = false }, blur = { enabled = false } },
    animations = { enabled = false },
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
    cursor = { inactive_timeout = 3 },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "rgb(@BG@)",   -- no grey flash before Quickshell draws
    },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- Same lid handling as the session: closed panel goes off, so docked the
-- login form lands on the external monitor.
hl.bind("switch:on:Lid Switch", function()
    hl.monitor({ output = "eDP-1", disabled = true })
end, { locked = true })
hl.bind("switch:off:Lid Switch", function()
    hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 1 })
end, { locked = true })

hl.on("hyprland.start", function()
    hl.exec_cmd("qs -p /etc/greetd/quickshell; hyprctl dispatch 'hl.dsp.exit()'")
end)
