-- Anclajes de oxígeno a través del portal. El juego los une al colocarlos si hay otro a menos de unos
-- 25 m, y solo corta el cable cuando uno de los dos se mueve y quedan más lejos (BreakDistance). Así
-- que se lleva un momento el anclaje junto al otro, se unen y se devuelve, todo en el mismo frame.
-- La unión es la del juego: el oxígeno y la electricidad pasan solos. Aquí solo se dibuja el cable.
local rope = require("rope")
local joiner = require("joiner")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, vec, loc, rotOf, all, place, name = E.ok, E.try, E.log, E.vec, E.loc, E.rotOf, E.all, E.place, E.name
local T = {}

local NEAR = 3000      -- distancia al portal a la que se miran los anclajes
local SAG = 0.25       -- cuánto cuelga el cable
local TRIES = 3
local tried = {}
local posts, nextPosts, nextLook = {}, 0, 0
local shown            -- guía

local function read(c)
    local o, at = c:GetOwner(), c.AttachComponent
    if not ok(o) or not ok(at) or not ok(at.Slot.Component) then return nil end
    local slot = { Component = at.Slot.Component, SlotName = at.Slot.SlotName }
    local state = o:GetMotionState()
    local held = c.Placing or joiner.HELD[state] or false
    if state == 2 or not (held or c.Placed) then return nil end
    return { post = c, actor = o, attach = at, held = held, id = at:GetAddress(), reach = at.TetherAttachDistance,
        P = vec(slot.Component:GetSlotTransform(slot).Translation) }
end

