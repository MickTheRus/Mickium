hl.config({
    cursor = { enable_hyprcursor = true },
    debug = { disable_logs = false },
    general = {
        gaps_in = 5,
        gaps_out = { top = 1, right = 8, bottom = 8, left = 8 },
        border_size = 2,
        col = {
            active_border = "rgb(346E79)",
            inactive_border = "rgb(0B1319)",
        },
        resize_on_border = true,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 6,
        active_opacity = 1.0,
        inactive_opacity = 0.87,
        shadow = {
            enabled = true,
            range = 4,
            render_power = 3,
            color = "rgba(1a1a1aee)",
        },
        blur = {
            enabled = true,
            size = 15,
            passes = 2,
            vibrancy = 0.1,
            popups = true,
        },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    master = { new_status = "master" },
    misc = {
        enable_anr_dialog = false,
        force_default_wallpaper = 0,
        disable_hyprland_logo = false,
    },
    input = {
        kb_layout = "us,ru",
        kb_options = "grp:alt_shift_toggle",
        follow_mouse = 1,
        touchpad = { natural_scroll = false },
    },
    binds = { allow_workspace_cycles = true },
})

hl.device({ name = "yspringtech-usb-optical-mouse", sensitivity = -0.7 })

hl.curve("myBezier", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 7, bezier = "myBezier" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 7, bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "border", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 8, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 5, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 5, bezier = "default", style = "slide" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 4, bezier = "default" })

local workspaces = require("split-monitor-workspaces")
workspaces.setup({
    workspace_count = 10,
    enable_persistent_workspaces = true,
    enable_notifications = false,
})
require("mickium.keybinds")(workspaces)
require("mickium.autostart")
