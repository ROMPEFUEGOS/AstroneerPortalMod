-- Canal de cada arco. Viaja en la parte decimal de StartingAmount: el juego guarda ese campo con
-- cada objeto y un arco no usa los decimales. channels.lua es solo una copia por si se perdiera.
local L = require("links")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, vec, loc, planets = E.ok, E.vec, E.loc, E.planets
local C = {}
C.LAST = 99

-- Sitio de un arco respecto al centro de su planeta: así se reconoce al volver a cargar.
function C.spotOf(arch)
    local p = planets():GetPlanet(arch, false)
    if not ok(p) then return nil end
    local d = G.sub(loc(arch), vec(p:GetCenter()))
    return { planet = p:GetFName():ToString(), x = d.X, y = d.Y, z = d.Z, front = 1 }, p
end

function C.get(arch)
    local v = arch.ItemComponent.StartingAmount
    return math.floor((v - math.floor(v)) * 1000 + 0.5) % 1000
end

local copies
function C.copyOf(spot)
    if not copies then
        local text = S.readFile("channels.lua")
        copies = text and L.decode(text) or {}
    end
    for i, c in ipairs(copies) do if L.near(c, spot, 100) then return i, c end end
end

-- «from»: dónde estaba, si se ha movido; la copia vieja se lo daría a otro arco puesto allí.
function C.set(arch, n, from)
    local item = arch.ItemComponent
    item.StartingAmount = math.floor(item.StartingAmount) + n / 1000
    local spot = C.spotOf(arch)
    if not spot then return end
    for _, s in ipairs({ spot, from }) do
        local i = C.copyOf(s)
        if i then table.remove(copies, i) end
    end
    if n > 0 then spot.channel = n; copies[#copies + 1] = spot end
    S.writeFile("channels.lua", "return " .. L.data(copies) .. "\n")
end

-- El sitio del mundo que corresponde a una posición guardada.
function C.placeOf(spot)
    for _, p in ipairs(E.all("AstroPlanet")) do
        if p:GetFName():ToString() == spot.planet then return G.add(vec(p:GetCenter()), G.v(spot.x, spot.y, spot.z)) end
    end
end

-- Entre girar el canal y rehacer las parejas pasa un momento: ahí no se debe unir nada.
function C.paired(p)
    local n = C.get(p.arch)
    return n > 0 and n == C.get(p.other.arch)
end

-- Los demás arcos que usan ese canal.
function C.others(arch, n)
    local out = {}
    for _, x in ipairs(S.arches) do
        if n > 0 and x.channel == n and x.actor:GetAddress() ~= arch:GetAddress() then out[#out + 1] = x end
    end
    return out
end

function C.status(arch, n)
    if n == 0 then return "Elige un canal" end
    local mates = C.others(arch, n)
    if #mates == 0 then return "Sin pareja" elseif #mates > 1 then return "Canal ocupado" end
    return "Enlazado", planets():GetPlanet(mates[1].actor, false)
end

return C
