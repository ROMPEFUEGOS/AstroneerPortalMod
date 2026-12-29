-- El cursor del juego atraviesa el portal: señalar, coger, colocar y pulsar al otro lado con las
-- funciones del propio juego, sin programar cada objeto.
-- El juego saca un rayo de la cámara cada fotograma y mide el alcance desde el personaje. Si el cursor
-- pasa por el hueco, mientras el juego calcula se le pone la cámara justo a la salida del otro portal y se
-- amplía el alcance hasta donde da el rayo; antes de dibujar se deja todo como estaba.
local crossing = require("crossing")
local late = require("late")
local beyond = require("beyond")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, vec, loc, static = E.ok, E.try, E.log, E.vec, E.loc, E.static
local same = E.same
local C = {}
local NONE = { R = 0, G = 0, B = 0, A = 0 }
local MARGIN = 500
local CLICKABLE = 4 -- canal «clickable» del juego: hay cosas, como los vagones, que el de visibilidad no ve
local saved        -- lo que hay que devolver
local fired = false -- ¿llegó el aviso tardío del fotograma anterior? Sin él no se podría devolver la cámara
local check        -- dónde tiene que haber dado el juego en el fotograma anterior
local good, bad = 0, 0

-- Por qué no pasa: se apunta solo cuando cambia, o el registro se llenaría.
local why
local lastP, lastAt = nil, -9 -- portal por el que ha pasado el cursor hace poco
local function because(text)
    if text ~= why then why = text; log("cursor: %s", text) end
end

function C.report() return ("%d fotogramas bien, %d mal; %s"):format(good, bad, why or "sin usar") end

-- Rayo del cursor, tal como lo calcula el juego.
function C.ray(pc)
    local o, d = {}, {}
    if not pc:GetCursorVector(o, d) or not o.X or not d.X then return nil end
    o, d = vec(o), vec(d)
    local n = G.len(d)
    if n < 1e-3 then return nil end
    return o, G.mul(d, 1 / n)
end

-- Por dónde cruza el rayo el hueco de p (en el mundo), y el rayo que sale por el otro portal.
function C.through(p, eye, ray)
    local a, b = p.frame, p.other.frame
    local e, f = G.toLocal(a, eye), G.toLocal(a, G.add(eye, G.mul(ray, 100)))
    local dx = f.X - e.X
    if e.X <= 0 or dx >= 0 then return nil end
    local k = e.X / -dx
    local cut = G.v(0, e.Y + (f.Y - e.Y) * k, e.Z + (f.Z - e.Z) * k)
    if not G.inWindow(cut, a.S, S.win) then return nil end
    cut = G.fromLocal(a, cut)
    local dir = G.mapDir(a, b, ray)
    return cut, G.add(G.mapPoint(a, b, cut), dir), dir
end

function C.trace(world, from, to, ignore)
    local hit = {}
    if static("/Script/Engine.Default__KismetSystemLibrary"):LineTraceSingle(world, from, to, CLICKABLE, false, ignore, 0, hit, true, NONE, NONE, 0) then
        return vec(hit.ImpactPoint)
    end
end

-- Dónde da al otro lado un rayo que sale por el portal q.
function C.hit(q, from, dir, reach)
    return C.trace(q.arch, from, G.add(from, G.mul(dir, reach)), { q.arch, q.back, q.quad })
end

-- El juego lleva al asiento, desde donde estén, al jugador y a la cámara: irían volando de un planeta a
-- otro. El jugador cruza antes por el portal, como a pie, y la cámara del vehículo, ya asentada, hereda la
-- vista de una auxiliar puesta a la salida, mirando hacia donde se miraba: desde ahí se acerca como siempre.
local function board(s, rig)
    local a, b, pc, pawn = s.p.frame, s.p.other.frame, s.pc, s.pc.Pawn
    lastP = nil
    E.place(pawn, G.mapPoint(a, b, loc(pawn)), G.mapRot(a, b, E.rotOf(pawn)))
    crossing.turnPlayer(pc, s.p, s.p.other)
    local at, rot = G.fromLocal(b, G.v(60, 0, 650)), G.mapRot(a, b, s.rot)
    local eye = E.spawn(pc:GetWorld(), "/Script/Engine.CameraActor", at, rot)
    eye.CameraComponent.bConstrainAspectRatio = false
    eye.CameraComponent.FieldOfView = s.pcm.CameraCachePrivate.POV.FOV
    pc:SetViewTargetWithBlend(eye, 0, 0, 0, false)
    rig:SetActorTickEnabled(false) -- que no coja impulso para volar de planeta a planeta
    local adopt = rig.bAdoptTransitionSourceView
    local function riding() return ok(pc) and ok(rig) and ok(pc.Pawn) and ok(pc.Pawn:GetAttachParentActor()) end
    local function finish()
        if ok(rig) then rig:SetActorTickEnabled(true); rig.bAdoptTransitionSourceView = adopt end
        if riding() then pc:SetViewTargetWithBlend(rig, 0.6, 1, 0, false)
        elseif ok(pc) and ok(eye) and same(s.pcm.ViewTarget.Target, eye) and ok(s.rig) then pc:SetViewTargetWithBlend(s.rig, 0, 0, 0, false) end
        E.after(1, function() E.destroy({ eye }) end)
    end
    E.after(0.05, function()
        if not riding() then return finish() end
        -- Primero se coloca de golpe junto al jugador, sin enseñarla: así olvida de dónde venía.
        rig:SetActorTickEnabled(true)
        rig.bAdoptTransitionSourceView = false
        pc:SetViewTargetWithBlend(rig, 5, 0, 0, false)
        s.pcm.PendingViewTarget.Target = nil
        local since, last, calm = os.clock(), nil, 0 -- s, cm por fotograma, cm al jugador
        local function watch()
            if not riding() then return finish() end
            local spot = loc(rig)
            calm = last and G.dist(spot, last) < 100 and G.dist(spot, loc(pc.Pawn)) < 4000 and calm + 1 or 0
            last = spot
            if calm >= 4 or os.clock() - since > 0.8 then return finish() end
            E.after(0, watch)
        end
        watch()
    end)
    log("cursor: el jugador se monta al otro lado")