-- Anclajes delante de cada portal.
local function around(p)
    local out = {}
    for _, c in ipairs(posts) do
        local x = ok(c) and try("leer anclaje", read, c)
        if x then
            local l = G.toLocal(p.frame, x.P)
            if l.X > 0 and G.len(l) < NEAR then out[#out + 1] = x end
        end
    end
    return out
end

-- Malla con la que el juego dibuja ese cable: iría en línea recta de un portal a otro.
local function nativeOf(a, b)
    if not ok(S.nets.tether) then S.nets.tether = all("TetherManager")[1] end
    local found
    if not ok(S.nets.tether) then return end
    S.nets.tether.repState.StableEdgeArray:ForEach(function(_, e)
        local s = e:get()
        local x, y = s.Edge.A, s.Edge.B
        if ok(x) and ok(y) then
            x, y = x:GetAddress(), y:GetAddress()
            if (x == a.id and y == b.id) or (x == b.id and y == a.id) then found = s.View.MeshComponent end
        end
    end)
    return ok(found) and found or nil
end

local function connected(a, b)
    local yes = false
    a.attach.ConnectedTetherPosts:ForEach(function(_, e) local o = e:get(); yes = yes or (ok(o) and o:GetAddress() == b.id) end)
    return yes
end

local function connect(p, a, b, g)
    local keep, pos, rot = g.BreakDistance, loc(b.actor), rotOf(b.actor)
    local f, q = p.frame, p.other.frame
    g.BreakDistance = 1e9
    -- Junto a la entrada puede haber otros a los que también se engancharía: por un momento no admiten.
    local ghost, others = G.mapPoint(q, f, b.P), {}
    for _, c in ipairs(all("TetherAttachComponent")) do
        try("apartar anclaje", function()
            local o = c:GetOwner()
            if c:GetAddress() ~= a.id and c:GetAddress() ~= b.id and ok(o) and c.CanAttach == true and G.dist(loc(o), ghost) < 6000 then
                others[#others + 1] = c
                c.CanAttach = false
            end
        end)
    end
    try("unir anclajes", function()
        place(b.actor, G.mapPoint(q, f, pos), G.mapRot(q, f, rot))
        b.post:AttachTethers(false)
    end)
    try("devolver anclaje", place, b.actor, pos, rot)
    for _, c in ipairs(others) do try("devolver anclaje", function() c.CanAttach = true end) end
    g.BreakDistance = keep
    local done = connected(a, b)
    log("anclajes %s + %s: %s", name(a.actor), name(b.actor), done and "unidos a través del portal" or "el juego no los ha unido directamente")
    return done
end

local function remove(i)
    local t = S.tethers[i]
    E.destroy(t.pieces)
    if ok(t.native) then try("devolver cable", function() t.native:SetVisibility(true, false) end) end
    table.remove(S.tethers, i)
end

function T.hide()
    if shown then E.destroy(shown.pieces); shown = nil end
end

function T.drop()
    T.hide()
    for i = #S.tethers, 1, -1 do remove(i) end
    nextPosts, nextLook = 0, 0
end

-- Uniones que ya existen y las que faltan, entre los dos lados de p.
local function pairsOf(p, g)
    local links, best = {}, nil
    local theirs = around(p.other)
    if #theirs == 0 then return links end
    for _, a in ipairs(around(p)) do
        for _, b in ipairs(theirs) do
            -- Si están cerca de verdad, es cosa del juego.
            if a.id ~= b.id and G.dist(a.P, b.P) > g.BreakDistance then
                local w = rope.curve(p, a.P, b.P, SAG)
                if not a.held and not b.held and connected(a, b) then
                    links[#links + 1] = { a = a, b = b, w = w }
                elseif w then
                    local d = G.dist(w.s, w.e)
                    local held = a.held or b.held
                    if d < math.min(a.reach, b.reach) and (not best or (held and not best.held) or (held == best.held and d < best.d)) then
                        best = { a = a, b = b, w = w, d = d, held = held }
                    end
                end
            end
        end
    end
    return links, best
end

-- Pone al día los cables dibujados de una pareja de portales.
local function sync(world, p, links, g)
    local live = {}
    for _, x in ipairs(links) do
        local key = x.a.id .. " " .. x.b.id
        live[key] = true
        local t
        for _, o in ipairs(S.tethers) do if o.near == p and o.key == key then t = o end end
        if not t then
            t = { near = p, key = key, native = nativeOf(x.a, x.b) }
            local mat = t.native and t.native:GetMaterial(0)
            t.mat = ok(mat) and mat or g.DefaultMaterial
            local d = x.w and rope.draw(world, p, x.w, rope.hose(g, t.mat)) or { pieces = {}, comps = {} }
            t.pieces, t.comps = d.pieces, d.comps
            S.tethers[#S.tethers + 1] = t
            log("cable de anclaje dibujado a los dos lados")
        end
        if not ok(t.native) then t.native = nativeOf(x.a, x.b) end
        if t.native then
            if t.native:IsVisible() then t.native:SetVisibility(false, false) end
            rope.paint(t, t.native:GetMaterial(0))
        end
    end
    for i = #S.tethers, 1, -1 do
        local t = S.tethers[i]
        if t.near == p and not live[t.key] then remove(i); log("cable de anclaje retirado") end
    end
end

local function guide(world, p, x, g)
    if shown and G.dist(shown.w.s, x.w.s) < 1 and G.dist(shown.w.e, x.w.e) < 1 then return end
    T.hide()
    shown = rope.draw(world, p, x.w, rope.hose(g, g.IndicatorMaterial))
end

function T.tick(pc)
    if S.join or S.cfg.tethers == false then return end
    local now, close = os.clock(), false
    for _, p in ipairs(S.portals) do close = close or p.ready end
    if not close then T.hide(); return end
    if now < nextLook then return end
    nextLook = now + 0.25
    if now >= nextPosts then posts, nextPosts = all("TetherPostComponent"), now + 1 end
    local g = rope.globals()
    if not g then return end
    local world, held = pc:GetWorld(), nil
    for _, p in ipairs(S.portals) do
        if p.side == "a" and (p.ready or p.other.ready) and not p.loose and not p.other.loose then
            local links, best = pairsOf(p, g)
            if best and best.held then held = { p = p, x = best }
            elseif best and #links == 0 then
                local key = string.format("%s %s %.0f %.0f", best.a.id, best.b.id, best.a.P.X, best.b.P.X)
                tried[key] = (tried[key] or 0) + 1
                -- La primera pasada solo espera: el juego está uniendo el anclaje recién puesto.
                if tried[key] > 1 and tried[key] <= TRIES + 1 and connect(p, best.a, best.b, g) then links = pairsOf(p, g) end
            end
            sync(world, p, links, g)
        end
    end
    if held then
        tried = {} -- al volver a colocarlo se intenta de nuevo
        guide(world, held.p, held.x, g)
    else T.hide() end
end

return T
