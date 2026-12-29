-- Vagones en una vía que atraviesa un portal: cada uno está en su lado, aunque el tren vaya a medias.
-- El juego los coloca todos sobre una única curva, en el espacio de un solo lado. Aquí se corrige
-- el sitio de los que ya han pasado (o aún no). Hay que hacerlo después de que el juego los mueva y
-- antes de dibujar: el bucle del mod llega demasiado pronto, pero los temporizadores del motor se
-- disparan justo ahí, antes incluso de la cámara.
local crossing = require("crossing")
local K = require("kinds")
local C = require("curves")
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

-- Con nadie a bordo y el siguiente poste lejos del jugador, el juego no mueve el vagón: en cada tramo lo deja
-- quieto 3 s y luego lo adelanta de golpe. Con un portal por medio el poste que llama está a la vista aunque sea
-- otro planeta, así que durante esas esperas se le lleva por todos los tramos al ritmo del juego, que al acabar
-- lo encuentra ya en su sitio. Sin energía o con varios vagones queda lo que haga el juego.
local WAIT = 0.15 -- s para ver que el juego no lo arranca
local CUTS = 100

local function powered(c)
    local on = false
    c.PowerComponents:ForEach(function(_, e) local p = e:get(); on = on or ok(p) and p.CurrentAvailablePower > 0 end)
    return on
end

local function unit(v) return G.mul(v, 1 / G.len(v)) end

-- Un tramo recorrido desde «post»: largo acumulado y, para cada punto, sitio, sentido y arriba en el mundo.
local function leg(id, post, net, r)
    local curve, at
    if r then
        curve = r.curve
        local f, g, up = r.near.frame, r.near.other.frame, G.dirFromLocal(r.near.frame, r.twist.up)
        at = function(q, d)
            local pos, dir = G.fromLocal(f, q), G.dirFromLocal(f, d)
            if q.X >= 0 then return pos, dir, up end
            return G.mapPoint(f, g, pos), G.mapDir(f, g, dir), G.mapDir(f, g, up)
        end
    else
        local native = K.nativeOf(K.byId.rail, net, id)
        if not native then return nil end
        curve = C.read(native)
        local up = vec(native:GetSplineUpDir())
        at = function(q, d) return q, d, up end
    end
    local home = loc(post:GetOwner())
    if G.dist(at(curve.e, curve.et), home) < G.dist(at(curve.s, curve.st), home) then curve = G.reverse(curve) end
    local arc, prev = { [0] = 0 }, curve.s
    for i = 1, CUTS do
        local q = G.curve(curve, i / CUTS)
        arc[i], prev = arc[i - 1] + G.dist(q, prev), q
    end
    return { id = id, arc = arc, total = arc[CUTS], portal = r, at = function(t) return at(G.curve(curve, t)) end }
end

