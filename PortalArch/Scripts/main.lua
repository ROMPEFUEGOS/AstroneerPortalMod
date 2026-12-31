-- PortalArch: une dos Portal XL como un portal de una sola entrada.
-- Probado contra: ASTRONEER 1.47.12.0 (UE 4.27) con UE4SS v4.0.0. Un jugador o anfitrión.
-- Aquí solo están el bucle y las teclas; el mapa de módulos está en README.md.
local G = require("geom")
local S = require("state")
local E = require("engine")
local K = require("kinds")
local channel = require("channel")
local portal = require("portal")
local crossing = require("crossing")
local paths = require("paths")
local trains = require("trains")
local joiner = require("joiner")
local guide = require("guide")
local tethers = require("tethers")
local cables = require("cables")
local arms = require("arms")
local repeaters = require("repeaters")
local loose = require("loose")
local cursor = require("cursor")
local late = require("late")
local panel = require("panel")
local view = require("view")
local scan = require("scan")
local diagnose = require("diagnose")
local dev = require("dev")
local ok, try, log, vec, loc, toast = E.ok, E.try, E.log, E.vec, E.loc, E.toast
local cfg = S.cfg
local REACH = 2500 -- distancia a la que las teclas encuentran un portal

---------------------------------------------------------------- bucle

-- El controlador del jugador; si cambia, es otra partida y se empieza de cero.
local function player()
    if ok(S.pc) then return S.pc end
    if os.clock() < S.nextScan then return nil end
    S.newWorld()
    S.nextScan = os.clock() + 1
    S.pc = E.controller()
    return S.pc
end

-- Prepara el terreno del otro lado de los portales cercanos.
local function wake(me)
    for _, p in ipairs(S.portals) do
        local close = G.dist(p.frame.O, me) < cfg.viewDistance
        if close then portal.anchor(p.other, true)
        elseif G.dist(p.other.frame.O, me) > cfg.viewDistance * 1.5 then portal.anchor(p.other, false) end
        p.ready = close and portal.groundReady(p.other)
        p.open = false
    end
end

local function tick()
    E.runLater()
    late.begin()
    trains.back()
    if S.join and not try("unir", function() S.join(); return true end) and S.abort then try("cortar unión", S.abort) end
    local pc = player()
    if not pc or not ok(pc.Pawn) then return end
    if os.clock() >= S.nextScan then
        scan.scan(pc:GetWorld())
        S.pc, S.nextScan = pc, os.clock() + 2
    end
    try("pruebas", dev.tick, pc)
    if #S.portals == 0 then return end
    for _, p in ipairs(S.portals) do
        if not ok(p.arch) then S.nextScan = 0; return end
        try("seguir", portal.follow, p)
    end
    wake(loc(pc.Pawn))
    try("sueltos", loose.tick)
    try("cruce", crossing.tick, pc)
    try("caminos", paths.tick, pc)
    try("guía", guide.tick, pc)
    try("anclajes", tethers.tick, pc)
    try("cables", cables.tick, pc)
    try("brazos", arms.tick)
    try("repetidores", repeaters.tick, pc)
    for _, p in ipairs(S.portals) do portal.solid(p, not p.open and not p.loose and not S.join) end
    try("vista", view.tick, pc, vec(pc.PlayerCameraManager:GetCameraLocation()))
    try("cursor", cursor.tick, pc)
    try("a bordo", trains.escort, pc)
end

---------------------------------------------------------------- teclas

local function nearest(pc)
    if not ok(pc) or not ok(pc.Pawn) then return nil end
    local me, best, bd = loc(pc.Pawn), nil, REACH
    for _, x in ipairs(S.arches) do
        local d = ok(x.actor) and G.dist(loc(x.actor), me)
        if d and d < bd then best, bd = x.actor, d end
    end
    return best
end

-- Lo mismo que las flechas del panel, desde el teclado.
local function onChannel(step)
    local pc = E.controller()
    local arch = nearest(pc)
    if not arch then toast(pc, "Acércate a un portal"); return end
    local n = panel.cycle(arch, step)
    if not n then return end
    toast(pc, n == 0 and "Portal sin canal" or string.format("Canal %02d: %s", n, (channel.status(arch, n))))
end

-- Lo mismo que el botón grande del panel.
local function onLock()
    local pc = E.controller()
    local arch = nearest(pc)
    local e = arch and S.decor[arch:GetAddress()]
    toast(pc, e and try("fijar", panel.toggleLock, e) or "Acércate a un portal")
end

-- Fuerza la unión de lo que haya preparado en el portal más cercano.
local function onJoin()
    local pc = E.controller()
    if not ok(pc) or not ok(pc.Pawn) then return end
    if cables.force(pc) then return end
    local me, p = loc(pc.Pawn), nil
    for _, x in ipairs(S.portals) do if not p or G.dist(x.frame.O, me) < G.dist(p.frame.O, me) then p = x end end
    if not p then toast(pc, "No hay ningún portal enlazado"); return end
    for _, kind in ipairs(K.list) do
        local net = K.networkOf(kind)
        local pick = net and not paths.savedOf(p, kind) and joiner.pairOf(kind, net, p, joiner.readAll(kind), K.connections(kind, net))
        if pick then joiner.unite(pc, kind, p, pick); return end
    end
    toast(pc, "Falta un poste libre delante de cada portal")
end

local function bind(key, fn)
    if Key[key] then RegisterKeyBind(Key[key], function() ExecuteInGameThread(function() try("tecla " .. key, fn) end) end)
    else log("ERROR tecla desconocida: %s", tostring(key)) end
end
bind(cfg.linkKey, function() onChannel(1) end)
bind(cfg.unlinkKey, function() onChannel(-1) end)
bind(cfg.dumpKey, diagnose)
bind(cfg.modeKey or "F10", function() toast(E.controller(), view.nextMode()) end)
bind(cfg.railKey or "F6", onJoin)
bind(cfg.lockKey or "F5", onLock)

LoopInGameThreadAfterFrames(1, function() try("bucle", tick) end)
if ModRef and ModRef.OnUnload then
    ModRef:OnUnload(function()
        scan.teardown()
        for _, e in pairs(S.decor) do panel.drop(e) end
    end)
end
log("cargado; %d enlace(s) guardados", #S.links)
