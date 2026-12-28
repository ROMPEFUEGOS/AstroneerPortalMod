-- Vías y andamios que ya atraviesan un portal. El juego guarda una sola unión entre los dos postes,
-- con su curva entera en el espacio de un lado: esa malla se oculta y se dibujan dos trozos.
-- Los vagones siguen la curva original: al cruzar el plano, la curva pasa al otro espacio.
local K = require("kinds")
local C = require("curves")
local crossing = require("crossing")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, vec, loc, rotOf, all, place, name = E.ok, E.try, E.log, E.vec, E.loc, E.rotOf, E.all, E.place, E.name
local P = {}

-- El juego cambia los materiales al terminar de construir: se copian los actuales.
local function dress(r, c)
    local native, net = r.native, r.net
    local mesh = ok(native.StaticMesh) and native.StaticMesh or net[r.kind.mesh]
    if not ok(c.StaticMesh) or c.StaticMesh:GetAddress() ~= mesh:GetAddress() then c:SetStaticMesh(mesh) end
    for i = 0, native:GetNumMaterials() - 1 do
        local want, have = native:GetMaterial(i), c:GetMaterial(i)
        if ok(want) and not (ok(have) and have:GetAddress() == want:GetAddress()) then c:SetMaterial(i, want) end
    end
end

-- La curva se apoya en su «arriba»: también hay que llevarlo al otro lado, o en otro planeta el
-- vagón sale tumbado.
local function setNative(r)
    r.want = C.whole(r.near, r.curve, r.twist, r.space ~= r.near)
    C.bend(r.native, r.want, G.v(0, 0, 0))
end

-- Al cargar, el juego calcula el giro con los postes en su sitio real (dos planetas): no sirve.
local function twistOf(c, near, oneHere)
    local a, b, f, g = P.slotAt(c.from), P.slotAt(c.to), near.frame, near.other.frame
    if oneHere then b = G.mapSlot(g, f, b) else a = G.mapSlot(g, f, a) end
    local _, t = G.link(a, b)
    t.up = G.toLocal(f, G.add(f.O, t.up))
    return t
end

function P.slotAt(ref)
    local t = ref.Component:GetSlotTransform(ref)
    return G.slot(vec(t.Translation), t.Rotation, vec(ref.Component:GetOwner():GetActorUpVector()))
end

local function forget(r)
    E.destroy(r.pieces)
    -- El juego reutiliza estas mallas para otras uniones.
    if ok(r.native) then try("devolver malla", function() r.native:SetHiddenInGame(false, true) end) end
    for _, h in ipairs(r.hit or {}) do if ok(h) then try("devolver colisión", function() h:SetCollisionEnabled(h == r.native and r.had or 1) end) end end
end

local function start(world, kind, net, near, saved, c)
    local r = { kind = kind, near = near, space = near, saved = saved, id = c.id, net = net }
    local first = G.toLocal(near.frame, loc(c.one))
    local oneHere = G.dist(first, saved.np) < S.SPOT_TOL
    local same = oneHere == saved.oneNear
    r.curve = same and saved.curve or G.reverse(saved.curve)
    r.native = K.nativeOf(kind, net, c.id)
    if not r.native then return end
    r.had = saved.had or 1
    r.native, r.hit = K.ghostly(kind, net, c.id)
    r.native:SetHiddenInGame(true, true)
    r.twist = same and saved.twist or try("giro", twistOf, c, near, oneHere)
        or { up = G.toLocal(near.frame, G.add(near.frame.O, vec(r.native:GetSplineUpDir()))), r0 = 0, r1 = 0 }
    setNative(r)
    r.pieces, r.comps, r.aprons = {}, {}, {}
    local two = C.halves(near, r.curve, r.twist)
    if not two then log("%s %d: no atraviesa el plano del portal", kind.name, c.id); forget(r); return end
    local axis = r.native:GetForwardAxis()
    local function look(p)
        dress(r, p)
        if kind.floor then
            p:SetCollisionProfileName(FName(saved.profile or "BlockAll"), false)
            p:SetCollisionEnabled(3)
        end
    end
    for i, w in ipairs(two) do r.pieces[i], r.comps[i] = C.piece(world, w, axis, look) end
    if kind.floor then
        for i, w in ipairs(C.aprons(near, r.curve, r.twist)) do
            r.pieces[2 + i], r.aprons[i] = C.piece(world, w, axis, look)
            r.aprons[i]:SetVisibility(false, true)
        end
        r.apronsOn = true
    end
    log("%s %d dibujada a los dos lados", kind.name, c.id)
    return r
end

-- Retira el dibujo sin olvidar la unión: al volver a mirar se rehace si sigue encajando.
function P.drop(near)
    for i = #S.paths, 1, -1 do
        local r = S.paths[i]
        if not near or r.near == near or r.near.other == near then forget(r); table.remove(S.paths, i) end
    end
