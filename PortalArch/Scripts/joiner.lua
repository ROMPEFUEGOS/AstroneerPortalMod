-- Une dos postes a través de un portal. El juego solo une postes cercanos: se coge el del otro lado,
-- se suelta donde se vería a través del portal, se espera a que nazca la unión y se devuelve.
local K = require("kinds")
local C = require("curves")
local paths = require("paths")
local channel = require("channel")
local portal = require("portal")
local L = require("links")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, same, try, log, vec, loc, rotOf, all, place, toast, name, after = E.ok, E.same, E.try, E.log, E.vec, E.loc, E.rotOf, E.all, E.place, E.toast, E.name, E.after
local J = {}

-- En la mano o como silueta de colocación.
J.HELD = { [1] = true, [4] = true }
local SLOTTED = 2

J.REACH = 5500 -- distancia al portal a la que se miran los postes

-- Ficha de un poste: lo que se lee del juego una vez por pasada y sirve para todos los portales.
function J.readPost(c)
    local o = c:GetOwner()
    if not ok(o) then return nil end
    return { post = c, actor = o, state = o:GetMotionState(), P = loc(o), id = o:GetAddress() }
end

-- Todos los postes de un tipo, leídos ahora: para lo que se hace una sola vez (una tecla, una unión).
function J.readAll(kind)
    local out = {}
    for _, c in ipairs(all(kind.post)) do out[#out + 1] = J.readPost(c) end
    return out
end

-- Ranuras libres delante de un portal. «posts»: fichas de J.readPost. «live»: las uniones
-- que hay, o una función que las da (solo se piden si hay algún poste delante). «links»: las del poste.
local function openSlots(kind, p, posts, live)
    local out = {}
    for _, x in ipairs(posts) do
        local c, o, state = x.post, x.actor, x.state
        local l = state ~= SLOTTED and G.toLocal(p.frame, x.P)
        if l and l.X > 0 and G.len(l) < J.REACH then
            if type(live) == "function" then live = live() end
            local id, taken, links = x.id, {}, {}
            for _, k in ipairs(live) do
                if not k.guide then
                    local a, b = k.oneId == id, k.twoId == id
                    if a then taken[k.from.SlotName:ToString()] = true end
                    if b then taken[k.to.SlotName:ToString()] = true end
                    if a ~= b then links[#links + 1] = k end
                end
            end
            c[kind.slots]:ForEach(function(_, e)
                local s = e:get()
                if ok(s.Component) and not taken[s.SlotName:ToString()] then
                    out[#out + 1] = { post = c, actor = o, id = id, links = links, held = J.HELD[state] or false,
                        at = paths.slotAt({ Component = s.Component, SlotName = s.SlotName }) }
                end
            end)
        end
    end
    return out, live
end

local function better(state, score, best)
    if not best then return true end
    if (state == "bad") ~= (best.state == "bad") then return best.state == "bad" end
    return score < best.score
end

-- Mejor unión posible a través del portal, con la curva en el espacio de p. Para unirlos hay que coger
-- un poste, y pierde sus uniones: con una se puede rehacer (ver J.unite), con más no.
function J.pairOf(kind, net, p, posts, live)
    local f, g, lim, best = p.frame, p.other.frame, K.limits(kind, net), nil
    local theirs
    theirs, live = openSlots(kind, p.other, posts, live)
    if #theirs == 0 then return end
    for _, b in ipairs(theirs) do b.near = G.mapSlot(g, f, b.at) end
    for _, a in ipairs(openSlots(kind, p, posts, live)) do
        for _, b in ipairs(theirs) do
            local state, score = G.fit(a.at, b.near, lim)
            if state and a.id ~= b.id and (#a.links < 2 or #b.links < 2) then
                local w, twist = G.link(a.at, b.near)
                local curve = G.mapRail(w, function(v) return G.toLocal(f, v) end, function(v) return G.toLocal(f, G.add(f.O, v)) end)
                local front = G.cut(curve)
                if front then
                    local hole = front.t0 == 0 and front.e or front.s
                    if not G.inWindow(hole, f.S, S.win) then state = "bad" end
                    if better(state, score, best) then
                        twist.up = G.toLocal(f, G.add(f.O, twist.up))
                        best = { a = a, b = b, state = state, score = score, curve = curve, twist = twist, held = a.held or b.held, dist = G.dist(w.s, w.e) }
                    end
                end
            end
        end
    end
    return best
end

-- El tramo propio del poste y sus topes los dibuja la red, no el poste: al devolverlo se
-- quedan flotando donde estuvo, así que se llevan con él.
local function bring(kind, net, ghost, a, b)
    local n, mine = 0, {}
    for _, r in ipairs(S.paths) do
        if ok(r.native) then mine[r.native:GetAddress()] = true end
        for _, list in ipairs({ r.comps, r.aprons }) do
            for _, c in ipairs(list) do if ok(c) then mine[c:GetAddress()] = true end end
        end
    end
    for _, k in ipairs(K.list) do
        local other = K.networkOf(k)
        if other then other[k.locals]:ForEach(function(_, v) local sp = v:get().Spline; if ok(sp) then mine[sp:GetAddress()] = true end end) end
    end
    for _, c in ipairs(all("SplineMeshComponent")) do
        if not mine[c:GetAddress()] then
            try("tramo del poste", function()
                local w = C.read(c)
                if G.dist(w.s, ghost) < 900 and G.dist(w.e, ghost) < 900 then
                    c:SetStartAndEnd(G.mapPoint(a, b, w.s), G.mapDir(a, b, w.st), G.mapPoint(a, b, w.e), G.mapDir(a, b, w.et), true)
                    n = n + 1
                end
            end)
        end
    end
    try("topes", function()
        local done = {}
        for _, m in pairs(kind.stoppers(net)) do
            if ok(m) and not done[m:GetAddress()] then
                done[m:GetAddress()] = true
                for i = 0, m:GetInstanceCount() - 1 do
                    local out = {}
                    m:GetInstanceTransform(i, out, true)
                    local t = out.OutInstanceTransform or out
                    local at, q, k = vec(t.Translation), t.Rotation, vec(t.Scale3D)
                    if G.dist(at, ghost) < 900 then
                        m:UpdateInstanceTransform(i, { Translation = G.mapPoint(a, b, at), Rotation = G.mapQuat(a, b, q), Scale3D = k }, true, true, true)
                        n = n + 1
                    end
                end
            end
        end
    end)
    log("%s: %d piezas del poste devueltas con él", kind.name, n)
end

-- Mientras se une, el poste de verdad está fuera de su sitio. Si justo entonces se guarda la partida, se
-- guardaría así: cada movimiento se apunta y, al entrar, el que siga donde se dejó vuelve a su sitio.
local function remember(kind, real, rot, ghost)
    if not real or not ghost then return end
    local list = L.decode(S.readFile("moves.lua") or "")
    list[#list + 1] = { kind = kind.id, real = real, rot = rot, ghost = ghost }
    while #list > 20 do table.remove(list, 1) end
    S.writeFile("moves.lua", "return " .. L.data(list) .. "\n")
end

function J.repair()
    if S.join then return end
    for _, m in ipairs(L.decode(S.readFile("moves.lua") or "")) do
        for _, c in ipairs(all(K.byId[m.kind].post)) do
            local a = c:GetOwner()
            local spot = ok(a) and channel.spotOf(a)
            local to = spot and L.near(spot, m.ghost, 5) and channel.placeOf(m.real)
            if to then
                place(a, to, m.rot)
                log("poste %s: la partida se guardó a media unión; devuelto a su sitio", name(a))
            end
        end
    end
end

-- Al nacer la unión el juego suelta del suelo lo que tenga cerca: se vuelve a fijar.
local function holdArch(x, t)
    if not ok(x.a) then return end
    local root = x.a:K2_GetRootComponent()
    local sim, off = root:IsSimulatingPhysics(FName("None")), G.dist(loc(x.a), x.pos)
    if not sim and off <= 1 then return end
    if not x.told then x.told = true; log("arco suelto a los %.2f s: física=%s desplazado=%.0f cm; fijado", t, tostring(sim), off) end
    if sim then root:SetSimulatePhysics(false) end
    place(x.a, x.pos, x.rot)
    x.a:SetIsAttachedToTerrain(true)
end

-- Lo que hay que recordar de la unión para volver a dibujarla al cargar.
local function record(kind, p, sp, base, pos, c, had, profile)
    local a, b = p.frame, p.other.frame
    local r0, r1 = sp:GetStartRoll(), sp:GetEndRoll()
    return {
        kind = kind.id, near = p.side, np = G.toLocal(a, loc(base)), fp = G.toLocal(b, pos), had = had, profile = profile,
        oneNear = c.one:GetAddress() == base:GetAddress(),
        curve = G.mapRail(C.read(sp), function(v) return G.toLocal(a, v) end, function(v) return G.toLocal(a, G.add(a.O, v)) end),
        twist = type(r0) == "number" and type(r1) == "number"
            and { up = G.toLocal(a, G.add(a.O, vec(sp:GetSplineUpDir()))), r0 = r0, r1 = r1 } or nil,
    }
end

-- Si aun así el poste se ha enganchado a otro más cercano, esa unión cruzaría el espacio y le dejaría sin
-- ranura. Se quita cogiendo y soltando el otro en su sitio, si no tiene más uniones que perder.
-- Devuelve false mientras queda algo por soltar.
function J.unhook(kind, net, actor, base, beside)
    local live, clear = K.connections(kind, net), true
    for _, c in ipairs(live) do
        local mine = same(c.one, actor) and c.to or same(c.two, actor) and c.from
        local other = mine and mine.Component:GetOwner()
        if other and not c.guide and not same(other, base) and not (beside and same(other, beside)) then
            local n = 0
            for _, x in ipairs(live) do if same(x.one, other) or same(x.two, other) then n = n + 1 end end
            log("%s %d de más con %s%s", kind.name, c.id, name(other), n > 1 and "; tiene otras uniones, no se toca" or "; se quita")
            if n == 1 then
                local post, pos, rot = mine.Component, loc(other), rotOf(other)
                clear = false
                post:HandlePickedUp(true)
                after(0.4, function()
                    if not ok(other) or not ok(post) then return end
                    place(other, pos, rot)
                    post:HandleDropped(other:K2_GetRootComponent(), pos, vec(other:GetActorUpVector()))
                end)
            end
        end
    end
    return clear
end

-- El poste que se puede coger: mejor uno sin uniones. Si tiene una, no debe haber vagones en ella ni parados
-- en el poste de al lado, y no puede ser otra que cruce un portal. Devuelve la unión, false si no se puede.
local function linkOf(kind, side)
    if #side.links == 0 then return nil end
    local c = side.links[1]
    if #side.links > 1 then return false end
    for _, r in ipairs(S.paths) do if r.kind == kind and r.id == c.id then return false end end
    for _, v in ipairs(kind.cars and all(kind.cars) or {}) do
        local on = v:GetAttachParentActor()
        if v.ReplicatedMovementData.CurrentRailConnectionID == c.id or ok(on) and (same(on, c.one) or same(on, c.two)) then return false end
    end
    return c
end

-- Devuelve "ocupado" si hay que esperar a que se aparte un vagón.
function J.unite(pc, kind, p, pick)
    local net = K.networkOf(kind)
    if S.join or not p or not net then return end
    if not channel.paired(p) then toast(pc, "El canal del portal está cambiando: espera un momento"); return end
    if paths.savedOf(p, kind) then toast(pc, "Este portal ya tiene una " .. kind.name); return end
    pick = pick or J.pairOf(kind, net, p, J.readAll(kind), K.connections(kind, net))
    if not pick then toast(pc, "Faltan " .. kind.posts .. " libres delante de cada portal"); return end
    if pick.state == "bad" then toast(pc, "Los " .. kind.posts .. " están demasiado lejos, demasiado cerca o mal orientados"); return end
    local near, far, link = pick.a.post, pick.b.post, linkOf(kind, pick.b)
    if link ~= nil then
        local other = linkOf(kind, pick.a)
        if other == nil or link == false then near, far, p, link = far, near, p.other, other end
    end
    if link == false then toast(pc, "Aparta el tren de los " .. kind.posts .. " del portal para unirlos"); return "ocupado" end
    local actor, base, a, b = far:GetOwner(), near:GetOwner(), p.frame, p.other.frame
    local pos, rot = loc(actor), rotOf(actor)
    local ghost, turn = G.mapPoint(b, a, pos), G.mapRot(b, a, rot)
    -- Un poste recién cogido se une por sus dos ranuras a la vez. Si tenía una unión, su vecino se lleva también
    -- un momento a este lado, sin cogerlo para que conserve las demás, y las dos nacen juntas.
    local beside = link and (same(link.one, actor) and link.two or link.one)
    local bpos, brot = beside and loc(beside), beside and rotOf(beside)
    local bghost, shy = beside and G.mapPoint(b, a, bpos), nil
    -- El tramo con el vecino nace en este lado: no se enseña hasta que está en su sitio.
    local function veil(on)
        if on then
            local c = beside and ok(beside) and K.linked(kind, net, beside, actor)
            local m = c and K.nativeOf(kind, net, c.id)
            if m and not (shy and same(shy, m)) then shy = m; m:SetHiddenInGame(true, true) end
        elseif shy then
            if ok(shy) then shy:SetHiddenInGame(false, true) end
            shy = nil
        end
    end
    local function lend(on)
        if not beside or not ok(beside) then return end
        if on then place(beside, G.mapPoint(b, a, bpos), G.mapRot(b, a, brot)) else place(beside, bpos, brot) end
    end

    local arches = {}
    for _, x in ipairs({ p, p.other }) do
        arches[#arches + 1] = { a = x.arch, pos = loc(x.arch), rot = rotOf(x.arch) }
        portal.solid(x, false)
    end
    -- Crear una unión excava el terreno por donde pasa, también bajo el arco.
    local dig = net[kind.deform]
    local power, reach = dig.Intensity, net[kind.max]
    dig.Intensity = 0
    -- Aquí al lado puede haber otros postes sueltos, y el juego lo engancharía también a ellos.
    net[kind.max] = math.min(reach, math.max(pick.dist, G.dist(ghost, loc(base)), beside and G.dist(pos, bpos) or 0) + 200)
    log("unir %s: %s + %s, %.0f cm", kind.name, name(base), name(actor), G.dist(ghost, loc(base)))
    local t0, dropped, done, built, had, profile = os.clock(), false, nil, nil, nil, nil
    local function finish()
        if ok(net) then net[kind.deform].Intensity = power; net[kind.max] = reach end
        veil(false)
        S.join, S.abort = nil, nil
    end
    -- Si se separan los portales, se descarga el mod o algo falla a medias, el poste vuelve a su sitio.
    S.abort = function()
        finish()
        if done or not ok(actor) then return end
        lend(false)
        place(actor, pos, rot)
        if not dropped then far:HandleDropped(actor:K2_GetRootComponent(), pos, b.U) end
        log("unión cortada a medias: poste devuelto")
    end
    local real, breal = try("apuntar poste", channel.spotOf, actor), beside and try("apuntar poste", channel.spotOf, beside)
    far:HandlePickedUp(true)
    place(actor, ghost, turn)
    lend(true)
    try("apuntar poste", remember, kind, real, rot, try("apuntar poste", channel.spotOf, actor))
    if beside then try("apuntar poste", remember, kind, breal, brot, try("apuntar poste", channel.spotOf, beside)) end

    S.join = function()
        local t = os.clock() - t0
        if not ok(net) or not ok(actor) or not ok(base) then finish(); return end
        for _, x in ipairs(arches) do holdArch(x, t) end
        if not done then veil(true) end
        local c = K.linked(kind, net, base, actor)
        local sp = c and K.nativeOf(kind, net, c.id)
        if sp then
            if not had then
                had = sp:GetCollisionEnabled()
                profile = kind.floor and sp:GetCollisionProfileName():ToString() or nil
            end
            K.ghostly(kind, net, c.id)
        end
        if not dropped and t > 0.5 then
            dropped = true
            place(actor, ghost, turn)
            lend(true)
            far:HandleDropped(actor:K2_GetRootComponent(), ghost, a.U)
        end
        if c and not c.guide then built = built or t end
        if not done and dropped and ((built and t > built + 0.6) or t > 7) then
            done = t
            log("%s creada a los %.2f s, cerrada a los %.2f s", kind.name, built or -1, t)
            sp = c and not c.guide and sp
            lend(false)
            place(actor, pos, rot)
            if sp then
                p.link.rails = p.link.rails or {}
                table.insert(p.link.rails, record(kind, p, sp, base, pos, c, had, profile))
                S.saveLinks()
                S.nextScan = 0
            end
            if beside then
                -- El tramo de al lado se ha dibujado en este lado: al soltar el poste en su sitio se recalcula.
                far:HandleDropped(actor:K2_GetRootComponent(), pos, b.U)
                veil(false)
                bring(kind, net, bghost, a, b)
                log("%s con %s: %s", kind.name, name(beside), K.linked(kind, net, beside, actor) and "conservada" or "perdida")
            end
            bring(kind, net, ghost, a, b)
            local clear = try("uniones de más", J.unhook, kind, net, actor, base, beside)
            if clear == false then net[kind.max] = net[kind.min] else net[kind.max] = reach end
            toast(pc, sp and kind.done or "El juego no ha creado la unión")
        end
        -- Unos segundos más sujetando los arcos.
        if done and t > done + 3 then
            finish()
            bring(kind, net, ghost, a, b)
            if beside then bring(kind, net, bghost, a, b) end
        end
    end
end

return J
