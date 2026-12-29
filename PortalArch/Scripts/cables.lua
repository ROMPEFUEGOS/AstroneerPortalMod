-- Cables que el jugador lleva de un objeto a otro: electricidad (plataformas, extensores, divisores,
-- interruptores…) y automatización (botones, sensores, temporizadores…).
-- Con el enchufe en la mano y apuntando a través del portal se enseña el cable hasta la toma que se
-- esté mirando; al soltarlo se conecta con la función del propio juego. El juego corta un cable por
-- distancia según su BreakDistance: se amplía solo en los que cruzan, y aquí se vigila el largo.
-- Los cables que tiran de los objetos (enganche de vehículos, cabrestante) no se admiten.
local rope = require("rope")
local channel = require("channel")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, same, try, log, vec, loc, static, all, after, toast, name = E.ok, E.same, E.try, E.log, E.vec, E.loc, E.static, E.all, E.after, E.toast, E.name
local T = {}

local FAR = 1e9
local SAG = 0.15
local AIM = math.cos(math.rad(15)) -- desviación máxima al apuntar a una toma
local TOUCH = 350                  -- distancia a la toma desde donde da el cursor
local GRACE = 0.4                  -- margen entre la última guía y el momento de soltar
local held, shown                  -- cable en la mano y su guía
local nextFind, nextSlots, nextSync = 0, 0, 0
local spots = {}                   -- tomas candidatas al otro lado
local tries = {}                   -- intentos de rehacer cada cable guardado y cuándo toca el siguiente

---------------------------------------------------------------- lectura

local function ref(r) return { Component = r.Component, SlotName = r.SlotName } end
local function at(r) return vec(r.Component:GetSlotTransform(r).Translation) end
local function isWire(c) return c:IsA(static("/Script/Astro.PlacingActuatorConnection")) end

-- Lo que hace falta de un cable del juego, o nil si no es de los que se admiten.
local function read(c)
    if c.IsIndicator or c.UsePhysicsConstraint or not ok(c.SourceSlot.Component) then return nil end
    local wire = isWire(c)
    if not wire and not c.CanConnectSlots then return nil end
    local data = c.m_replicationData
    local loose = not ok(c.TargetSlot.Component) and not ok(c.ConnectedComponent)
    return { conn = c, wire = wire, from = ref(c.SourceSlot), to = not loose and ref(c.TargetSlot) or nil,
        held = loose and not c.Built and not data.Destroying and not data.bIsRetracting }
end

