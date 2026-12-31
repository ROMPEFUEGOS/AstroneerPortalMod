-- Cada par de segundos: qué arcos hay, quién va con quién, y crear o quitar lo que haga falta.
local L = require("links")
local channel = require("channel")
local portal = require("portal")
local planet = require("planet")
local census = require("census")
local paths = require("paths")
local tethers = require("tethers")
local cables = require("cables")
local arms = require("arms")
local repeaters = require("repeaters")
local guide = require("guide")
local joiner = require("joiner")
local panel = require("panel")
local crossing = require("crossing")
local cursor = require("cursor")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, static, all = E.ok, E.try, E.log, E.static, E.all
local ARCH = "PortalArch_C"
local M = {}

-- Piezas que dejó una carga anterior del mod (Ctrl+R no siempre avisa antes de recargar).
local cleaned = false
local function cleanup()
    cleaned = true
    local n = 0
    for _, a in ipairs(all("StaticMeshActor")) do
        try("limpiar", function()
            local c = a.StaticMeshComponent
            local mesh, ours = c.StaticMesh, false
            if ok(mesh) then
                local m = c:GetMaterial(0)
                ours = mesh:GetFullName():find("/Engine/BasicShapes/", 1, true) and ok(m) and m:GetFullName():find("^MaterialInstanceDynamic")
                    and (m.Parent:GetFullName():find("Widget3DPassThrough", 1, true) or m.Parent:GetFullName():find("BasicShapeMaterial", 1, true))
            else
                ours = ok(a:GetComponentByClass(static("/Script/Engine.SplineMeshComponent")))
            end
            if ours then a:K2_DestroyActor(); n = n + 1 end
        end)
    end
    for _, a in ipairs(all("TextRenderActor")) do
        try("limpiar rotulo", function()
            local up = a:GetAttachParentActor()
            if ok(up) and up:GetClass():GetFName():ToString() == ARCH then a:K2_DestroyActor(); n = n + 1 end
        end)
    end
    if n > 0 then log("retiradas %d piezas de una carga anterior", n) end
end

function M.teardown()
    if S.abort then try("cortar unión", S.abort) end
    planet.dim()
    guide.hide()
    tethers.drop()
    census.drop()
    cables.drop()
    arms.drop()
    repeaters.drop()
    cursor.drop()
    paths.drop()
    for _, p in ipairs(S.portals) do
        if ok(p.arch) then
            try("tint", portal.tint, p, false)
            portal.anchor(p, false)
        end
    end
    E.destroyAll()
    S.reset()
end

-- El catálogo y la impresora crean arcos de muestra, sin panel: no son portales.
local function placed(arch, panel)
    local scale, state, up = arch:GetActorScale3D().X, arch:GetMotionState(), arch:GetAttachParentActor()
    local holder = ok(up) and up:GetClass():GetFName():ToString() or "-"
    local yes = ok(panel) and scale > 0.9 and state ~= 4 and not holder:match("Catalog")
    local id = arch:GetAddress()
    if S.samples[id] ~= yes then
        S.samples[id] = yes
        log("%s %s: escala %.2f, estado %s, sujeto a %s", yes and "arco" or "muestra", arch:GetFName():ToString(), scale, tostring(state), holder)
    end
    return yes
end

function M.scan(world)
    if not cleaned then cleanup() end
    local arches, panels = {}, {}
    for _, c in ipairs(all("GenericSelectorControlPanel_C")) do
        local up = try("dueño del panel", function() return c:GetParentActor() end)
        if ok(up) then panels[up:GetAddress()] = c end
    end
    for _, a in ipairs(all(ARCH)) do
        local panel = panels[a:GetAddress()]
        local spot = try("muestra", placed, a, panel) and try("spot", channel.spotOf, a)
        if spot then arches[#arches + 1] = { actor = a, spot = spot, panel = panel } end
    end
    S.arches = arches
    local early = os.clock() - S.born < 30
    if early then try("reparar postes", joiner.repair) end

    -- Un arco que se mueve sigue siendo el mismo portal.
    for _, p in ipairs(S.portals) do
        local spot = ok(p.arch) and try("spot", channel.spotOf, p.arch)
        if spot and not p.loose and not L.near(spot, p.link[p.side], 20) then
            spot.front = p.front
            p.link[p.side] = spot
            S.saveLinks()
            log("el arco %s se ha movido; enlace actualizado", p.side)
            -- Las vías dibujadas dependen de dónde estaba: se rehacen si aún encajan.
            paths.drop(p)
            S.failed = {}
        end
    end

    for _, x in ipairs(arches) do
        x.channel = try("canal", channel.get, x.actor) or 0
        local was = S.known[x.actor:GetAddress()]
        if was and x.channel > 0 and not L.near(was, x.spot, 20) then channel.set(x.actor, x.channel, was) end
        -- Solo al entrar en la partida: un arco nuevo puesto donde hubo otro empieza sin canal.
        if x.channel == 0 and not was and early then
            local _, c = channel.copyOf(x.spot)
            if c and #channel.others(x.actor, c.channel) < 2 then
                x.channel = c.channel
                channel.set(x.actor, c.channel)
                log("canal %d recuperado de la copia: el juego no lo había guardado", c.channel)
            end
        end
        if not S.known[x.actor:GetAddress()] then log("arco %s canal %d", x.actor:GetFName():ToString(), x.channel) end
        S.known[x.actor:GetAddress()] = x.spot
    end
    -- Dos portales con el mismo canal forman pareja; el panel no deja que entre un tercero.
    local want, groups = {}, {}
    for _, x in ipairs(arches) do
        if x.channel > 0 then
            groups[x.channel] = groups[x.channel] or {}
            table.insert(groups[x.channel], x)
        end
    end
    for n, g in pairs(groups) do
        if #g >= 2 then
            -- Si por lo que sea hay más de dos, manda la pareja que ya existía.
            local a, b, k = g[1], g[2], nil
            for _, l in ipairs(S.links) do
                local x, y
                for _, o in ipairs(g) do
                    if L.near(l.a, o.spot, S.SPOT_TOL) then x = o elseif L.near(l.b, o.spot, S.SPOT_TOL) then y = o end
                end
                if x and y then a, b, k = x, y, l end
            end
            if not k then
                L.link(S.links, a.spot, b.spot, S.SPOT_TOL)
                k = S.links[#S.links]
                S.saveLinks()
            end
            k.a.front, k.b.front = 1, 1
            want[n] = { a.actor, b.actor, k }
        end
    end
    -- Rehacer solo si cambia el conjunto de parejas presentes.
    local sig = {}
    for i, w in pairs(want) do sig[#sig + 1] = string.format("%s%d|%s%d", w[1]:GetAddress(), w[3].a.front, w[2]:GetAddress(), w[3].b.front) end
    table.sort(sig); sig = table.concat(sig, ";")
    if sig ~= S.sig then
        local keep, pc = S.arches, S.pc
        M.teardown()
        S.arches, S.sig, S.pc = keep, sig, pc
        for _, w in pairs(want) do
            try("build", function()
                local a, b = portal.build(world, w[1], w[3].a.front), portal.build(world, w[2], w[3].b.front)
                a.other, b.other = b, a
                a.link, a.side, b.link, b.side = w[3], "a", w[3], "b"
                S.portals[#S.portals + 1] = a
                S.portals[#S.portals + 1] = b
            end)
        end
        log("%d arcos, %d portales activos", #arches, #S.portals)
    end
    try("caminos", paths.sync, world)
    try("rótulos", panel.sync, world)
    try("vehículos", crossing.findMovers)
end

return M