end

function P.savedOf(p, kind)
    for _, s in ipairs(p.link.rails or {}) do if (s.kind or "rail") == kind.id then return s end end
end

local function syncKind(world, kind)
    local net = K.networkOf(kind)
    if not net then return end
    local live = K.connections(kind, net)
    for i = #S.paths, 1, -1 do
        local r, there = S.paths[i], false
        if r.kind == kind then
            for _, c in ipairs(live) do there = there or c.id == r.id end
            if not there then
                forget(r)
                table.remove(S.paths, i)
                local list = r.near.link.rails
                for k = #list, 1, -1 do if list[k] == r.saved then table.remove(list, k) end end
                S.saveLinks()
                log("%s %d retirada", kind.name, r.id)
            elseif ok(r.native) then
                r.native:SetHiddenInGame(true, true)
                if r.native:GetCollisionEnabled() ~= 0 then K.ghostly(kind, net, r.id) end
                for _, c in ipairs(r.comps) do if ok(c) then try("vestir", dress, r, c) end end
            end
        end
    end
    for _, p in ipairs(S.portals) do
        for _, saved in ipairs(p.link.rails or {}) do
            local have = (saved.kind or "rail") ~= kind.id or saved.near ~= p.side or S.failed[saved]
            for _, r in ipairs(S.paths) do have = have or r.saved == saved end
            if not have then
                local function at(q, post, where) return G.dist(G.toLocal(q.frame, loc(post)), where) < S.SPOT_TOL end
                for _, c in ipairs(live) do
                    if not c.guide and ((at(p, c.one, saved.np) and at(p.other, c.two, saved.fp)) or (at(p, c.two, saved.np) and at(p.other, c.one, saved.fp))) then
                        local r = try("montar " .. kind.name, start, world, kind, net, p, saved, c)
                        if r then S.paths[#S.paths + 1] = r else S.failed[saved] = true end
                        break
                    end
                end
            end
        end
    end
end

function P.sync(world)
    S.cars = {}
    for _, kind in ipairs(K.list) do try("sincronizar " .. kind.id, syncKind, world, kind) end
    for _, r in ipairs(S.paths) do
        if r.kind.cars and not S.cars[r.kind.id] then S.cars[r.kind.id] = all(r.kind.cars) end
    end
end

---------------------------------------------------------------- vagones

local function aboard(pawn, car)
    local a, me = pawn, car:GetAddress()
    for _ = 1, 12 do
        if not ok(a) then return false end
        if a:GetAddress() == me then return true end
        a = a:GetAttachParentActor()
    end
    return false
end

local function carsOn(r)
    local out = {}
    for _, c in ipairs(S.cars[r.kind.id] or {}) do
        if ok(c) and c.ReplicatedMovementData.CurrentRailConnectionID == r.id then out[#out + 1] = c end
    end
    return out
end

local function moveCars(pc, r, group)
    r.near.open, r.near.other.open = true, true
    local lead, mine = group[1], false
    for _, c in ipairs(group) do if aboard(pc.Pawn, c) then lead, mine = c, true end end
    local l, now = G.toLocal(r.space.frame, loc(lead)), os.clock()
    if l.X >= -5 or l.X <= -5000 or now < (r.nextFlip or 0) then return end
    r.nextFlip = now + 0.5
    local from, to = r.space, r.space.other
    r.space = to
    setNative(r)
    for _, c in ipairs(group) do place(c, G.mapPoint(from.frame, to.frame, loc(c)), G.mapRot(from.frame, to.frame, rotOf(c))) end
    if mine then crossing.turnPlayer(pc, from, to) end
    log("vagón %s cruza por la vía %d hacia %s, jugador a bordo=%s", name(lead), r.id, to.side, tostring(mine))
end

function P.tick(pc)
    for _, r in ipairs(S.paths) do
        if ok(r.native) then
            -- Si el juego recalcula la curva entre los postes reales, se vuelve a poner la nuestra.
            if G.dist(vec(r.native:GetStartPosition()), r.want.s) > 5 or G.dist(vec(r.native:GetEndPosition()), r.want.e) > 5 then
                if not r.told then r.told = true; log("%s %d: el juego recalculó la curva; repuesta", r.kind.name, r.id) end
                setNative(r)
            end
            local group = r.kind.cars and carsOn(r) or {}
            if #group > 0 then moveCars(pc, r, group) end
        end
        -- El suelo invisible asoma por detrás del portal: solo existe mientras alguien cruza.
        local on = r.near.open or r.near.other.open or false
        if r.kind.floor and on ~= r.apronsOn then
            r.apronsOn = on
            for _, c in ipairs(r.aprons) do if ok(c) then c:SetCollisionEnabled(on and 3 or 0) end end
        end
    end
end

return P
