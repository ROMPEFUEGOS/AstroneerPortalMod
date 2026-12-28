-- Qué impide ahora mismo mover un portal o cambiarle el canal: cualquier cosa que lo atraviese
-- quedaría partida o tendida entre los dos sitios reales.
local G = require("geom")
local S = require("state")
local E = require("engine")

-- Devuelve el aviso para el jugador, o nil si el portal está libre.
local function blocked(arch)
    if S.join then return "Se está uniendo algo a través del portal: espera un momento" end
    local function mine(p) return E.same(p.arch, arch) end
    for _, r in ipairs(S.paths) do
        if mine(r.near) or mine(r.near.other) then return r.kind.blocks end
    end
    for _, t in ipairs(S.tethers) do
        if mine(t.near) or mine(t.near.other) then return "Hay un cable de anclaje atravesando el portal: quítalo antes" end
    end
    for _, t in ipairs(S.cables) do
        if mine(t.near) or mine(t.near.other) then return "Hay un cable atravesando el portal: desconéctalo antes" end
    end
    for _, m in ipairs(S.movers) do
        for p, l in pairs(m.last) do
            if mine(p) or mine(p.other) then
                if math.abs(l.X) < 400 and G.inWindow(l, p.frame.S, S.win) then return "Hay un vehículo en el portal: apártalo antes" end
            end
        end
    end
end

return blocked
