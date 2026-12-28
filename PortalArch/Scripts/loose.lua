-- Objetos sueltos (lanzados, caídos, rodando) que pasan por un portal. Recorrer todos los de la partida
-- sería lento: se pregunta al motor cuáles hay junto a cada portal y se siguen solo los que se mueven.
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, static = E.ok, E.try, E.static
local L = {}
local RADIUS = 1400
local SLOW = 30       -- cm/s: por debajo está parado
local FREE = 0        -- EPhysicalItemMotionState::Simulating
local TYPES = {}
for i = 1, 16 do TYPES[i] = i end
local nextLook = 0

local function moving(a)
    if not ok(a) or a:IsA(static("/Script/Astro.VehicleBase")) or ok(a:GetAttachParentActor()) then return false end
    local v = a:GetMotionState() == FREE and a:GetVelocity()
    return v and v.X * v.X + v.Y * v.Y + v.Z * v.Z > SLOW * SLOW
end

function L.tick()
    if S.cfg.loose == false or os.clock() < nextLook then return end
    nextLook = os.clock() + 0.2
    local old, seen = {}, {}
    for _, m in ipairs(S.loose) do if ok(m.actor) then old[m.actor:GetAddress()] = m end end
    S.loose = {}
    for _, p in ipairs(S.portals) do
        if p.ready then
            local out = {}
            static("/Script/Engine.Default__KismetSystemLibrary"):SphereOverlapActors(p.arch, G.fromLocal(p.frame, G.v(0, 0, 500 * p.frame.S)),
                RADIUS, TYPES, static("/Script/Astro.PhysicalItem"), { p.arch }, out)
            for _, e in ipairs(out.OutActors or out) do
                try("objeto suelto", function()
                    local a = e.type and e:type() == "RemoteUnrealParam" and e:get() or e
                    if not moving(a) or seen[a:GetAddress()] then return end
                    seen[a:GetAddress()] = true
                    S.loose[#S.loose + 1] = old[a:GetAddress()] or { actor = a, last = {} }
                end)
            end
        end
    end
end

return L
