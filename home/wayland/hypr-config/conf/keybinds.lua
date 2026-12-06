return function(workspaces)
    local bind = hl.bind
    local exec = hl.dsp.exec_cmd
    local window = hl.dsp.window
    local scoped = "systemd-run --user --scope --collect --quiet "
    local locked = { locked = true }
    local locked_repeat = { locked = true, repeating = true }

    bind("SUPER + backslash", exec(scoped .. "kitty"))
    bind("SUPER + E", exec(scoped .. "thunar"))
    bind("SUPER + B", exec(scoped .. "brave"))
    bind("SUPER + SHIFT + B", exec(scoped .. "brave --incognito"))
    bind("SUPER + SHIFT + P", exec("~/.config/hypr/scripts/color-picker.sh"))
    bind("SUPER + N", exec("swaync-client -t"))
    bind("SUPER + R", exec("~/.config/rofi/menus/drun.sh"))
    bind("SUPER + SHIFT + E", exec("~/.config/rofi/control/scripts/launcher.sh"))
    bind("SUPER + SHIFT + W", exec("~/.config/rofi/menus/swww.sh"))
    bind("SUPER + SHIFT + C", exec("~/.config/rofi/menus/clipboard.sh"))
    bind("SUPER + ALT + P", exec("~/.config/hypr/scripts/power-menu.sh"))
    bind("SUPER + SHIFT + R", exec("killall waybar; exec waybar"))

    bind("SUPER + V", window.float({ action = "toggle" }))
    bind("SUPER + SHIFT + V", function()
        local workspace = hl.get_active_workspace()
        if not workspace then return end

        local windows = hl.get_windows({ workspace = workspace.id, mapped = true })
        local action = "unset"
        for _, client in ipairs(windows) do
            if not client.floating then
                action = "set"
                break
            end
        end
        for _, client in ipairs(windows) do
            hl.dispatch(window.float({ window = client, action = action }))
        end
    end)
    bind("SUPER + F", window.fullscreen({ mode = "maximized" }))
    bind("SUPER + SHIFT + F", window.fullscreen({ mode = "fullscreen" }))
    bind("SUPER + CTRL + F", window.fullscreen_state({ internal = 0, client = 2 }))
    bind("SUPER + SHIFT + Q", window.close())

    bind("SUPER + right", window.resize({ x = 25, y = 0, relative = true }), { repeating = true })
    bind("SUPER + left", window.resize({ x = -25, y = 0, relative = true }), { repeating = true })
    bind("SUPER + up", window.resize({ x = 0, y = -25, relative = true }), { repeating = true })
    bind("SUPER + down", window.resize({ x = 0, y = 25, relative = true }), { repeating = true })

    bind("SUPER + H", hl.dsp.focus({ direction = "left" }))
    bind("SUPER + J", hl.dsp.focus({ direction = "down" }))
    bind("SUPER + L", hl.dsp.focus({ direction = "right" }))
    bind("SUPER + K", hl.dsp.focus({ direction = "up" }))
    bind("ALT + Tab", function()
        hl.dispatch(window.cycle_next())
        hl.dispatch(window.bring_to_top())
    end)
    bind("SUPER + SHIFT + H", window.move({ direction = "left" }))
    bind("SUPER + SHIFT + J", window.move({ direction = "down" }))
    bind("SUPER + SHIFT + K", window.move({ direction = "up" }))

    for index = 1, workspaces.get_amount_of_workspaces() do
        local key = tostring(index % 10)
        bind("SUPER + " .. key, workspaces.workspace(tostring(index)))
        bind("SUPER + SHIFT + " .. key, workspaces.move_to_workspace(tostring(index)))
    end

    bind("SUPER + ALT + L", exec("loginctl lock-session"))
    bind("SUPER + SHIFT + L", exec("loginctl lock-session"))
    bind("SUPER + S", hl.dsp.workspace.toggle_special("scratchpad"))
    bind("SUPER + SHIFT + S", window.move({ workspace = "special:scratchpad" }))
    bind("SUPER + P", exec([[pypr toggle terminal && hyprctl dispatch 'hl.dsp.window.bring_to_top()']]))
    bind("SUPER + mouse:272", window.drag(), { mouse = true })
    bind("SUPER + mouse:273", window.resize(), { mouse = true })

    bind("CTRL + SHIFT + P", exec("hyprshot -s -m active -m window"), locked)
    bind("CTRL + P", exec("hyprshot -s -m region"), locked)
    bind("XF86AudioRaiseVolume", exec("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), locked_repeat)
    bind("XF86AudioLowerVolume", exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), locked_repeat)
    bind("XF86MonBrightnessUp", exec("brightnessctl set 5%+"), locked_repeat)
    bind("XF86MonBrightnessDown", exec("brightnessctl set 5%-"), locked_repeat)
    bind("XF86AudioMute", exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), locked)
    bind("XF86AudioMicMute", exec("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), locked)
    bind("XF86AudioPlay", exec("playerctl play-pause"), locked)
    bind("XF86AudioPause", exec("playerctl play-pause"), locked)
    bind("XF86AudioNext", exec("playerctl next"), locked)
    bind("XF86AudioPrev", exec("playerctl previous"), locked)

    bind("SUPER + SHIFT + T", exec("pgrep -f 'scripts/[s]pam-shift' >/dev/null || exec ~/.config/hypr/scripts/spam-shift.sh"))
    bind("SUPER + SHIFT + Y", exec("pkill -f 'scripts/[s]pam-shift'"))
end
