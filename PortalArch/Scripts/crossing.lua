-- Cruce de personas y vehículos: detecta quién atraviesa el plano y lo lleva al otro lado.
local portal = require("portal")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, vec, loc, rotOf, static, planets, all, place, topOf, after = E.ok, E.try, E.log, E.vec, E.loc, E.rotOf, E.static, E.planets, E.all, E.place, E.topOf, E.after
local win = S.win
local X = {}

-- Un tren de vehículos cruza entero en el mismo frame: si no, los enganches se rompen.
local function convoy(first)
    local group, has = { first }, { [first:GetAddress()] = true }
    local pairs_ = {}
    for _, c in ipairs(all("SlotConnection")) do
        local a, b = c.SourceSlot.Component, c.TargetSlot.Component
        -- Un cable tendido a través de un portal no arrastra al vehículo del otro lado.
        if ok(a) and ok(b) and not (c.BreakDistance and c.BreakDistance > 1e6) then pairs_[#pairs_ + 1] = { topOf(a:GetOwner()), topOf(b:GetOwner()) } end
    end
    local vehicle = static("/Script/Astro.VehicleBase")
    local i = 1
    while group[i] do
        local me = group[i]:GetAddress()
        for _, pr in ipairs(pairs_) do
            for k = 1, 2 do
                local other = pr[3 - k]
                if pr[k]:GetAddress() == me and not has[other:GetAddress()] and other:IsA(vehicle) then
                    has[other:GetAddress()] = true
                    group[#group + 1] = other
                end
            end
        end
        i = i + 1
    end
    return group
end

local function chassisOf(actor)
    local c = actor:GetComponentByClass(static("/Script/Astro.WheeledChassisComponent"))
    return ok(c) and c or nil
end

-- Las ruedas son cuerpos físicos propios unidos al chasis por articulaciones: hay que
-- moverlas a la vez, o la articulación tira del chasis hacia el portal de origen.
local function wheelsOf(actor)
    local out, c = {}, chassisOf(actor)
    if c then c.WheelColliders:ForEach(function(_, e) local w = e:get(); if ok(w) then out[#out + 1] = w end end) end
    return out
end

local function snapshot(comp)
    local none, r = FName("None"), comp:K2_GetComponentRotation()
    local s = { comp = comp, pos = vec(comp:K2_GetComponentLocation()), rot = { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll } }
    if comp:IsSimulatingPhysics(none) then
        s.lv, s.av = vec(comp:GetPhysicsLinearVelocity(none)), vec(comp:GetPhysicsAngularVelocityInDegrees(none))
    end
    return s
end

-- Cuánto hay que subir para que ninguna rueda quede bajo el suelo del destino.
local function liftFor(points, to, ignore)
    local lib, up, lift = static("/Script/Engine.Default__KismetSystemLibrary"), to.frame.U, 0
    local none = { R = 0, G = 0, B = 0, A = 0 }
    for _, p in ipairs(points) do
        local hit = {}
        if lib:LineTraceSingle(to.arch, G.add(p, G.mul(up, 400)), G.sub(p, G.mul(up, 100)), 0, false, ignore, 0, hit, true, none, none, 0) then
            local h = G.dot(G.sub(vec(hit.ImpactPoint), p), up) + 90
            if h > lift then lift = h end
        end
    end
    return math.min(lift, 400)
end

-- Al salir el primero, los remolques quedan detrás del portal de salida. Si ahí hay terreno u otra
-- cosa, se adelanta el convoy entero hasta que quepa. Devuelve cuánto.
local function pushOut(group, from, to, ignore)
    local lib, g = static("/Script/Engine.Default__KismetSystemLibrary"), to.frame
    local none = { R = 0, G = 0, B = 0, A = 0 }
    local function hits(y, z, x0, x1)
        return lib:LineTraceSingle(to.arch, G.fromLocal(g, G.v(x0, y, z)), G.fromLocal(g, G.v(x1, y, z)), 0, false, ignore, 0, {}, true, none, none, 0)
    end
    local back, front, stuck = 0, 0, false
    for _, a in ipairs(group) do
        local l = G.toLocal(g, G.mapPoint(from.frame, g, loc(a)))
        back, front = math.min(back, l.X), math.max(front, l.X)
        if l.X < -50 and hits(l.Y, l.Z + 150, 60, l.X - 200) then stuck = true end
    end
    if not stuck then return 0 end
    local push = 300 - back
    if hits(0, 250, 60, front + push + 300) then log("convoy: sin sitio ni detrás ni delante de la salida"); return 0 end
    log("convoy: detrás de la salida no cabe, se adelanta %.0f cm", push)
    return push
end

local function carry(actor, from, to, ignore, push)
    local a, b = from.frame, to.frame
    local none = FName("None")
    local root = actor:K2_GetRootComponent()
    local bodies, points = {}, {}
    for _, w in ipairs(wheelsOf(actor)) do
        local s = snapshot(w)
        bodies[#bodies + 1] = s
        points[#points + 1] = G.add(G.mapPoint(a, b, s.pos), G.mul(b.F, push))
    end
    if try("simula", function() return root:IsSimulatingPhysics(none) end) then table.insert(bodies, 1, snapshot(root)) end
    local move, wv = actor.AstroMovementComponent, nil
    if not ok(move) then move = actor:IsA(static("/Script/Astro.VtolItem")) and actor.MovementComponent or nil end
    if ok(move) then wv = vec(move.Velocity) else move = nil end

    local lift = #points > 0 and try("altura", liftFor, points, to, ignore) or 0
    local raise = G.add(G.mul(b.U, lift), G.mul(b.F, push))
    place(actor, G.add(G.mapPoint(a, b, loc(actor)), raise), G.mapRot(a, b, rotOf(actor)))
    for _, s in ipairs(bodies) do
        s.comp:K2_SetWorldLocationAndRotation(G.add(G.mapPoint(a, b, s.pos), raise), G.mapRot(a, b, s.rot), false, {}, true)
    end
    for _, s in ipairs(bodies) do
        if s.lv then
            s.comp:SetPhysicsLinearVelocity(G.mapDir(a, b, s.lv), false, none)
            s.comp:SetPhysicsAngularVelocityInDegrees(G.mapDir(a, b, s.av), false, none)
        end
    end
    if #points > 0 then
        log("vehiculo %s: %d ruedas, elevado %.0f cm", actor:GetFName():ToString(), #points, lift)
        for _, t in ipairs({ 0.1, 0.5, 1, 2, 4 }) do
            after(t, function()
                if not ok(actor) then return end
                local l, far = G.toLocal(b, loc(actor)), 0
                for _, w in ipairs(wheelsOf(actor)) do far = math.max(far, G.dist(vec(w:K2_GetComponentLocation()), loc(actor))) end
                log("  +%.1fs local=(%.0f %.0f %.0f) rueda mas lejana=%.0f", t, l.X, l.Y, l.Z, far)
            end)
        end
    end
    if move then
        local v = G.mapDir(a, b, wv)
        move.Velocity.X, move.Velocity.Y, move.Velocity.Z = v.X, v.Y, v.Z
    end
end

function X.turnPlayer(pc, from, to)
    local pawn = pc.Pawn
    try("control", function()
        local r = pc:GetControlRotation()
        pc:SetControlRotation(G.mapRot(from.frame, to.frame, { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll }))
    end)
    try("planeta", function()
        local dest = planets():GetPlanet(to.arch, false)
        local now = pawn:GetLocalSolarBody()
        if ok(dest) and not (ok(now) and now:GetAddress() == dest:GetAddress()) then pawn:AuthoritySetLocalSolarBody(dest) end
    end)
end

local function cross(pc, m, from, to)
    local group = m.vehicle and (try("convoy", convoy, m.actor) or { m.actor }) or { m.actor }
    portal.solid(to, false)
    local ignore = { to.arch, to.back, to.quad, pc.Pawn }
    for _, a in ipairs(group) do ignore[#ignore + 1] = a end
    local push = #group > 1 and try("sitio para el convoy", pushOut, group, from, to, ignore) or 0
    for _, a in ipairs(group) do try("carry", carry, a, from, to, ignore, push) end
    local pawn = pc.Pawn
    local mine = m.pawn
    if m.vehicle and ok(pawn) then
        local top = topOf(pawn):GetAddress()
        for _, a in ipairs(group) do mine = mine or a:GetAddress() == top end
    end
    if mine then
        -- Lo que lleva en la mano va suelto por el aire, detrás del cursor: se quedaría al otro lado.
        local item = ok(pawn) and pawn.HeldItem
        if ok(item) and not ok(item:GetAttachParentActor()) and G.dist(loc(item), from.frame.O) < 3000 then
            try("objeto en la mano", carry, item, from, to, ignore, push)
        end
        X.turnPlayer(pc, from, to)
    end
    m.last, m.leaving = {}, to
    for _, o in ipairs(S.movers) do
        for _, a in ipairs(group) do
            if o.actor == a then o.last, o.leaving, o.behind = {}, to, push == 0 and a ~= m.actor and a:GetAddress() ~= m.actor:GetAddress() end
        end
    end
    log("cruce de %d objeto(s), primero %s", #group, m.actor:GetFName():ToString())
end

-- Quién puede cruzar: los vehículos sueltos y el jugador si va a pie.
function X.findMovers()
    local old = {}
    for _, m in ipairs(S.movers) do if ok(m.actor) then old[m.actor:GetAddress()] = m end end
    S.movers = {}
    if #S.portals == 0 then return end
    local rail = static("/Script/Astro.RailCarBase")
    for _, v in ipairs(all("VehicleBase")) do
        if not v:IsA(rail) and not ok(v:GetAttachParentActor()) then
            S.movers[#S.movers + 1] = old[v:GetAddress()] or { actor = v, vehicle = true, last = {} }
        end
    end
end

-- Lo que se lleva en la mano no puede estar al otro lado del portal: si el juego lo deja allí, se trae.
local nextHand = 0
-- Lo que se lleva en la mano pasa de «from» a «to» si así queda más cerca de «near».
function X.bring(item, from, to, near)
    if not ok(item) or ok(item:GetAttachParentActor()) then return end
    local at = loc(item)
    if G.dist(G.mapPoint(from.frame, to.frame, at), near) < G.dist(at, near) then carry(item, from, to, {}, 0) end
end

local function fetchHeld(pawn)
    local item = pawn.HeldItem
    if S.through or os.clock() < nextHand or not ok(item) or ok(item:GetAttachParentActor()) then return end
    local me, it = loc(pawn), loc(item)
    if G.dist(me, it) < 5000 then return end
    for _, p in ipairs(S.portals) do
        if p.ready and G.dist(G.mapPoint(p.other.frame, p.frame, it), me) < 3000 then
            nextHand = os.clock() + 0.5
            log("objeto en la mano %s: estaba al otro lado; se trae", item:GetFName():ToString())
            carry(item, p.other, p, { p.arch, p.back, p.quad, pawn }, 0)
            return
        end
    end
end

function X.tick(pc)
    local pawn = pc.Pawn
    try("objeto en la mano", fetchHeld, pawn)
    if not S.me or S.me.actor ~= pawn then S.me = { actor = pawn, pawn = true, last = {} } end
    local movers = { table.unpack(S.movers) }
    for _, m in ipairs(S.loose) do movers[#movers + 1] = m end
    if not ok(pawn:GetAttachParentActor()) then movers[#movers + 1] = S.me else S.me.last = {} end

    for _, m in ipairs(movers) do
        if ok(m.actor) then
            local at = loc(m.actor)
            for _, p in ipairs(S.portals) do
                local l = G.toLocal(p.frame, at)
                if math.abs(l.X) < 1500 and math.abs(l.Y) < 1500 then
                    if m.leaving == p then
                        p.open = true
                        if l.X > 700 then m.leaving = nil end
                    elseif p.ready and l.X > 0 and G.inWindow(l, p.frame.S, win) then
                        p.open = true
                    end
                    -- Mientras el convoy sale manda el primero que cruzó: si un remolque recula un poco en la salida
                    -- vuelve al sitio de detrás del que venía, y no se lleva a todos de vuelta.
                    if p.ready and not (m.behind and m.leaving == p) and G.crossed(m.last[p], l, p.frame.S, win) then
                        cross(pc, m, p, p.other)
                        p.other.open = true
                        break
                    end
                    m.last[p] = l
                else
                    m.last[p] = nil
                    -- El último de un convoy largo aparece muy por detrás: le queda pasar por la salida.
                    if m.leaving == p then
                        if l.X < 0 and l.X > -20000 and math.abs(l.Y) < 1500 then p.open = true else m.leaving = nil end
                    end
                end
            end
        end
    end
end

return X
