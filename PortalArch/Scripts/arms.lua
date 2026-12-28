-- Brazo automático a través de un portal. Tiene dos zonas, la de recoger y la de dejar, y en cada
-- búsqueda el juego mira qué hay donde esté cada una. Si una zona cae detrás de la entrada de un portal,
-- se lleva a donde caería al otro lado; el brazo sigue girando hacia el portal, porque ese ángulo se
-- calcula una sola vez al colocarlo. El círculo del suelo cuelga de la zona y se va con ella.
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, vec, loc, rotOf, all, name = E.ok, E.try, E.log, E.vec, E.loc, E.rotOf, E.all, E.name
local A = {}
local REACH = 3000 -- distancia máxima del brazo al portal
local ZONES = { PickupCollider = "recoger", DropoffCollider = "dejar" }
local nextTick, nextFind, cranes = 0, 0, {}

local function rot(r) return { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll } end

local function restore(z)
    if z.on and ok(z.part) then z.part:K2_SetRelativeLocationAndRotation(z.relPos, z.relRot, false, {}, true) end
    z.on = nil
end

-- Las zonas van pegadas al brazo: si se mueve, se devuelven a su sitio y se miden otra vez.
local function measure(crane)
    local key, pos, r = crane:GetAddress(), loc(crane), rotOf(crane)
    local e = S.arms[key]
    if e and G.dist(e.pos, pos) < 1 and G.dist(G.axes(e.rot), G.axes(r)) < 0.01 then return e end
    if e then for _, z in ipairs(e.zones) do restore(z) end end
    e = { crane = crane, pos = pos, rot = r, zones = {} }
    for field, what in pairs(ZONES) do
        local c = crane[field]
        if ok(c) then
            e.zones[#e.zones + 1] = { part = c, what = what, relPos = vec(c.RelativeLocation), relRot = rot(c.RelativeRotation),
                pos = vec(c:K2_GetComponentLocation()), rot = rot(c:K2_GetComponentRotation()) }
        end
    end
    S.arms[key] = e
    return e
end

-- Portal que hay entre el brazo y el centro de su zona.
local function through(from, to)
    for _, p in ipairs(S.portals) do
        local a, b = G.toLocal(p.frame, from), G.toLocal(p.frame, to)
        if not p.loose and not p.other.loose and G.len(a) < REACH and G.crossed(a, b, p.frame.S, S.win) then return p end
    end
end

function A.drop()
    for _, e in pairs(S.arms) do for _, z in ipairs(e.zones) do try("devolver zona", restore, z) end end
    S.arms = {}
    nextTick, nextFind = 0, 0
end

function A.tick()
    local now = os.clock()
    if S.cfg.arms == false or now < nextTick then return end
    nextTick = now + 0.25
    if now >= nextFind then nextFind, cranes = now + 2, all("AutoCrane") end
    for key, e in pairs(S.arms) do if not ok(e.crane) then S.arms[key] = nil end end
    for _, crane in ipairs(cranes) do
        if ok(crane) then
            local e = measure(crane)
            for _, z in ipairs(e.zones) do
                local p = through(e.pos, z.pos)
                if p ~= z.on then
                    restore(z)
                    if p then
                        local f, g = p.frame, p.other.frame
                        z.part:K2_SetWorldLocationAndRotation(G.mapPoint(f, g, z.pos), G.mapRot(f, g, z.rot), false, {}, true)
                        z.on = p
                    end
                    log("brazo %s: zona de %s %s", name(crane), z.what, p and "al otro lado del portal" or "en su sitio")
                end
            end
        end
    end
end

return A
