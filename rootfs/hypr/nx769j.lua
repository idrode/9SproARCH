-- RedMagic 9S Pro: phone behaviour for Hyprland (~/.config/hypr/nx769j.lua,
-- loaded with require("nx769j") from hyprland.lua).
-- Power key: short press locks and turns the screen off, or turns it back
-- on (nx769j-power-key); it must work while locked. Idle: hypridle.

-- Screen rotation: nx769j-rotate (iio-sensor-proxy) writes the wl_output
-- transform (0 portrait, 1/3 landscape, 2 upside down) to this file and
-- reloads the config; the touchscreen follows it.
local function nx769j_rotation()
    local f = io.open((os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/nx769j-rotation")
    if not f then
        return 0
    end
    local t = tonumber(f:read("l")) or 0
    f:close()
    return (t >= 0 and t <= 3) and t or 0
end
local ROTATION = nx769j_rotation()

-- Options changed from the quick settings (HyprSettings.qml): lines
-- "option.with.dots = Lua value"; applied at the end of this file.
local function nx769j_settings()
    local out = {}
    local f = io.open(os.getenv("HOME") .. "/.local/state/nx769j-hypr.conf")
    if not f then
        return out
    end
    for line in f:lines() do
        local key, text = line:match("^([%w_.]+) = (.+)$")
        local chunk = key and load("return " .. text, key, "t", {})
        local ok, value = pcall(chunk or error)
        if ok and value ~= nil then
            out[key] = value
        end
    end
    f:close()
    return out
end
local SETTINGS = nx769j_settings()
local HZ = ({ [60] = 60, [90] = 90, [120] = 120 })[SETTINGS.hz] or 120

-- The panel does 60, 90 and 120 Hz; "preferred" picks 60.
hl.monitor({
    output    = "DSI-1",
    mode      = "1116x2480@" .. HZ,
    position  = "0x0",
    scale     = 2,
    transform = ROTATION,
})
hl.config({ input = { touchdevice = { transform = ROTATION } } })
-- The zoom while the screen is recorded (PhoneTouch.cpp, reclens) pins its
-- own anchor; the detached camera would ignore it.
hl.config({ cursor = { zoom_detached_camera = false } })

hl.config({
    general = {
        -- Same as the laptop: windows in scrolling columns.
        layout = "scrolling",
        -- Border: hyprland.lua's default (2 px, cyan-to-green gradient on
        -- the focused window, grey on the others).
        -- Small gaps: the windows use more of the screen (hyprland.lua: 20 / 5; between windows 7, user choice).
        gaps_out = 6,
        gaps_in  = 7,
    },
    decoration = {
        -- rounder corners (hyprland.lua: 12)
        rounding = 30,
        shadow = { enabled = false },
    },
    scrolling = {
        -- A new column fills the screen (portrait); resize it from a corner.
        column_width = 1.0,
        -- A lone column is not made "fullscreen": it already fills the
        -- screen, and as fullscreen it was drawn under the other workspace
        -- during the two-finger workspace swipe.
        fullscreen_on_one_column = false,
    },
    misc = {
        -- If the lock screen dies, the session stays locked; this lets a
        -- new nx769j-lock take over instead of a dead red screen.
        allow_session_lock_restore = true,
        -- An app opens on the workspace shown, always. By default Hyprland sends
        -- the first window to the workspace its launcher was started on, and
        -- the shell (qs), which opens the apps, starts on workspace 1.
        initial_workspace_tracking = 0,
    },
})

-- Two fingers sideways (another workspace): a short swipe is enough. Hyprland
-- asks for half the way, or 30 px between two readings.
hl.config({
    gestures = {
        workspace_swipe_cancel_ratio       = 0.12,
        workspace_swipe_min_speed_to_force = 5,
    },
})

-- The neo theme (neobrutalism; chosen in the quick settings, Theme.qml):
-- square windows, a thick black line and a hard shadow, with room for it.
local THEME = (function ()
    local f = io.open(os.getenv("HOME") .. "/.local/state/nx769j-theme")
    local name = f and f:read("l")
    if f then f:close() end
    return name
end)()
local NEO, SIDE = THEME == "neo", THEME == "noctara"
if NEO then
    hl.config({
        general = {
            gaps_out    = 10,
            gaps_in     = 10,
            border_size = 4,
            col = {
                active_border   = "rgba(000000ff)",
                inactive_border = "rgba(000000ff)",
            },
        },
        decoration = {
            rounding = 0,
            shadow = {
                enabled = true,
                sharp   = true,
                range   = 1,
                offset  = { 6, 6 },
                color   = "rgba(000000ff)",
            },
        },
    })
end

-- Noctara (after github.com/deadduck-09/Noctara-Dots): square windows, a blue
-- line round the one in use, a hard shadow with room for it. They reach the top
-- of the screen, under the shell's icons; it puts a bar on the left.
if SIDE then
    hl.config({
        general = {
            gaps_out    = { top = 0, right = 6, bottom = 6, left = 6 },
            gaps_in     = { top = 0, right = 3, bottom = 3, left = 3 },
            border_size = 2,
            col = {
                active_border   = "rgb(1f5fa8)",
                inactive_border = "rgb(a3aba5)",
            },
        },
        decoration = {
            rounding = 0,
            shadow = {
                enabled = true,
                sharp   = true,
                range   = 1,
                offset  = { 5, 5 },
                color   = "rgb(1c211e)",
            },
        },
    })
end

-- KDE (Kirigami) apps in their phone UI: Angelfish, and any other.
hl.env("QT_QUICK_CONTROLS_MOBILE", "1")

hl.bind("XF86PowerOff", hl.dsp.exec_cmd("nx769j-power-key"), { locked = true })

hl.on("hyprland.start", function ()
    -- hypridle, with the screen timeout chosen in the settings
    hl.exec_cmd("s=~/.config/quickshell/scripts/nx769j-idle; [ -x $s ] && exec $s; exec hypridle")
    -- Back to sleep when woken without the user (screen still off). 15 s
    -- awake after each wake (default 30): enough for a push message.
    hl.exec_cmd("GRACE=15 nx769j-autosleep")
    -- A virtual mouse that never moves: without any pointer device Hyprland
    -- gives the apps no pointer, and the plugin's touch selection on kitty
    -- (PhoneTouch.cpp: a long press = a double click) needs one.
    hl.exec_cmd(os.getenv("HOME") .. "/src/nx769j-vpointer/nx769j-vpointer")
    -- MALLOC_CONF (jemalloc): fewer arenas, no huge pages, what is freed goes back
    -- sooner. With its defaults half of the shell's memory was half-empty huge pages.
    hl.exec_cmd("MALLOC_CONF=narenas:4,thp:never,dirty_decay_ms:2000,muzzy_decay_ms:0,background_thread:true qs")
    hl.exec_cmd("nx769j-rotate")
end)

-- ScrollOverview (the laptop's overview: the fork without function hooks,
-- built on the phone in ~/src/hyprland-scroll-overview with
-- scrolloverview-phone.patch: touch inside the overview, plus the touch
-- gestures on windows: corner resize, two-finger hold to move (one-finger
-- long press is left to the apps: text selection), two-finger swap and
-- two-finger workspace swipe). Opened by the
-- bottom gesture of the Quickshell layer (Gestures.qml). The plugin loads
-- after the config is read and the config is read again: on the first pass
-- hl.plugin.scrolloverview does not exist yet, hence the if.
hl.plugin.load(os.getenv("HOME") .. "/src/hyprland-scroll-overview/scrolloverview.so")
-- Tells Android windows the keyboard's height, so it does not resize them
-- (a resize restarts some screens: Reddit's login lost the text field).
hl.plugin.load(os.getenv("HOME") .. "/src/droidloom-insets/droidloom-insets.so")
if hl.plugin.scrolloverview then
    hl.config({
        plugin = {
            scrolloverview = {
                scale = 0.5,
                workspace_gap = 60,
                layout = "vertical",
                blur = false,
                drop_indicator_alpha = 0,
            },
        },
    })
end

-- An app fullscreen with three fingers is "maximized" for Hyprland (so it keeps
-- clear of the keyboard): no gaps, border or rounding on that workspace, so it
-- fills all the room between the shell's bars (the bottom one stays, for its gestures).
hl.workspace_rule({ workspace = "f[1]", gaps_out = 0, gaps_in = 0 })
hl.window_rule({
    name        = "nx769j-fullscreen-app",
    match       = { float = false, workspace = "f[1]" },
    border_size = 0,
    rounding    = 0,
})

-- The shell's quick settings go over the on-screen keyboard (it is mapped
-- each time it shows, so it would be on top); what must be seen over them
-- (a call, an alarm, a notification, the volume) goes higher still. Lower
-- numbers are drawn later, on top.
hl.layer_rule({
    name  = "nx769j-quick-settings-order",
    match = { namespace = "^nx769j-quick-settings$" },
    order = -1,
})
hl.layer_rule({
    name  = "nx769j-alerts-order",
    match = { namespace = "^nx769j-(call|alarm|notif-banner|volume|camera-cover|record)$" },
    order = -2,
})
-- The pill and its gestures too: nothing is reserved for them at the bottom, where
-- the keyboard reaches now (NavBar.qml).
hl.layer_rule({
    name  = "nx769j-gestures-order",
    match = { namespace = "^nx769j-gestures$" },
    order = -1,
})
-- The floating dock's window comes and goes with it (Dock.qml, which has its
-- own animation): without this, the newest would cover the edges' gestures.
hl.layer_rule({
    name  = "nx769j-dock-floating",
    match = { namespace = "^nx769j-dock-floating$" },
    no_anim = true,
    order = 1,
})

-- The quick settings' options, over everything above. One by one: a bad or
-- unknown one (the plugin not loaded yet) must not stop the others.
-- The looks are kept for each theme: those of neo and noctara begin with its name.
local function look(key)
    return key:match("^general%.gaps") or key:match("^general%.border")
        or key:match("^general%.col%.") or key:match("^decoration%.")
end
for line, value in pairs(SETTINGS) do
    local own, rest = line:match("^(neo)%.(.+)$")
    if not own then own, rest = line:match("^(noctara)%.(.+)$") end
    local key = rest or line
    local use = own and own == THEME or not own and not ((NEO or SIDE) and look(key))
    if use and key ~= "hz" then
        local names = {}
        for name in key:gmatch("[^.]+") do
            names[#names + 1] = name
        end
        for i = #names, 1, -1 do
            value = { [names[i]] = value }
        end
        pcall(hl.config, value)
    end
end

-- The island also over the lock screen, and it takes touches there (2): the
-- notices and the song. nx769j-lock tells it to show only those.
hl.layer_rule({
    name  = "nx769j-island-above-lock",
    match = { namespace = "^nx769j-island$" },
    above_lock = 2,
})
