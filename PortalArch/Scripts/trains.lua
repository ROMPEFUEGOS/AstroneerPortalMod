-- Vagones en una vía que atraviesa un portal: cada uno está en su lado, aunque el tren vaya a medias.
-- El juego los coloca todos sobre una única curva, en el espacio de un solo lado. Aquí se corrige
-- el sitio de los que ya han pasado (o aún no). Hay que hacerlo después de que el juego los mueva y
-- antes de dibujar: el bucle del mod llega demasiado pronto, pero los temporizadores del motor se
-- disparan justo ahí, antes incluso de la cámara.
local crossing = require("crossing")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, same, try, log, vec, loc, rotOf, static, place, spawn, name = E.ok, E.same, E.try, E.log, E.vec, E.loc, E.rotOf, E.static, E.place, E.spawn, E.name
local T = { frame = 0, late = 0 } -- fotograma, y veces que ha llegado el aviso tardío (para F9)
local STEPS = 24
local JUMP = 300     -- cm de golpe que un vagón parado no puede recorrer
local STILL = 0.5    -- segundos quieto para darlo por parado
local FAR = 1500     -- más lejos que esto de la curva, el vagón no está donde se cree

local function depth(a)
    local n = 0
    for _ = 1, 12 do
        a = a:GetAttachParentActor()
        if not ok(a) then break end
        n = n + 1
    end
    return n
end

local function hangsFrom(a, set)
    for _ = 1, 12 do
        if not ok(a) then return false end
        if set[a:GetAddress()] then return true end
        a = a:GetAttachParentActor()
    end
    return false
end