-- Los tramos que le quedan, desde el que ocupa. Nada si ninguno atraviesa un portal: eso lo hace bien el juego.
local function route(c)
    local d, posts, live, legs, crosses = c.ReplicatedMovementData, {}, nil, {}, false
    d.DesiredPath:ForEach(function(_, e) posts[#posts + 1] = e:get().Component end)
    local net = K.networkOf(K.byId.rail)
    live = K.connections(K.byId.rail, net)
    for i = 1, #posts - 1 do
        local a, b, id = posts[i], posts[i + 1], nil
        if not ok(a) or not ok(b) then break end
        for _, x in ipairs(live) do
            local p, q = x.from.Component, x.to.Component
            if not x.guide and (same(p, a) and same(q, b) or same(p, b) and same(q, a)) then id = x.id end
        end
        if #legs > 0 or id == d.CurrentRailConnectionID then
            local r
            for _, x in ipairs(S.paths) do if x.kind.cars and x.id == id then r = x end end
            local t = id and leg(id, a, net, r)
            if not t then break end
            crosses = crosses or r ~= nil
            legs[#legs + 1] = t
        end
    end
    return crosses and legs or nil
end

local function plan(c)
    local d, pos, legs = c.ReplicatedMovementData, loc(c), route(c)
    if not legs then return nil end
    -- Puede venir ya rodando y haber entrado un poco en el tramo.
    local first, best, near = legs[1], math.huge, 0
    for i = 0, CUTS do
        local gap = G.dist(first.at(i / CUTS), pos)
        if gap < best then best, near = gap, i end
    end
    if best > 300 then return nil end
    local gone, left = first.arc[near], -first.arc[near]
    for _, t in ipairs(legs) do left = left + t.total end
    local _, dir = first.at(near / CUTS)
    local top = math.max(c.MaxSpeed, 1)
    local rate = math.max(top * c.AccelerationRate, 1)
    return { legs = legs, i = 1, gone = gone, left = left, last = os.clock(), top = top, rate = rate,
        ahead = G.dot(G.axes(rotOf(c)), dir) >= 0 and 1 or -1, speed = top * math.min(d.CurrentSpeedMultiplier, 1),
        scale = d.DistanceFromTargetPost / math.max(first.total - gone, 1) }
end

local function ride(c, p)
    local now = os.clock()
    local dt = math.min(now - p.last, 0.1)
    p.last = now
    p.speed = math.min(p.speed + p.rate * dt, p.top, math.sqrt(2 * p.rate * math.max(p.left, 0))) -- acelera y frena a tiempo
    local go = p.left < 1 and p.left or math.min(p.left, math.max(p.speed, 30) * dt)
    p.gone, p.left = p.gone + go, p.left - go
    while p.i < #p.legs and p.gone >= p.legs[p.i].total do p.gone, p.i = p.gone - p.legs[p.i].total, p.i + 1 end
    local t, i = p.legs[p.i], 1
    p.gone = math.min(p.gone, t.total)
    while i < CUTS and t.arc[i] < p.gone do i = i + 1 end
    local pos, dir, up = t.at((i - 1 + (p.gone - t.arc[i - 1]) / math.max(t.arc[i] - t.arc[i - 1], 1e-3)) / CUTS)
    local x = unit(G.mul(dir, p.ahead))
    up = unit(G.sub(up, G.mul(x, G.dot(up, x))))
    local y = G.v(up.Y * x.Z - up.Z * x.Y, up.Z * x.X - up.X * x.Z, up.X * x.Y - up.Y * x.X)
    if t.portal then t.portal.near.open, t.portal.near.other.open = true, true end
    p.pos, p.rot = pos, G.rotator(x, y, up)
    place(c, p.pos, p.rot)
end

local function waiting(c, held)
    local d = c.ReplicatedMovementData
    return d.DesiredPath and #d.DesiredPath >= 2 and d.movementState == 1 and #d.CurrentDriver == 0 and not (ok(held) and same(held, c))
end

local function called(c, held)
    local d, key, now = c.ReplicatedMovementData, c:GetAddress(), os.clock()
    local p = S.trips[key]
    if not waiting(c, held) then
        S.trips[key] = nil
        -- Si alguien se sube a medio camino, que el juego siga desde donde va. Mientras rueda no se le dice: si
        -- cree que ha llegado, acorta la espera y lo pone de golpe en el poste.
        local t = p and p.legs and p.legs[p.i]
        if t and #d.CurrentDriver > 0 and t.id == d.CurrentRailConnectionID then
            d.DistanceFromTargetPost = (t.total - p.gone) * (p.i == 1 and p.scale or 1)
        end
        return
    end
    if p and p.legs then ride(c, p); return end
    if not p or p.conn ~= d.CurrentRailConnectionID or math.abs(p.dist - d.DistanceFromTargetPost) > 0.5 then
        S.trips[key] = { conn = d.CurrentRailConnectionID, dist = d.DistanceFromTargetPost, since = now, frames = 0 } -- lo mueve el juego
        return
    end
    p.frames = p.frames + 1
    if p.skip or p.frames < 2 or d.CurrentSpeedMultiplier < 0.2 and now - p.since < WAIT then return end
    p.skip = true
    if not powered(c) or c:GetCurrentCaravanLength() > 1 then return end
    local trip = plan(c)
    if not trip then return end
    S.trips[key] = trip
    log("vagón %s: lo llaman por el portal; va rodando, tramos: %d", name(c), #trip.legs)
end

-- Un vagón que ha salido de esta vía, o que va en la mano, ya no tiene sitio al que volver.
local function forget(r, c, held)
    if c.ReplicatedMovementData.CurrentRailConnectionID == r.id and not (ok(held) and same(held, c)) then return end
    local key = c:GetAddress()
    if r.rest then r.rest[key] = nil end
    if r.sides then r.sides[key] = nil end
end

-- Antes de colocarlos, en cada fotograma y con todos los vagones. Dice si lleva alguno rodando.
function T.call(cars, held)
    S.trips = S.trips or {}
    local any = false
    for _, c in ipairs(cars) do
        if ok(c) then
            for _, r in ipairs(S.paths) do if r.kind.cars then try("vagón suelto", forget, r, c, held) end end
            try("vagón llamado", called, c, held)
            local p = S.trips[c:GetAddress()]
            any = any or p and p.legs ~= nil or false
        end
    end
    return any
end

-- El juego los adelanta de golpe al acabar cada espera: se corrige antes de dibujar.
function T.hold(cars, held)
    for _, c in ipairs(cars) do
        local p = ok(c) and S.trips and S.trips[c:GetAddress()]
        if p and p.pos and waiting(c, held) then try("vagón rodando", place, c, p.pos, p.rot) end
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