end

-- Devuelve la cámara y el alcance. «inTime» es falso si ya se ha dibujado: la cámara es otra.
local function restore(inTime)
    local s = saved
    saved = nil
    if not s then return end
    if ok(s.tool) then s.tool.PrimaryComponentTick.TickGroup = s.group; s.tool.MaxDistance, s.tool.SmallItemMaxDistance, s.tool.MaxInteractionWidgetDistance = s.max, s.small, s.widget end
    if ok(s.cable) then s.cable.PrimaryActorTick.TickGroup = s.cableGroup end
    if not ok(s.pcm) then return end
    -- Si al pulsar el juego ha cambiado de cámara (al montarse en algo del otro lado), esa se respeta.
    local next_ = s.pcm.PendingViewTarget.Target
    if not ok(next_) or same(next_, s.rig) then next_ = s.pcm.ViewTarget.Target end
    s.pcm.PendingViewTarget.Target = nil
    if ok(next_) and not same(next_, s.rig) then
        log("cursor: cambio de cámara a %s", E.name(next_))
        if ok(s.pc.Pawn:GetAttachParentActor()) and G.dist(loc(next_), s.at) > 5000 and ok(s.rig) then
            try("montarse al otro lado", board, s, next_)
            return
        end
        s.pc:SetViewTargetWithBlend(next_, 0.3, 0, 0, false)
    end
    if inTime then
        local v = s.pcm.CameraCachePrivate.POV
        v.Location.X, v.Location.Y, v.Location.Z = s.at.X, s.at.Y, s.at.Z
        v.Rotation.Pitch, v.Rotation.Yaw, v.Rotation.Roll = s.rot.Pitch, s.rot.Yaw, s.rot.Roll
    end
end

local function shift(pc, tool, p, from, hit)
    local pcm = pc.PlayerCameraManager
    if ok(pcm.PendingViewTarget.Target) or not ok(pcm.ViewTarget.Target) then return false end -- cambiando de cámara
    local v = pcm.CameraCachePrivate.POV
    local r = v.Rotation
    local rot = { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll }
    saved = { pc = pc, p = p, rig = pcm.ViewTarget.Target, pcm = pcm, tool = tool, at = vec(v.Location), rot = rot, max = tool.MaxDistance, small = tool.SmallItemMaxDistance, widget = tool.MaxInteractionWidgetDistance, group = tool.PrimaryComponentTick.TickGroup }
    tool.PrimaryComponentTick.TickGroup = 0 -- el cursor se calcula al final del fotograma: se adelanta a antes del aviso tardío
    local to = G.mapRot(p.frame, p.other.frame, rot)
    v.Location.X, v.Location.Y, v.Location.Z = from.X, from.Y, from.Z
    v.Rotation.Pitch, v.Rotation.Yaw, v.Rotation.Roll = to.Pitch, to.Yaw, to.Roll
    -- Con un destino pendiente el juego usa esa cámara y no la del brazo; es la misma, así que no cambia de plano.
    pcm.PendingViewTarget.Target = pcm.ViewTarget.Target
    local cable = pc.GrabbedCable
    if ok(cable) then -- también mira el cursor al final del fotograma
        saved.cable, saved.cableGroup = cable, cable.PrimaryActorTick.TickGroup
        cable.PrimaryActorTick.TickGroup = 0
        beyond.wake(cable)
    end
    local far = G.dist(loc(pc.Pawn), hit) + MARGIN
    tool.MaxDistance, tool.SmallItemMaxDistance, tool.MaxInteractionWidgetDistance = far, far, far
    return true
