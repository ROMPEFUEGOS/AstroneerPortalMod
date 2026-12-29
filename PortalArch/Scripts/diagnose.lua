-- F9: datos que solo se pueden saber con la partida abierta, escritos en PortalArch.log.
local K = require("kinds")
local planet = require("planet")
local view = require("view")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, vec, loc, planets, all, name = E.ok, E.try, E.log, E.vec, E.loc, E.planets, E.all, E.name

local function planetsReport()
    for _, p in ipairs(S.portals) do
        local b = planets():GetPlanet(p.arch, false)
        if ok(b) then
            local v, f = b.PlanetaryVoxelVolume, b.FogMesh
            local n, visible, only = 0, 0, 0
            for _, c in ipairs(planet.parts(v, {})) do
                n = n + 1
                if c:IsVisible() then visible = visible + 1 end
                if c.bVisibleInSceneCaptureOnly then only = only + 1 end
            end
            local c, q = vec(b:GetCenter()), vec(f:K2_GetComponentLocation())
            log("planeta %s local=%s terreno visible=%s trozos=%d visibles=%d solo cámara=%d centro=(%.0f %.0f %.0f) cielo=(%.0f %.0f %.0f)",
                name(b), tostring(b.IsLocallyVisible), tostring(v:IsVisible()), n, visible, only, c.X, c.Y, c.Z, q.X, q.Y, q.Z)
        end
    end
end

local function portalsReport()
    for _, x in ipairs(S.arches) do log("arco %s canal=%d planeta=%s", name(x.actor), x.channel, x.spot.planet) end
    for _, p in ipairs(S.portals) do
        local o = p.frame.O
        log("portal %s frente=%d escala=%.3f pos=(%.0f %.0f %.0f) listo=%s abierto=%s fijado=%s",
            name(p.arch), p.front, p.frame.S, o.X, o.Y, o.Z, tostring(p.ready), tostring(p.open), tostring(p.anchored))
    end
end

local function pathsReport(kind)
    local net = K.networkOf(kind)
    if not net then return end
    local lim = K.limits(kind, net)
    log("red %s: mínimo=%.0f máximo=%.0f ángulo=%.0f", name(net), lim.min, lim.max, lim.angle)
    for _, c in ipairs(K.connections(kind, net)) do
        log("  %s %d guía=%s %s/%s -> %s/%s", kind.name, c.id, tostring(c.guide), name(c.one), c.from.SlotName:ToString(), name(c.two), c.to.SlotName:ToString())
        local sp = K.nativeOf(kind, net, c.id)
        if sp then
            local s, e = sp:GetStartPosition(), sp:GetEndPosition()
            log("    malla (%.0f %.0f %.0f)->(%.0f %.0f %.0f)", s.X, s.Y, s.Z, e.X, e.Y, e.Z)
        end
    end
    for _, c in ipairs(kind.cars and all(kind.cars) or {}) do
        local d, o = c.ReplicatedMovementData, loc(c)
        log("  vagón %s vía=%d dist=%.0f estado=%s pos=(%.0f %.0f %.0f)", name(c), d.CurrentRailConnectionID,
            d.DistanceFromTargetPost, tostring(d.movementState), o.X, o.Y, o.Z)
    end
end

local function ownReport()
    for _, r in ipairs(S.paths) do log("propia: %s %d espacio=%s trozos=%d", r.kind.name, r.id, r.space.side, #r.pieces) end
    for _, t in ipairs(S.tethers) do log("propio: cable de anclaje, trozos=%d, malla del juego oculta=%s", #t.comps, tostring(ok(t.native) and not t.native:IsVisible())) end
    for _, t in ipairs(S.cables) do log("propio: cable %s, trozos=%d", t.wire and "de automatización" or "eléctrico", #t.comps) end
    for _, e in pairs(S.arms) do
        for _, z in ipairs(e.zones) do log("brazo %s: zona de %s %s", E.name(e.crane), z.what, z.on and "al otro lado" or "en su sitio") end
    end
    log("%d fotogramas con aviso tardío", require("late").count)
    log("cursor al otro lado del portal: %s", require("cursor").report())
    for key, n in pairs(E.errors) do log("error repetido %d veces: %s", n, key) end
end

return function()
    log("===== diagnóstico =====")
    try("informe de planetas", planetsReport)
    try("informe de portales", portalsReport)
    try("informe de la vista", view.dump)
    for _, kind in ipairs(K.list) do try("informe de " .. kind.id, pathsReport, kind) end
    try("informe propio", ownReport)
    log("===== fin =====")
end
