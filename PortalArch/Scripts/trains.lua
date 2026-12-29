-- Vagones en una vía que atraviesa un portal: cada uno está en su lado, aunque el tren vaya a medias.
-- El juego los coloca todos sobre una única curva, en el espacio de un solo lado. Aquí se corrige
-- el sitio de los que ya han pasado (o aún no). Hay que hacerlo después de que el juego los mueva y
-- antes de dibujar: el bucle del mod llega demasiado pronto, pero los temporizadores del motor se
-- disparan justo ahí, antes incluso de la cámara.
local crossing = require("crossing")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, same, try, log, vec, loc, rotOf, static, place, name = E.ok, E.same, E.try, E.log, E.vec, E.loc, E.rotOf, E.static, E.place, E.name
local T = {}
local STEPS = 24
local JUMP = 300     -- cm de golpe que un vagón parado no puede recorrer
local STILL = 0.5    -- segundos quieto para darlo por parado
local CALLED = 1     -- segundos tras una llamada en los que puede cambiar de sitio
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

-- Según qué lado está girado el vagón. Al dejarlo en un poste, el juego toma el sitio del poste y el giro
-- de la curva, que puede estar en el espacio del otro portal: quedaría de lado, con la vía atravesándolo.
local function lean(r, rot, space)
    local x, _, up = G.axes(rot)
    local best, top = space, nil
    for _, p in ipairs({ space, space.other }) do
        local u, t = G.dirFromLocal(r.near.frame, r.twist.up), G.dirFromLocal(r.near.frame, G.sub(r.curve.e, r.curve.s))
        if p ~= r.near then u, t = G.mapDir(r.near.frame, p.frame, u), G.mapDir(r.near.frame, p.frame, t) end
        local fit = G.dot(up, u) / G.len(u) + math.abs(G.dot(x, t)) / G.len(t)
        if not top or fit > top + 0.2 then best, top = p, fit end
    end
    return best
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
        post = ok(post) and post:GetAddress() or 0, name = ok(post) and name(post:GetOwner()) or "-", turned = d.bInvertRotation,
        called = d.DesiredPath and #d.DesiredPath > 0 }
end

-- A veces el juego lleva de golpe un vagón parado a la otra punta de la vía (al sacar algo de él, por
-- ejemplo). Parado no puede moverse así: vuelve a donde estaba. Si lo han llamado desde un poste es normal: sin
-- energía para venir rodando, el juego lo pone allí a los pocos segundos.
local function steady(r, c)
    local key, now, pos = c:GetAddress(), os.clock(), loc(c)
    local t = track(r)
    local space = away(t[1], pos) <= away(t[2], pos) and r.near or r.near.other
    local u = G.toLocal(r.near.frame, space == r.near and pos or G.mapPoint(space.frame, r.near.frame, pos))
    r.rest = r.rest or {}
    local was, i = r.rest[key], info(c)
    if was and G.dist(u, was.u) > JUMP and not i.called and now - (was.called or -9) > CALLED and now - was.since > STILL and was.seen > 10 and was.tries < 5 then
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
        place(c, was.pos, was.rot)
        return
    end
    if not was or G.dist(u, was.u) > 2 then
        r.rest[key] = { u = u, pos = pos, rot = rotOf(c), since = now, seen = 0, i = i, tries = 0 }
    end
    if i.called then r.rest[key].called = now end
    r.rest[key].seen = r.rest[key].seen + 1 -- un tirón largo de un solo fotograma no es estar parado
end

-- Con nadie a bordo y el siguiente poste lejos del jugador, el juego no mueve el vagón: lo deja quieto 3 s
-- y lo pone en el poste que llama. Con un portal por medio ese poste está a la vista aunque sea otro planeta,
-- así que durante esa espera se le lleva por la vía al ritmo del juego, que lo encuentra ya en su sitio.
-- Sin energía o con varios vagones queda lo que haga el juego.
local WAIT, TOP = 0.15, 2.6 -- s para ver que el juego no lo arranca; lo más que puede durar el viaje

local function through(r, path)
    local seen = 0
    path:ForEach(function(_, e)
        local c = e:get().Component
        for _, post in ipairs(r.ends) do if same(c, post) then seen = seen + 1 end end
    end)
    return seen == 2
end

local function powered(c)
    local on = false
    c.PowerComponents:ForEach(function(_, e) local p = e:get(); on = on or ok(p) and p.CurrentAvailablePower > 0 end)
    return on
end

local function plan(r, c)
    local f, pos, d = r.near.frame, loc(c), c.ReplicatedMovementData
    local space = where(r, pos)
    if not space then return nil end
    local here = G.toLocal(f, space == r.near and pos or G.mapPoint(space.frame, f, pos))
    local back = G.dist(here, r.curve.e) < G.dist(here, r.curve.s)
    local gone = G.dist(here, back and r.curve.e or r.curve.s) -- si ya venía rodando, ha entrado un poco en el tramo
    if gone > 300 then return nil end
    local arc, prev = { [0] = 0 }, G.curve(r.curve, 0)
    for i = 1, 100 do
        local q = G.curve(r.curve, i / 100)
        arc[i], prev = arc[i - 1] + G.dist(q, prev), q
    end
    local rot = rotOf(c)
    if space ~= r.near then rot = G.mapRot(space.frame, f, rot) end
    local _, t = G.curve(r.curve, back and 1 or 0)
    local ahead = G.dot(G.axes(rot), G.dirFromLocal(f, t)) >= 0 and 1 or -1
    local top = math.max(c.MaxSpeed, 1)
    local rate = math.max(top * c.AccelerationRate, 1)
    local left = arc[100] - gone
    return { arc = arc, back = back, ahead = ahead, gone = gone, last = os.clock(), top = top, rate = rate,
        speed = top * math.min(d.CurrentSpeedMultiplier, 1), haste = math.max(1, (left / top + top / rate) / TOP),
        scale = d.DistanceFromTargetPost / math.max(left, 1) }