-- Distancia a la curva tal como se ve desde cada lado.
local function track(r)
    if r.track then return r.track end
    local f, g, here, there = r.near.frame, r.near.other.frame, {}, {}
    for i = 0, STEPS do
        local p = G.fromLocal(f, (G.curve(r.curve, i / STEPS)))
        here[#here + 1], there[#there + 1] = p, G.mapPoint(f, g, p)
    end
    r.track = { here, there }
    return r.track
end

local function away(points, pos)
    local best = math.huge
    for _, p in ipairs(points) do best = math.min(best, G.dist(p, pos)) end
    return best
end

-- En qué espacio está puesto el vagón y en qué lado debería estar.
local function where(r, pos, before)
    local t = track(r)
    local a, b = away(t[1], pos), away(t[2], pos)
    if math.min(a, b) > FAR then return nil end
    local space = a <= b and r.near or r.near.other
    local x = G.toLocal(space.frame, pos).X
    local side = x < -5 and space.other or space
    -- Con dos portales muy juntos, las dos imágenes de la vía se cruzan y la distancia no decide: solo
    -- se cambia de lado en el propio plano.
    if before and side ~= before and math.max(a, b) < 300 and math.abs(x) > 300 then return before, before end
    return space, side
end

local function info(c)
    local d = c.ReplicatedMovementData
    local post = d.TargetSlot and d.TargetSlot.Component
    return { conn = d.CurrentRailConnectionID, dist = d.DistanceFromTargetPost, state = d.movementState, target = d.TargetSlot and { Component = post, SlotName = d.TargetSlot.SlotName },
        post = ok(post) and post:GetAddress() or 0, name = ok(post) and name(post:GetOwner()) or "-", turned = d.bInvertRotation }
end

-- A veces el juego lleva de golpe un vagón parado a la otra punta de la vía (al sacar algo de él, por
-- ejemplo). Parado no puede moverse así: vuelve a donde estaba.
local function steady(r, c)
    local key, now, pos = c:GetAddress(), os.clock(), loc(c)
    local t = track(r)
    local space = away(t[1], pos) <= away(t[2], pos) and r.near or r.near.other
    local u = G.toLocal(r.near.frame, space == r.near and pos or G.mapPoint(space.frame, r.near.frame, pos))
    r.rest = r.rest or {}
    local was, i = r.rest[key], info(c)
    if was and G.dist(u, was.u) > JUMP and now - was.since > STILL and was.seen > 10 and was.tries < 5 and T.frame - was.frame < 3 then
        was.tries = was.tries + 1
        log("vagón %s: salto de %.0f cm estando parado; vuelve a su sitio. Antes dist=%.0f estado=%s poste=%s; ahora dist=%.0f estado=%s poste=%s",
            name(c), G.dist(u, was.u), was.i.dist, tostring(was.i.state), was.i.name, i.dist, tostring(i.state), i.name)
        local d = c.ReplicatedMovementData
        if was.i.target and ok(was.i.target.Component) and (i.post ~= was.i.post or math.abs(i.dist - was.i.dist) > 5) then
            try("poste del vagón", function()
                d.TargetSlot.Component, d.TargetSlot.SlotName = was.i.target.Component, was.i.target.SlotName
                d.DistanceFromTargetPost, d.bInvertRotation = was.i.dist, was.i.turned
            end)
        end
        was.frame = T.frame
        place(c, was.pos, was.rot)
        return
    end
    if not was or G.dist(u, was.u) > 2 then
        r.rest[key] = { u = u, pos = pos, rot = rotOf(c), since = now, seen = 0, i = i, tries = 0 }
    end
    r.rest[key].frame, r.rest[key].seen = T.frame, r.rest[key].seen + 1 -- un tirón largo de un solo fotograma no es estar parado
end

-- Coloca cada vagón de esta vía en su lado. Los vagones enganchados cuelgan unos de otros: al mover
-- uno se van los demás, así que se apuntan antes todos los sitios y se ponen del primero al último.
function T.arrange(pc, r, cars, on)
    local moved, spots = {}, {}
    r.sides = r.sides or {}
    for _, c in ipairs(on) do
        try("vagón parado", steady, r, c)
        local key = c:GetAddress()
        local space, side = where(r, loc(c), r.sides[key])
        if space then
            if side ~= space then moved[key] = { space, side } end
            local before = r.sides[key]
            r.sides[key] = side
            if before and before ~= side then
                r.near.open, r.near.other.open = true, true
                local mine = hangsFrom(pc.Pawn, { [key] = true })
                -- Con el jugador en un vagón enganchado, el de cabeza también lo «lleva»: cuenta el suyo.
                for _, o in ipairs(on) do
                    if mine and o ~= c and hangsFrom(o, { [key] = true }) and hangsFrom(pc.Pawn, { [o:GetAddress()] = true }) then mine = false end
                end
                if mine then crossing.turnPlayer(pc, before, side) end
                log("vagón %s cruza por la vía %d hacia %s, jugador a bordo=%s", name(c), r.id, side.side, tostring(mine))
            end
        end
    end
    if not next(moved) then return end
    for _, c in ipairs(cars) do
        if ok(c) and hangsFrom(c, moved) then
            local s, m = { car = c, pos = loc(c), rot = rotOf(c), depth = depth(c) }, moved[c:GetAddress()]
            if m then s.pos, s.rot = G.mapPoint(m[1].frame, m[2].frame, s.pos), G.mapRot(m[1].frame, m[2].frame, s.rot) end
            spots[#spots + 1] = s
        end
    end
    table.sort(spots, function(a, b) return a.depth < b.depth end)
    for _, s in ipairs(spots) do place(s.car, s.pos, s.rot) end
end

-- Vagón que decide de qué lado queda la curva del juego: el del jugador o, si no va en ninguno, la cabeza.
function T.lead(pc, on)
    local best, bd, head, hd = nil, -1, nil, math.huge
    for _, c in ipairs(on) do
        local d = depth(c)
        if d < hd then head, hd = c, d end
        if d > bd and hangsFrom(pc.Pawn, { [c:GetAddress()] = true }) then best, bd = c, d end
    end
    return best or head
end

local hooked, late
-- Pide un aviso para este mismo fotograma, cuando el juego ya haya movido los vagones.
function T.later(world, fn)
    late = fn
    if not hooked then
        hooked = true
        try("aviso tardío", RegisterHook, "/Script/Engine.Actor:ForceNetUpdate", function(self)
            if late and same(self:get(), S.ticker) then
                T.late = T.late + 1
                local f = late
                late = nil
                try("vagones", f)
            end
        end)
    end
    if not ok(S.ticker) then
        S.ticker = spawn(world, "/Script/Engine.StaticMeshActor", S.portals[1].frame.O, { Pitch = 0, Yaw = 0, Roll = 0 })
    end
    static("/Script/Engine.Default__KismetSystemLibrary"):K2_SetTimer(S.ticker, "ForceNetUpdate", 0.0001, false, 0, 0)
end

return T
