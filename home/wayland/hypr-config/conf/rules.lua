hl.layer_rule({ match = { namespace = "rofi" }, blur = true, ignore_alpha = 0, dim_around = true, animation = "popin" })
hl.layer_rule({ match = { namespace = "swaync.*" }, blur = true, ignore_alpha = 0, animation = "slide right" })

hl.window_rule({
    match = { class = ".*scratchpad$" },
    float = true,
    size = "90% 90%",
    center = true,
    workspace = "special:scratchpad silent",
})
hl.window_rule({
    match = { title = [[.*chatgpt\.com.*]] },
    float = true,
    size = "50% 50%",
    move = "12 40",
})
hl.window_rule({
    match = { class = [[^org\.pulseaudio\.pavucontrol$]] },
    float = true,
    size = "40% 40%",
    move = "55% 40",
})
hl.window_rule({
    match = { class = "^Codex$" },
    opacity = "1.0 1.0 override",
    opaque = true,
    force_rgbx = true,
    no_blur = true,
})
hl.window_rule({ match = { class = ".*kde.*" }, opacity = "0.87 0.8 override" })
hl.window_rule({ match = { class = [[^org\.prismlauncher\.PrismLauncher$]] }, float = true, size = "50% 60%" })
hl.window_rule({ match = { class = ".*bolt-launcher.*" }, float = true, size = "50% 60%" })
hl.window_rule({ match = { class = ".*" }, suppress_event = "maximize" })