end

local function unit(v) return G.mul(v, 1 / G.len(v)) end

local function ride(r, c, p)
    local total, now = p.arc[100], os.clock()
    local dt = math.min(now - p.last, 0.1) * p.haste
    p.last = now
    local left = total - p.gone
    p.speed = math.min(p.speed + p.rate * dt, p.top, math.sqrt(2 * p.rate * left)) -- acelera y frena a tiempo
    p.gone = left < 1 and total or math.min(total, p.gone + math.max(p.speed, 30) * dt)
    local at, i = p.back and total - p.gone or p.gone, 1
    while i < 100 and p.arc[i] < at do i = i + 1 end
    local q, d = G.curve(r.curve, (i - 1 + (at - p.arc[i - 1]) / math.max(p.arc[i] - p.arc[i - 1], 1e-3)) / 100)
    local f, g = r.near.frame, r.near.other.frame
    local x, up = unit(G.mul(G.dirFromLocal(f, d), p.ahead)), G.dirFromLocal(f, r.twist.up)
    up = unit(G.sub(up, G.mul(x, G.dot(up, x))))
    local y = G.v(up.Y * x.Z - up.Z * x.Y, up.Z * x.X - up.X * x.Z, up.X * x.Y - up.Y * x.X)
    local pos, rot = G.fromLocal(f, q), G.rotator(x, y, up)
    if q.X < 0 then pos, rot = G.mapPoint(f, g, pos), G.mapRot(f, g, rot) end
    c.ReplicatedMovementData.DistanceFromTargetPost = (total - p.gone) * p.scale -- si se cancela, el juego sabe por dónde iba
    place(c, pos, rot)
end

local function called(r, c)
    local d, key, now = c.ReplicatedMovementData, c:GetAddress(), os.clock()
    r.trips = r.trips or {}
    if d.CurrentRailConnectionID ~= r.id or not d.DesiredPath or #d.DesiredPath < 2 or d.movementState ~= 1 or #d.CurrentDriver > 0 then r.trips[key] = nil; return end
    local p = r.trips[key]
    if p and p.arc then ride(r, c, p); return end
    if not p or math.abs(p.dist - d.DistanceFromTargetPost) > 0.5 then
        r.trips[key] = { dist = d.DistanceFromTargetPost, since = now, frames = 0 } -- lo mueve el juego
        return
    end
    p.frames = p.frames + 1
    if p.skip or p.frames < 2 or d.CurrentSpeedMultiplier < 0.2 and now - p.since < WAIT then return end
    if not through(r, d.DesiredPath) or not powered(c) or c:GetCurrentCaravanLength() > 1 then p.skip = true; return end
    r.trips[key] = plan(r, c)
    if r.trips[key] then log("vagón %s: lo llaman por el portal; va rodando", name(c)) else p.skip = true; r.trips[key] = p end
end

-- Un vagón que ha salido de esta vía, o que va en la mano, ya no tiene sitio al que volver.
local function forget(r, c, held)
    if c.ReplicatedMovementData.CurrentRailConnectionID == r.id and not (ok(held) and same(held, c)) then return end
    local key = c:GetAddress()
    if r.rest then r.rest[key] = nil end
    if r.sides then r.sides[key] = nil end
end

-- Antes de colocarlos, en cada fotograma y con todos los vagones.
function T.call(r, cars, held)
    for _, c in ipairs(cars) do
        if ok(c) then try("vagón suelto", forget, r, c, held); try("vagón llamado", called, r, c) end
    end
end

-- Coloca cada vagón de esta vía en su lado. Los vagones enganchados cuelgan unos de otros: al mover
-- uno se van los demás, así que se apuntan antes todos los sitios y se ponen del primero al último.
function T.arrange(pc, r, cars, on)
    local moved, spots = {}, {}
    r.sides = r.sides or {}
    local held = pc.Pawn.HeldItem
    for _, c in ipairs(on) do
        local key = c:GetAddress()
        local free = not (ok(held) and same(held, c)) -- en la mano lo mueve el jugador
        if free then try("vagón parado", steady, r, c) elseif r.rest then r.rest[key] = nil end
        local space, side
        if free then space, side = where(r, loc(c), r.sides[key]) end
        if space then
            local tilt = lean(r, rotOf(c), space)
            if side ~= space or side ~= tilt then moved[key] = { space, side, tilt } end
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
            if m and m[1] ~= m[2] then s.pos = G.mapPoint(m[1].frame, m[2].frame, s.pos) end
            if m and m[3] ~= m[2] then s.rot = G.mapRot(m[3].frame, m[2].frame, s.rot) end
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

return T