-- Portales delante de los que está un punto; el jugador puede estar en cualquiera de los dos lados.
local function portalsAt(pos, reach)
    local out = {}
    for _, p in ipairs(S.portals) do
        local l = G.toLocal(p.frame, pos)
        if (p.ready or p.other.ready) and l.X > 0 and G.len(l) < reach and not p.loose and not p.other.loose then out[#out + 1] = p end
    end
    return out
end

local function findHeld()
    for _, c in ipairs(all("SlotConnection")) do
        local x = try("leer cable", read, c)
        -- El anclaje de oxígeno del propio jugador también es un cable a medio conectar: no cuenta.
        if x and x.held and not (S.pc and same(x.from.Component:GetOwner(), S.pc.Pawn)) then
            x.limit = x.wire and c.ComponentBreakDistance or c.BreakDistance
            x.owner = x.from.Component:GetOwner()
            x.near = portalsAt(at(x.from), x.limit)
            x.p = x.near[1]
            if x.p then return x end
        end
    end
end

-- ¿Sigue el jugador con él en la mano? Si no, ¿lo ha soltado sin conectarlo a nada?
local function state(x)
    if not ok(x.conn) then return "suelto" end
    local now = try("leer cable", read, x.conn)
    if not now then return "suelto" end
    if now.held then
        local timer = x.conn.DestroyTimer
        local h = timer and timer.Handle
        return type(h) == "number" and h ~= 0 and "suelto" or "mano"
    end
    return now.to and "conectado" or "suelto"
end

---------------------------------------------------------------- tomas al otro lado

local function slotsNear(q, x)
    local out = {}
    local keep = x.conn.BreakDistance
    x.conn.BreakDistance = FAR -- CanConnect también mira la distancia real
    for _, comp in ipairs(all("SlotsComponent")) do
        local o = comp:GetOwner()
        if ok(o) and not same(o, x.owner) then
            local l = G.toLocal(q.frame, loc(o))
            if l.X > -500 and G.len(l) < x.limit + 1500 then
                comp.Slots:ForEach(function(_, e)
                    local r = { Component = comp, SlotName = e:get().Name }
                    if try("toma", function() return x.conn:CanConnect(r) end) then out[#out + 1] = { ref = r, pos = at(r) } end
                end)
            end
        end
    end
    x.conn.BreakDistance = keep
    return out
end

local function actuatorsNear(q, x)
    local out = {}
    for _, comp in ipairs(all("ActuatorComponent")) do
        local o = comp:GetOwner()
        if ok(o) and not same(o, x.owner) and ok(o.StaticMeshComponent) then
            local pos = loc(o)
            local l = G.toLocal(q.frame, pos)
            if l.X > 0 and G.len(l) < x.limit then out[#out + 1] = { comp = o.StaticMeshComponent, pos = pos, up = vec(o:GetActorUpVector()) } end
        end
    end
    return out
end

-- Rayo del cursor, tal como lo calcula el juego. El enchufe no sirve para apuntar: se dibuja casi un metro
-- por encima y no pasa del largo del cable.
local function cursor(pc)
    local o, d = {}, {}
    if not pc:GetCursorVector(o, d) or not o.X or not d.X then return nil end
    o, d = vec(o), vec(d)
    local n = G.len(d)
    if n < 1e-3 then return nil end
    return o, G.mul(d, 1 / n)
end

-- Dónde da el cursor al otro lado del portal, si pasa por el hueco.
local function beyond(p, eye, ray, reach)
    local a, b = p.frame, p.other.frame
    local e, f = G.toLocal(a, eye), G.toLocal(a, G.add(eye, G.mul(ray, 100)))
    local dx = f.X - e.X
    if e.X <= 0 or dx >= 0 then return nil end
    local k = e.X / -dx
    local cut = G.v(0, e.Y + (f.Y - e.Y) * k, e.Z + (f.Z - e.Z) * k)
    if not G.inWindow(cut, a.S, S.win) then return nil end
    local from, dir = G.mapPoint(a, b, G.fromLocal(a, cut)), G.mapDir(a, b, ray)
    local none, hit = { R = 0, G = 0, B = 0, A = 0 }, {}
    local q = p.other
    if static("/Script/Engine.Default__KismetSystemLibrary"):LineTraceSingle(q.arch, from, G.add(from, G.mul(dir, reach)), 0, false, { q.arch, q.back, q.quad }, 0, hit, true, none, none, 0) then
        return vec(hit.ImpactPoint)
    end
end

-- La toma a la que se apunta: la más cercana a donde da el cursor al otro lado o, si no da en nada, la
-- más alineada con él.
local function aimed(x, eye, ray, p)
    local best
    local s = at(x.from)
    local spot = try("cursor al otro lado", beyond, p, eye, ray, x.limit + 500)
    for _, t in ipairs(spots[p] or {}) do
        if ok(t.ref and t.ref.Component or t.comp) then
            local d = G.sub(G.mapPoint(p.other.frame, p.frame, t.pos), eye)
            local c = G.dot(d, ray) / G.len(d)
            local far = spot and G.dist(spot, t.pos)
            local on = c > AIM or far and far < TOUCH
            if far then c = 2 - far / 1e4 end -- dar en algo cuenta más que la alineación
            if on and (not best or c > best.c) then
                local w = rope.curve(p, s, t.pos, SAG)
                if w and G.dist(w.s, w.e) < x.limit then best = { c = c, t = t, w = w, p = p } elseif w then x.long = true end
            end
        end
    end
    return best
end

---------------------------------------------------------------- dibujo

-- El cable eléctrico es una sola malla curvada; el de automatización, una fila de segmentos.
local function styleOf(c, mat)
    local sp, seg = c.SplineMeshComponent, c.SegmentComponent
    if ok(sp) and ok(sp.StaticMesh) then
        local k = sp:GetStartScale()
        return { mesh = sp.StaticMesh, mat = mat or sp:GetMaterial(0), axis = sp:GetForwardAxis(), scale = { X = k.X, Y = k.Y } }
    end
    if ok(seg) and ok(seg.StaticMesh) then
        return { mesh = seg.StaticMesh, mat = mat or seg:GetMaterial(0), axis = rope.HOSE_AXIS, unit = 200 * c.SegmentScale, scale = { X = c.SegmentScale, Y = c.SegmentScale } }
    end
end

function T.hide()
    if not shown then return end
    E.destroy(shown.pieces)
    for _, c in ipairs(shown.held) do if ok(c) then try("devolver cable de la mano", function() c:SetVisibility(true, false) end) end end
    shown = nil
end

-- El cable del juego se va hacia lo que hay detrás del arco: mientras se enseña la guía, sobra.
local function hideHeld(x)
    for _, c in ipairs({ x.conn.SplineMeshComponent, x.conn.SegmentComponent }) do
        if ok(c) and c:IsVisible() then c:SetVisibility(false, false); shown.held[#shown.held + 1] = c end
    end
end

local function guide(world, x, pick)
    if shown and not rope.moved(shown.w, pick.w) then shown.t = pick.t; hideHeld(x); return end
    T.hide()
    local g = rope.globals()
    local style = styleOf(x.conn, g and g.IndicatorMaterial)
    if style then shown = rope.draw(world, x.p, pick.w, style); shown.t, shown.held = pick.t, {}; hideHeld(x) end
end

---------------------------------------------------------------- conectar

-- Crea el cable entre dos tomas y lo libra del límite de distancia del juego.
local function plug(from, to, class)
    local base = class:GetCDO()
    local keep = base.BreakDistance
    base.BreakDistance = FAR
    local c = try("MakeConnection", function()
        return static("/Script/Astro.Default__SlotsComponent"):MakeConnection(from, to, class, true, true)
    end)
    base.BreakDistance = keep
    if not ok(c) then return nil end
    c.BreakDistance = FAR
    return c, keep
end

local function track(p, from, to, conn, limit, saved)
    S.cables[#S.cables + 1] = { near = p, from = from, to = to, conn = conn, limit = limit, saved = saved, pieces = {}, comps = {} }
    nextSync = 0
end

local function save(p, from, to, limit)
    local s = {
        near = p.side, limit = limit,
        np = G.toLocal(p.frame, loc(from.Component:GetOwner())), nslot = from.SlotName:ToString(),
        fp = G.toLocal(p.other.frame, loc(to.Component:GetOwner())), fslot = to.SlotName:ToString(),
    }
    p.link.cables = p.link.cables or {}
    table.insert(p.link.cables, s)
    S.saveLinks()
    return s
end

local function connect(pc, x, t)
    local p = x.p
    if not channel.paired(p) then toast(pc, "El canal del portal está cambiando: espera un momento"); return end
    if x.wire then
        -- El cable de automatización lo termina el que está en la mano: si ya no existe, no se puede.
        if not ok(x.conn) then
            log("cable de automatización: el juego lo ha retirado antes de conectarlo")
            toast(pc, "No se ha podido conectar: con el cable aún en la mano, pulsa F6")
            return
        end
        x.conn.BreakDistance, x.conn.ComponentBreakDistance = FAR, FAR
        x.conn:MakeComponentConnection(t.comp, t.pos, t.up)
        log("cable de automatización: %s -> %s", name(x.owner), name(t.comp:GetOwner()))
        nextSync = 0
        return
    end
    local class = x.class
    if ok(x.conn) then x.conn:BreakImmediately() end -- el que vuelve a su sitio ocupa la toma
    after(0.15, function()
        if not ok(x.from.Component) or not ok(t.ref.Component) then return end
        local c, limit = plug(x.from, t.ref, class)
        log("cable %s: %s -> %s: %s", name(class), name(x.owner), name(t.ref.Component:GetOwner()), c and "conectado" or "el juego no lo ha creado")
        if c then track(p, x.from, t.ref, c, limit, save(p, x.from, t.ref, limit)) end
        toast(pc, c and "Cable conectado a través del portal" or "No se ha podido conectar el cable")
    end)
end

-- Desde el teclado: conecta lo que enseña la guía. Devuelve true si había algo.
function T.force(pc)
    if not held or not shown then return false end
    local x, t = held, shown.t
    held = nil
    T.hide()
    connect(pc, x, t)
    return true
end

-- Al soltar un cable de automatización el juego lo destruye: hay que adelantarse.
local hooked
local function hookRelease()
    if hooked then return end
    hooked = true
    try("aviso de soltar cable", RegisterHook, "/Script/Astro.SlotConnection:ServerReleaseCable", function(self)
        if held and held.wire and shown and same(self:get(), held.conn) then T.force(S.pc) end
    end)
end

---------------------------------------------------------------- cables puestos

local function unhide(t)
    for _, c in ipairs({ t.native, t.native2 }) do if ok(c) then try("devolver cable", function() c:SetVisibility(true, false) end) end end
end

local function remove(i, forgetIt)
    local t = S.cables[i]
    E.destroy(t.pieces)
    unhide(t)
    table.remove(S.cables, i)
    if forgetIt and t.saved then
        local list = t.near.link.cables or {}
        for k = #list, 1, -1 do if list[k] == t.saved then table.remove(list, k) end end
        S.saveLinks()
    end
end

function T.drop()
    T.hide()
    held = nil
    for i = #S.cables, 1, -1 do remove(i, false) end
    nextFind, nextSlots, nextSync = 0, 0, 0
    tries = {}
end

local function redraw(world, t, w)
    if #t.pieces > 0 and not rope.moved(t.w, w) then return end
    E.destroy(t.pieces)
    local style = t.style or styleOf(t.conn)
    local d = style and rope.draw(world, t.near, w, style) or { pieces = {}, comps = {} }
    t.pieces, t.comps, t.w, t.mat = d.pieces, d.comps, w, style and style.mat
end

local function hideNative(t)
    for _, c in ipairs({ t.native, t.native2 }) do if ok(c) and c:IsVisible() then c:SetVisibility(false, false) end end
end

local function syncPower(world)
    for i = #S.cables, 1, -1 do
        local t = S.cables[i]
        if not t.wire then
            if not ok(t.conn) or not ok(t.from.Component) or not ok(t.to.Component) or not ok(t.conn.TargetSlot.Component) then
                remove(i, true)
                log("cable retirado")
            else
                local w = rope.curve(t.near, at(t.from), at(t.to), SAG)
                if not w or G.dist(w.s, w.e) > t.limit * 1.1 then
                    log("cable cortado: %s", w and "demasiado largo" or "ya no pasa por el portal")
                    try("cortar", function() t.conn:BreakImmediately() end)
                    remove(i, true)
                else
                    t.native, t.native2 = t.conn.SplineMeshComponent, t.conn.SegmentComponent
                    redraw(world, t, w)
                    hideNative(t)
                    if ok(t.native) then rope.paint(t, t.native:GetMaterial(0)) end
                end
            end
        end
    end
end

-- Los de automatización los guarda el objeto de origen; solo hay que reconocer los que cruzan.
local function syncWires(world)
    local live = {}
    for _, comp in ipairs(all("ActuatorComponent")) do
        local o = comp:GetOwner()
        local s = ok(o) and loc(o)
        local near = s and portalsAt(s, 3500) or {}
        if #near > 0 then
            local n = 0
            comp.Connections.Connectors:ForEach(function(_, e)
                local k = e:get()
                if not k.bInUse then return end
                n = n + 1
                local target = ok(k.TargetComponent) and k.TargetComponent:GetOwner()
                local to = ok(target) and loc(target)
                if not to or G.dist(s, to) < 3500 then return end
                local p, w
                for _, q in ipairs(near) do
                    if not w and G.len(G.toLocal(q.other.frame, to)) < 7000 then
                        p, w = q, rope.curve(q, G.add(s, G.mul(vec(o:GetActorUpVector()), 40)), G.add(to, G.mul(vec(target:GetActorUpVector()), 40)), SAG)
                    end
                end
                if w then live[#live + 1] = { key = comp:GetAddress() .. " " .. target:GetAddress(), p = p, w = w, comp = comp } end
            end)
            for _, x in ipairs(live) do if x.comp == comp then x.only = n == 1 end end
        end
    end
    for _, x in ipairs(live) do
        local t
        for _, o in ipairs(S.cables) do if o.wire and o.key == x.key then t = o end end
        if not t then
            local m = x.comp.CableMeshes
            t = { near = x.p, wire = true, key = x.key, pieces = {}, comps = {},
                style = ok(m) and ok(m.StaticMesh) and { mesh = m.StaticMesh, mat = m:GetMaterial(0), axis = rope.HOSE_AXIS, unit = 54, scale = { X = 0.27, Y = 0.27 } } or nil }
            -- La malla es común a todos los cables de ese objeto: solo se oculta si este es el único.
            t.native = x.only and m or nil
            S.cables[#S.cables + 1] = t
            log("cable de automatización a través del portal")
        end
        t.seen = true
        if t.style then redraw(world, t, x.w) end
        hideNative(t)
    end
    for i = #S.cables, 1, -1 do
        local t = S.cables[i]
        if t.wire and not t.seen and (t.near.ready or t.near.other.ready) then remove(i, false); log("cable de automatización retirado") end
        t.seen = nil
    end
end

-- Al cargar, el juego corta los cables demasiado largos: se vuelven a poner los guardados.
local function restore()
    local missing, now = {}, os.clock()
    for _, p in ipairs(S.portals) do
        if p.ready or p.other.ready then
            for _, s in ipairs(p.link.cables or {}) do
                local have = s.near ~= p.side or tries[s] and now < tries[s].at
                for _, t in ipairs(S.cables) do have = have or t.saved == s end
                if not have then 
                    -- Los objetos pueden tardar en cargar: se insiste cada vez menos, pero no se olvida.
                    local n = tries[s] and tries[s].n + 1 or 1
                    tries[s] = { n = n, at = now + math.min(60, 2 ^ (n - 1)) }
                    missing[#missing + 1] = { p = p, s = s }
                end
            end
        end
    end
    if #missing == 0 then return end
    for _, comp in ipairs(all("SlotsComponent")) do
        local o = comp:GetOwner()
        local pos = ok(o) and loc(o)
        for _, m in ipairs(pos and missing or {}) do
            for _, side in ipairs({ { m.p, "np", "nslot", "from" }, { m.p.other, "fp", "fslot", "to" } }) do
                if G.dist(G.toLocal(side[1].frame, pos), m.s[side[2]]) < 60 then
                    comp.Slots:ForEach(function(_, e)
                        local slot = e:get()
                        if slot.Name:ToString() == m.s[side[3]] then
                            m[side[4]] = { Component = comp, SlotName = slot.Name }
                            if side[4] == "from" then m.class = slot.ConnectionClass end
                        end
                    end)
                end
            end
        end
    end
    local conns = all("SlotConnection")
    for _, m in ipairs(missing) do
        if m.from and m.to and ok(m.class) then
            local c
            for _, x in ipairs(conns) do
                if ok(x) and same(x.SourceSlot.Component, m.from.Component) and same(x.TargetSlot.Component, m.to.Component)
                    and x.SourceSlot.SlotName:ToString() == m.s.nslot and x.TargetSlot.SlotName:ToString() == m.s.fslot then c = x; c.BreakDistance = FAR end
            end
            c = c or plug(m.from, m.to, m.class)
            log("cable guardado: %s", c and "puesto de nuevo" or "el juego no lo ha creado")
            if c then tries[m.s] = nil; track(m.p, m.from, m.to, c, m.s.limit, m.s) end
        elseif tries[m.s].n == 5 then log("cable guardado: aún no se encuentran sus tomas") end
    end
end

---------------------------------------------------------------- bucle

local function follow(pc, now)
    if not held then
        if now < nextFind then return end
        nextFind = now + 0.25
        held = findHeld()
        if not held then return end
        held.class = held.conn:GetClass()
        nextSlots = 0
        log("cable en la mano: %s desde %s", name(held.class), name(held.owner))
    end
    local x = held
    local how = state(x)
    if how == "mano" then
        if now >= nextSlots then
            nextSlots = now + 2
            spots = {}
            for _, p in ipairs(x.near) do
                spots[p] = x.wire and actuatorsNear(p.other, x) or slotsNear(p.other, x)
                if x.count ~= #spots[p] then x.count = #spots[p]; log("  tomas posibles al otro lado de %s: %d", name(p.arch), #spots[p]) end
            end
        end
        local eye, ray = cursor(pc)
        local pick
        x.long = false
        for _, p in ipairs(eye and x.near or {}) do
            local k = aimed(x, eye, ray, p)
            if k and (not pick or k.c > pick.c) then pick = k end
        end
        if pick then x.p = pick.p; guide(pc:GetWorld(), x, pick); x.last, x.lastPick = now, pick.t
        elseif x.long and not x.warned then
            x.warned = true
            toast(pc, ("Demasiado lejos: este cable llega a %d metros"):format(x.limit // 100))
        elseif shown and now - (x.last or 0) > GRACE then T.hide() end
        return
    end
    held = nil
    T.hide()
    if how == "suelto" and x.lastPick and now - x.last < GRACE then connect(pc, x, x.lastPick) end
end

function T.tick(pc)
    if S.join or S.cfg.cables == false then return end
    local close = false
    for _, p in ipairs(S.portals) do close = close or p.ready end
    if not close then T.hide(); held = nil; return end
    hookRelease()
    local now = os.clock()
    try("cable en la mano", follow, pc, now)
    if now < nextSync then return end
    nextSync = now + 1
    try("cables guardados", restore)
    try("cables", syncPower, pc:GetWorld())
    try("cables de automatización", syncWires, pc:GetWorld())
end

return T
