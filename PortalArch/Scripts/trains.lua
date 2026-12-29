-- Vagones en una vía que atraviesa un portal: cada uno está en su lado, aunque el tren vaya a medias.
-- El juego los coloca todos sobre una única curva, en el espacio de un solo lado. Aquí se corrige
-- el sitio de los que ya han pasado (o aún no). Hay que hacerlo después de que el juego los mueva y
-- antes de dibujar: el bucle del mod llega demasiado pronto, pero los temporizadores del motor se
-- disparan justo ahí, antes incluso de la cámara.
local crossing = require("crossing")
local K = require("kinds")
local C = require("curves")
local late = require("late")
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

-- Los vagones enganchados cuelgan uno de otro: el tren entero, del primero al último de esa cadena.
local function trainOf(c, cars)
    local function up(a) local q = a:GetAttachParentActor(); for _, o in ipairs(cars) do if same(o, q) then return o end end end
    local top, out = c, {}
    for _ = 1, 30 do local q = up(top); if not q then break end; top = q end
    out[1] = top
    for _ = 1, 30 do
        local more
        for _, o in ipairs(cars) do if ok(o) and not more and same(o:GetAttachParentActor(), out[#out]) then more = o end end
        if not more then break end
        out[#out + 1] = more
    end
    return out
end

local function crewed(train)
    for _, c in ipairs(train) do if #c.ReplicatedMovementData.CurrentDriver > 0 then return true end end
    return false
end

-- Con nadie a bordo y el tren lejos del jugador, el juego no lo mueve: en cada tramo lo deja quieto 3 s y luego
-- lo adelanta de golpe. Con un portal por medio el poste que llama está a la vista aunque sea otro planeta, así
-- que durante esas esperas se le lleva por todos los tramos al ritmo del juego, que al acabar lo encuentra ya en
-- su sitio. Sin energía queda lo que haga el juego.
local WAIT = 0.15 -- s para ver que el juego no lo arranca
local CUTS = 100

local function powered(train)
    local on = false
    for _, c in ipairs(train) do
        c.PowerComponents:ForEach(function(_, e) local p = e:get(); on = on or ok(p) and p.CurrentAvailablePower > 0 end)
    end
    return on
end

local function unit(v) return G.mul(v, 1 / G.len(v)) end

-- Un tramo recorrido hacia «exit»: largo acumulado y, para cada punto, sitio, sentido y arriba en el mundo.
local function leg(x, exit, net)
    local curve, at, r
    for _, p in ipairs(S.paths) do if p.kind.cars and p.id == x.id then r = p end end
    if r then
        curve = r.curve
        local f, g, up = r.near.frame, r.near.other.frame, G.dirFromLocal(r.near.frame, r.twist.up)
        at = function(q, d)
            local pos, dir = G.fromLocal(f, q), G.dirFromLocal(f, d)
            if q.X >= 0 then return pos, dir, up end
            return G.mapPoint(f, g, pos), G.mapDir(f, g, dir), G.mapDir(f, g, up)
        end
    else
        local native = K.nativeOf(K.byId.rail, net, x.id)
        if not native then return nil end
        curve = C.read(native)
        local up = vec(native:GetSplineUpDir())
        at = function(q, d) return q, d, up end
    end
    local home = loc(exit:GetOwner())
    if G.dist(at(curve.s, curve.st), home) < G.dist(at(curve.e, curve.et), home) then curve = G.reverse(curve) end
    local arc, prev = { [0] = 0 }, curve.s
    for i = 1, CUTS do
        local q = G.curve(curve, i / CUTS)
        arc[i], prev = arc[i - 1] + G.dist(q, prev), q
    end
    return { id = x.id, arc = arc, total = arc[CUTS], portal = r, at = function(t) return at(G.curve(curve, t)) end }
end

-- A qué altura del tramo está un punto, y a qué distancia de la vía.
local function project(t, pos)
    local best, gap, a = 0, math.huge, t.at(0)
    for i = 1, CUTS do
        local b, long = t.at(i / CUTS), t.arc[i] - t.arc[i - 1]
        local ab = G.sub(b, a)
        local k = G.len(ab) > long * 2 + 1 and 0 or math.max(0, math.min(1, G.dot(G.sub(pos, a), ab) / math.max(G.dot(ab, ab), 1e-6)))
        local d = G.dist(G.add(a, G.mul(ab, k)), pos)
        if d < gap then best, gap = t.arc[i - 1] + long * k, d end
        a = b
    end
    return best, gap
end

-- Los tramos que ocupa el tren y los que le quedan. Nada si ninguno atraviesa un portal: eso lo hace bien el juego.
local function route(train, lead)
    local net = K.networkOf(K.byId.rail)
    local live, legs, crosses, posts = K.connections(K.byId.rail, net), {}, false, {}
    local function add(x, exit)
        local t = x and leg(x, exit, net)
        if not t then return false end
        t.from = #legs > 0 and legs[#legs].from + legs[#legs].total or 0
        legs[#legs + 1], crosses = t, crosses or t.portal ~= nil
        return true
    end
    local first, last, step_ = 1, #train, 1
    if same(train[1], lead) then first, last, step_ = #train, 1, -1 end
    for i = first, last, step_ do -- de la cola a la cabeza
        local d = train[i].ReplicatedMovementData
        if #legs == 0 or legs[#legs].id ~= d.CurrentRailConnectionID then
            local on
            for _, x in ipairs(live) do if x.id == d.CurrentRailConnectionID then on = x end end
            if not ok(d.TargetSlot.Component) or not add(on, d.TargetSlot.Component) then return nil end
        end
    end
    local d = lead.ReplicatedMovementData
    d.DesiredPath:ForEach(function(_, e) posts[#posts + 1] = e:get().Component end)
    local on = false
    for i = 1, #posts - 1 do
        local a, b, x = posts[i], posts[i + 1], nil
        if not ok(a) or not ok(b) then break end
        on = on or same(a, d.TargetSlot.Component)
        if on then
            for _, o in ipairs(live) do
                local p, q = o.from.Component, o.to.Component
                if not o.guide and (same(p, a) and same(q, b) or same(p, b) and same(q, a)) then x = o end
            end
            if not add(x, b) then break end
        end
    end
    return crosses and legs or nil
end

local function legAt(legs, s)
    for i = #legs, 2, -1 do if s >= legs[i].from then return legs[i] end end
    return legs[1]
end

local function plan(train, lead)
    local legs = route(train, lead)
    if not legs then return nil end
    local spots, top, rate, ends = {}, 1, 0, legs[#legs].from + legs[#legs].total
    for _, c in ipairs(train) do
        local id, t = c.ReplicatedMovementData.CurrentRailConnectionID, nil
        for _, x in ipairs(legs) do if x.id == id then t = t or x end end
        local s, gap = project(t, loc(c))
        if gap > 300 then return nil end
        local i = 1
        while i < CUTS and t.arc[i] < s do i = i + 1 end
        local _, dir = t.at((i - 0.5) / CUTS)
        spots[#spots + 1] = { car = c, s = t.from + s, ahead = G.dot(G.axes(rotOf(c)), dir) >= 0 and 1 or -1 }
        if same(c, lead) then ends = ends - t.from - s end
        top, rate = math.max(top, c.MaxSpeed), math.max(rate, c.MaxSpeed * c.AccelerationRate)
    end
    return { legs = legs, spots = spots, left = ends, last = os.clock(), top = top, rate = math.max(rate, 1),
        speed = top * math.min(lead.ReplicatedMovementData.CurrentSpeedMultiplier, 1) }
end

local function put(p)
    for _, m in ipairs(p.spots) do if ok(m.car) and m.pos then place(m.car, m.pos, m.rot) end end
end

local function ride(p)
    local now = os.clock()
    local dt = math.min(now - p.last, 0.1)
    p.last = now
    p.speed = math.min(p.speed + p.rate * dt, p.top, math.sqrt(2 * p.rate * math.max(p.left, 0))) -- acelera y frena a tiempo
    local go = p.left < 1 and p.left or math.min(p.left, math.max(p.speed, 30) * dt)
    p.left = p.left - go
    for _, m in ipairs(p.spots) do
        m.s = m.s + go
        local t, i = legAt(p.legs, m.s), 1
        local s = math.min(m.s - t.from, t.total)
        while i < CUTS and t.arc[i] < s do i = i + 1 end
        local pos, dir, up = t.at((i - 1 + (s - t.arc[i - 1]) / math.max(t.arc[i] - t.arc[i - 1], 1e-3)) / CUTS)
        local x = unit(G.mul(dir, m.ahead))
        up = unit(G.sub(up, G.mul(x, G.dot(up, x))))
        local y = G.v(up.Y * x.Z - up.Z * x.Y, up.Z * x.X - up.X * x.Z, up.X * x.Y - up.Y * x.X)
        if t.portal then t.portal.near.open, t.portal.near.other.open = true, true end
        m.leg, m.pos, m.rot = t, pos, G.rotator(x, y, up)
        local key = m.car:GetAddress()
        for _, r in ipairs(S.paths) do -- al acabar, que no se le crea recién saltado
            if r.rest then r.rest[key] = nil end
            if r.sides then r.sides[key] = nil end
        end
    end
    put(p)
end

local function waiting(c, train, held)
    local d = c.ReplicatedMovementData
    if not d.DesiredPath or #d.DesiredPath < 1 or d.movementState ~= 1 or crewed(train) then return false end
    for _, o in ipairs(train) do if ok(held) and same(held, o) then return false end end
    return true
end

-- «c» es la cabeza del tren: el juego solo guarda en ella el camino.
local function called(c, cars, held)
    local d, key, now = c.ReplicatedMovementData, c:GetAddress(), os.clock()
    local p = S.trips[key]
    if not p and (not d.DesiredPath or #d.DesiredPath < 1) then return end
    local train = trainOf(c, cars)
    if not waiting(c, train, held) or p and p.spots and #p.spots ~= #train then
        S.trips[key] = nil
        -- Si alguien se sube a medio camino, que el juego siga desde donde va. Mientras rueda no se le dice: si
        -- cree que ha llegado, acorta la espera y lo pone de golpe en el poste.
        for _, m in ipairs(p and p.spots and crewed(train) and p.spots or {}) do
            local e = m.car.ReplicatedMovementData
            if m.leg and m.leg.id == e.CurrentRailConnectionID then e.DistanceFromTargetPost = math.max(m.leg.from + m.leg.total - m.s, 0) end
        end
        return
    end
    if p and p.legs then ride(p); return end
    if not p or p.conn ~= d.CurrentRailConnectionID or math.abs(p.dist - d.DistanceFromTargetPost) > 0.5 then
        S.trips[key] = { conn = d.CurrentRailConnectionID, dist = d.DistanceFromTargetPost, since = now, frames = 0 } -- lo mueve el juego
        return
    end
    p.frames = p.frames + 1
    if p.skip or p.frames < 2 or d.CurrentSpeedMultiplier < 0.2 and now - p.since < WAIT then return end
    p.skip = true
    local trip = powered(train) and plan(train, c)
    if not trip then return end
    S.trips[key] = trip
    log("vagón %s: lo llaman por el portal; va rodando, vagones: %d, tramos: %d", name(c), #train, #trip.legs)
end

-- Un vagón que ha salido de esta vía, o que va en la mano, ya no tiene sitio al que volver.
local function forget(r, c, held)
    if c.ReplicatedMovementData.CurrentRailConnectionID == r.id and not (ok(held) and same(held, c)) then return end
    local key = c:GetAddress()
    if r.rest then r.rest[key] = nil end
    if r.sides then r.sides[key] = nil end
end

-- Antes de colocarlos, en cada fotograma y con todos los vagones. Dice si hay alguno en marcha: habrá que
-- repasarlos cuando el juego los haya movido, también si justo entonces entran en la vía del portal.
function T.call(cars, held)
    S.trips = S.trips or {}
    local any = false
    for _, c in ipairs(cars) do
        if ok(c) then
            for _, r in ipairs(S.paths) do if r.kind.cars then try("vagón suelto", forget, r, c, held) end end
            try("vagón llamado", called, c, cars, held)
            any = any or c.ReplicatedMovementData.movementState == 1
        end
    end
    return any
end

-- El juego los adelanta de golpe al acabar cada espera: se corrige antes de dibujar.
function T.hold(cars, held)
    for _, c in ipairs(cars) do
        local p = ok(c) and S.trips and S.trips[c:GetAddress()]
        if p and p.spots then
            local train = trainOf(c, cars)
            if waiting(c, train, held) then try("vagón rodando", put, p)
            elseif not crewed(train) then S.trips[c:GetAddress()] = nil end -- el juego acaba de darlo por llegado: vuelve a ser suyo
        end
    end
end

-- ¿Lo lleva el mod en este momento?
function T.riding(c)
    for _, p in pairs(S.trips or {}) do
        for _, m in ipairs(p.spots or {}) do if same(m.car, c) then return true end end
    end
    return false
end

---------------------------------------------------------------- con el jugador a bordo

-- Las balizas del juego (la del astronauta, la nave, las que se colocan) se encienden y crecen si el jugador
-- está lejos. Mientras se le finge en otro sitio lo harían todas: se apunta cómo estaban y se dejan igual.
local marks, nextMarks = {}, 0
local function beacons()
    if os.clock() >= nextMarks then marks, nextMarks = E.all("BeaconBase"), os.clock() + 5 end
    local out = {}
    for _, b in ipairs(marks) do
        if ok(b) then
            for _, c in ipairs({ b.IndicatorLineComponent, b.IconRootComponent }) do
                if ok(c) then out[#out + 1] = { c = c, on = c.bVisible, size = vec(c.RelativeScale3D), at = vec(c.RelativeLocation) } end
            end
        end
    end
    return out
end

local function calm(list)
    for _, m in ipairs(list or {}) do
        if ok(m.c) then
            if m.c.bVisible ~= m.on then m.c:SetVisibility(m.on, true) end
            if G.dist(vec(m.c.RelativeScale3D), m.size) > 0.01 then m.c:SetRelativeScale3D(m.size) end
            if G.dist(vec(m.c.RelativeLocation), m.at) > 0.1 then m.c:K2_SetRelativeLocation(m.at, false, {}, true) end
        end
    end
end

-- Devuelve al jugador a su asiento. Si justo se ha bajado, el juego lo ha dejado junto al poste.
local function seat()
    local l = S.lent
    S.lent = nil
    if l and ok(l.pc) then l.pc:SetActorTickEnabled(true) end
    if l then try("balizas", calm, l.marks) end
    if not l or not ok(l.pawn) then return end
    if same(l.pawn:GetAttachParentActor(), l.seat) then l.pawn:K2_SetActorRelativeLocation(l.rel, false, {}, true)
    elseif G.dist(loc(l.pawn), l.fake) < G.dist(loc(l.pawn), l.pos) then place(l.pawn, l.pos, rotOf(l.pawn)) end
end

-- Al empezar el fotograma: si faltó el aviso tardío, se le devuelve ahora y se deja descansar un fotograma.
local missed = false
function T.back()
    if not S.lent then return end
    missed = true
    try("asiento", seat)
end

-- Un tren cuelga del poste al que va su primer vagón, que suele ser la máquina, y el juego solo lo mueve si el
-- jugador está cerca de ese poste. Al empujar hacia otro planeta deja de estarlo en cuanto la máquina entra en la
-- vía del portal: lo daría por vacío, lo pararía 3 s y lo llevaría de golpe al final. Mientras el juego calcula se
-- pone al jugador junto al poste, y vuelve a su asiento antes de dibujar.
local AWAY = 20000 -- cm; de un planeta a otro hay mucho más
function T.escort(pc)
    if missed then missed = false; return end
    if not ok(pc.Pawn) or not next(S.paths) then return end
    local chair, mine = pc.Pawn:GetAttachParentActor(), nil
    if not ok(chair) then return end
    for _, cars in pairs(S.cars or {}) do
        for _, c in ipairs(cars) do
            if ok(c) and c.ReplicatedMovementData.movementState == 1 and same(chair:GetAttachParentActor(), c) then mine = trainOf(c, cars) end
        end
    end
    local post = mine and #mine > 1 and mine[1].ReplicatedMovementData.TargetSlot.Component
    if not ok(post) then return end
    post = post:GetOwner()
    local me, rel = loc(pc.Pawn), pc.Pawn.RootComponent.RelativeLocation
    if G.dist(loc(post), me) < AWAY then return end
    local fake = G.add(loc(post), G.mul(vec(post:GetActorUpVector()), 300))
    S.lent = { pawn = pc.Pawn, pc = pc, seat = chair, rel = { X = rel.X, Y = rel.Y, Z = rel.Z }, pos = me, fake = fake, marks = try("balizas", beacons) }
    late.run(pc:GetWorld(), function() try("asiento", seat) end)
    pc:SetActorTickEnabled(false) -- si no, creería que ha cambiado de planeta y ocultaría el suelo de este
    pc.Pawn:K2_SetActorLocation(fake, false, {}, true)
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