end

-- El sentido al andar sale de la misma cámara: con ella al otro lado los controles se tuercen.
local function walking(pc)
    local m, v = pc.CachedMoveDirection, pc.Pawn:GetVelocity()
    return m and m.X and G.len(vec(m)) > 0.01 or v and v.X and G.len(vec(v)) > 20
end

-- Un cable que nace al otro lado se maneja allí; los que nacen en este los lleva cables.lua.
local function cableHere(pc, p)
    local cable = pc.GrabbedCable
    if not ok(cable) then return false end
    local from = cable.SourceSlot.Component
    if not ok(from) then return true end
    local at = loc(from:GetOwner())
    return G.dist(at, p.frame.O) < G.dist(at, p.other.frame.O)
end

-- Portal por el que pasa el cursor, si al otro lado hay algo al alcance.
local function aim(pc, tool)
    local pawn = pc.Pawn
    local eye, ray = C.ray(pc)
    if not eye then return end
    local item = pawn.HeldItem
    local reach = ok(item) and item.ToolMoveTier == 0 and tool.SmallItemMaxDistance or tool.MaxDistance
    for _, p in ipairs(S.portals) do
        local cut, from, dir
        if p.ready and not p.loose and not p.other.loose then cut, from, dir = C.through(p, eye, ray) end
        if cut then
            local left = reach - G.dist(loc(pawn), cut)
            local ignore = { p.arch, p.back, p.quad, pawn }
            if ok(item) then ignore[#ignore + 1] = item end
            if cableHere(pc, p) then return because("cable en la mano") end
            if left <= 0 then return because("portal fuera de alcance") end
            if C.trace(p.arch, eye, cut, ignore) then return because("hay algo delante del portal") end
            local hit = C.hit(p.other, from, dir, left)
            if not hit then return because("nada al alcance al otro lado") end
            return p, from, hit
        end
    end
end

-- ¿Ha seguido el juego el rayo? Solo se sabe en la partida: queda apuntado la primera vez.
local function verify(pc)
    if not check then return end
    local h = pc.CurrentCursorHit
    local right = h and h.ImpactPoint and h.ImpactPoint.X and G.dist(vec(h.ImpactPoint), check) < 1000
    check = nil
    if right then good = good + 1 else bad = bad + 1 end
    if right and good == 1 then log("cursor: el juego ya señala al otro lado del portal") end
    if not right and bad == 60 and good == 0 then log("cursor: el juego no sigue el rayo al otro lado") end
end

function C.drop() restore(false); beyond.drop(); check, S.through = nil, nil end

-- Montarse en algo del otro lado es cruzar: la mirada y el planeta van con el jugador.
local function boarded(pc, seated)
    local p = lastP
    if not seated or not p then return end
    if os.clock() - lastAt > 2 or not ok(p.arch) or not ok(p.other.arch) then lastP = nil; return end
    local at = loc(pc.Pawn)
    if G.dist(at, p.other.frame.O) > G.dist(at, p.frame.O) then return end -- el asiento aún no lo ha llevado
    lastP = nil
    crossing.turnPlayer(pc, p, p.other)
    log("cursor: el jugador se monta al otro lado")
end

-- Lo último del bucle: a partir de aquí la cámara del juego puede no ser la que se ve.
function C.tick(pc)
    restore(false)
    try("comprobar cursor", verify, pc)
    local was, ready = S.through, fired
    S.through, fired = nil, false
    local pawn = pc.Pawn
    try("montarse", boarded, pc, ok(pawn:GetAttachParentActor()))
    local tool = S.cfg.cursor ~= false and not S.join and not ok(pawn:GetAttachParentActor()) and pc:GetComponentByClass(static("/Script/Astro.MultiTool"))
    local stop = not ok(tool) and "sin multiherramienta" or ok(pc.ToolActiveItem) and "herramienta en la mano" or walking(pc) and "andando"
    if stop then because(stop) else
        local p, from, hit = aim(pc, tool)
        if p then
            because(ready and "pasa al otro lado" or "esperando el aviso tardío")
            late.run(pc:GetWorld(), function() fired = true; restore(true) end)
            if ready and shift(pc, tool, p, from, hit) then
                S.through, check = p, hit
                lastP, lastAt = p, os.clock()
                crossing.bring(pawn.HeldItem, p, p.other, hit)
            end
        end
    end
    try("cartel", beyond.tooltip, pc, tool, S.through)
    beyond.tick()
    if was and was ~= S.through and ok(was.arch) and ok(was.other.arch) then crossing.bring(pawn.HeldItem, was.other, was, loc(pawn)) end
end

return C
