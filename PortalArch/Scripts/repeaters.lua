-- Repetidor de proximidad a través de un portal. Al activarse, el juego busca qué hay dentro de su esfera
-- y lo activa. Si la esfera asoma por un portal, se repite la búsqueda con ella puesta al otro lado.
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, same, try, log, vec, loc, all, name = E.ok, E.same, E.try, E.log, E.vec, E.loc, E.all, E.name
local R = {}
local CLASS = "/Game/Components/Actuators/Actuator_Proximity.Actuator_Proximity_C"
local WAVE = 0.5 -- una activación cruza una vez cada portal: si no, dos repetidores se llamarían sin fin
local queue, busy, waves = {}, {}, {}
local nextFind, hooked = 0, false

-- Portal por cuyo hueco asoma la esfera.
local function through(c, radius)
    for _, p in ipairs(S.portals) do
        local l, s, w = G.toLocal(p.frame, c), p.frame.S, S.win
        if l.X > 0 and l.X < radius and not p.loose and not p.other.loose then
            local y = math.max(-w.halfW * s, math.min(w.halfW * s, l.Y))
            local z = math.max(w.zMin * s, math.min(w.zMax * s, l.Z))
            if G.dist(l, G.v(0, y, z)) < radius then return p end
        end
    end
end

local function restore(b)
    if ok(b.zone) then b.zone:K2_SetRelativeLocation(b.rel, false, {}, true) end
end

function R.drop()
    for _, b in ipairs(busy) do try("devolver esfera", restore, b) end
    queue, busy, waves = {}, {}, {}
end

local function hook()
    if hooked then return end
    hooked = true
    try("aviso de repetidor", RegisterHook, CLASS .. ":BndEvt__Actuator_K2Node_ComponentBoundEvent_0_Signal__DelegateSignature", function(self)
        local a = self:get()
        for _, b in ipairs(busy) do if same(a, b.actor) then b.fired = b.fired or os.clock(); return end end
        if #S.portals > 0 then queue[#queue + 1] = a end
    end)
end

local function send(pc, a)
    local zone = ok(a) and a.ShapeCastCollision
    if not ok(zone) then return end
    local c, radius, now = vec(zone:K2_GetComponentLocation()), zone:GetScaledSphereRadius(), os.clock()
    local p = through(c, radius)
    if not p or now < (waves[p.link] or 0) then return end
    local far = G.mapPoint(p.frame, p.other.frame, c)
    if G.dist(far, c) < 2 * radius then return end -- las dos esferas se tocan: activaría dos veces lo mismo
    waves[p.link] = now + WAVE
    busy[#busy + 1] = { actor = a, zone = zone, rel = vec(zone.RelativeLocation), till = now + 1 }
    zone:K2_SetWorldLocation(far, false, {}, true)
    a.Actuator:AuthorityScheduleActuation(pc, 1, 0, nil, false, 0)
    log("repetidor %s: también activa al otro lado del portal", name(a))
end

function R.tick(pc)
    if S.cfg.repeaters == false then return end
    local now = os.clock()
    if not hooked and now >= nextFind then
        nextFind = now + 2
        if #all("Actuator_Proximity_C") > 0 then hook() end
    end
    for i = #busy, 1, -1 do
        local b = busy[i]
        if now > b.till or b.fired and now > b.fired + 0.1 then restore(b); table.remove(busy, i) end
    end
    local list = queue
    queue = {}
    for _, a in ipairs(list) do try("repetidor", send, pc, a) end
end

return R
