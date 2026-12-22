-- Gestos para ver vídeos con el dedo:
--   un toque en el centro ............ pausa / sigue
--   un toque a un lado ............... muestra por dónde va
--   doble toque a izquierda / derecha  10 s atrás / adelante
--   arrastrar a los lados ............ avanza o retrocede con el dedo
local DRAG = 24          -- px de pantalla para que sea arrastrar
local DOUBLE = 0.35      -- s entre los dos toques
local FULL = 90          -- s que recorre el ancho de la pantalla, como mucho

local down, dragging, start, target
local last_side, last_time = nil, 0

local function progress() mp.command("show-progress") end

local function side_of(x)
    local w = mp.get_property_number("osd-width", 0)
    if w <= 0 then return "centre" end
    return x < w * 0.3 and "left" or x > w * 0.7 and "right" or "centre"
end

local function drag()
    if not down then return end
    local x = mp.get_mouse_pos()
    local dx = x - down
    if not dragging then
        if math.abs(dx) < DRAG or not start then return end
        dragging = true
    end
    local dur = mp.get_property_number("duration", 0)
    local w = mp.get_property_number("osd-width", 1)
    local t = math.max(0, math.min(dur - 0.1, start + dx / w * math.min(FULL, dur)))
    if target and math.abs(t - target) < 0.05 then return end
    target = t
    mp.commandv("osd-bar", "seek", t, "absolute+keyframes")
    progress()
end

local function tap(x)
    local side, now = side_of(x), mp.get_time()
    if side == "centre" then
        -- acabado: desde el principio
        if mp.get_property_bool("eof-reached") then mp.commandv("seek", 0, "absolute") end
        mp.command("cycle pause")
        progress()
    elseif side == last_side and now - last_time < DOUBLE then
        mp.commandv("osd-bar", "seek", side == "left" and -10 or 10, "relative+exact")
        progress()
    else
        progress()
    end
    last_side, last_time = side, now
end

mp.add_forced_key_binding("MBTN_LEFT", "tactil", function(e)
    if e.event == "down" then
        down, dragging, target = mp.get_mouse_pos(), false, nil
        start = mp.get_property_number("time-pos")
    elseif e.event == "up" and down then
        local x = down
        if dragging then
            if target then mp.commandv("osd-bar", "seek", target, "absolute+exact") end
        else
            tap(x)
        end
        down = nil
    end
end, { complex = true })
mp.add_forced_key_binding("MBTN_LEFT_DBL", "tactil-dbl", function() end)
mp.observe_property("mouse-pos", "native", drag)
