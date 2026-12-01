-- RedMagic 9S Pro: phone behaviour for Hyprland (~/.config/hypr/nx769j.lua,
-- loaded with require("nx769j") from hyprland.lua).
-- Power key: short press locks and turns the screen off, or turns it back
-- on (nx769j-power-key); it must work while locked. Idle: hypridle.

hl.config({
    misc = {
        -- If the lock screen dies, the session stays locked; this lets a
        -- new nx769j-lock take over instead of a dead red screen.
        allow_session_lock_restore = true,
    },
})

hl.bind("XF86PowerOff", hl.dsp.exec_cmd("nx769j-power-key"), { locked = true })

hl.on("hyprland.start", function ()
    hl.exec_cmd("hypridle")
end)
