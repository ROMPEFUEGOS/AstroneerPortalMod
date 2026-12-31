-- Guía de colocación, como la del juego, que solo mira postes cercanos: con un poste en la mano enseña
-- por dónde pasaría la unión a través del portal, con su material y sus colores. Al soltarlo, une.
local K = require("kinds")
local census = require("census")
local C = require("curves")
local paths = require("paths")
local joiner = require("joiner")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, log, loc = E.ok, E.log, E.loc
local M = {}

local tried = {} -- por pareja y posición: un intento por colocación; -1 = no insistir
local shown      -- guía a la vista

function M.hide()
    if not shown then return end
    E.destroy(shown.pieces)
    shown = nil
end

local TINT = { bad = "ConnectionIndicatorColorsInvalid", ok = "ConnectionIndicatorColors", good = "ConnectionIndicatorColorsOptimal" }
local function rgba(c) return { R = c.R, G = c.G, B = c.B, A = c.A } end

local function moved(old, new)
    for i, w in ipairs(new) do
        for _, k in ipairs({ "s", "st", "e", "et" }) do if G.dist(old[i][k], w[k]) > 1 then return true end end
    end
    return false
end

local function show(world, kind, net, p, pick)
    local two = C.halves(p, pick.curve, pick.twist)
    if not two then M.hide(); return end
    if shown and (shown.p ~= p or shown.kind ~= kind or not ok(shown.pieces[1]) or not ok(shown.pieces[2])) then M.hide() end
    if not shown then
        shown = { p = p, kind = kind, pieces = {}, comps = {}, mats = {} }
        for i, w in ipairs(two) do
            shown.pieces[i], shown.comps[i] = C.piece(world, w, 0, function(c)
                c:SetStaticMesh(net[kind.mesh])
                shown.mats[i] = c:CreateDynamicMaterialInstance(0, net.ConnectionIndicatorMaterial, FName("None"))
                for k = 1, c:GetNumMaterials() - 1 do c:SetMaterial(k, shown.mats[i]) end
            end)
        end
        log("guía de %s: %s, %.0f cm", kind.name, pick.state, pick.dist)
    elseif moved(shown.two, two) then
        for i, w in ipairs(two) do C.lay(shown.comps[i], w) end
    end
    shown.two = two
    if shown.state ~= pick.state then
        shown.state = pick.state
        local colors = net[TINT[pick.state]]
        for _, m in ipairs(shown.mats) do
            m:SetVectorParameterValue(FName("HologramColorFill"), rgba(colors.FillColor))
            m:SetVectorParameterValue(FName("HologramColorRim"), rgba(colors.RimColor))
        end
    end
end

local function placeKey(kind, a, b)
    local out = {}
    for i, o in ipairs({ a, b }) do
        local x = loc(o)
        out[i] = string.format("%s %.0f %.0f %.0f", o:GetAddress(), x.X / 10, x.Y / 10, x.Z / 10)
    end
    table.sort(out)
    return kind.id .. " " .. table.concat(out, " ")
end

local function anyHeld(posts)
    for _, x in ipairs(posts) do if joiner.HELD[x.state] then return true end end
    return false
end

-- Devuelve la guía que toca enseñar para este tipo de camino, y si ya es hora de unir.
local function look(kind, net, now)
    local best
    local conns -- las uniones de la red, solo si hacen falta
    local function live() conns = conns or K.connections(kind, net); return conns end
    for _, p in ipairs(S.portals) do
        if p.side == "a" and (p.ready or p.other.ready) and not p.loose and not p.other.loose then
            if paths.savedOf(p, kind) or paths.savedOf(p.other, kind) then
                -- Una unión puesta cuenta como intento: si alguien la quita, no se vuelve a poner sola.
                for _, r in ipairs(S.paths) do
                    for _, c in ipairs(live()) do if r.kind == kind and c.id == r.id then tried[placeKey(kind, c.one, c.two)] = -1 end end
                end
            else
                local pick = joiner.pairOf(kind, net, p, S.posts[kind.id], live)
                if pick and pick.held then best = { kind = kind, net = net, p = p, pick = pick, held = true }
                elseif pick and pick.state ~= "bad" and S.cfg.autoRails ~= false then
                    local key = placeKey(kind, pick.a.actor, pick.b.actor)
                    tried[key] = tried[key] or now
                    if tried[key] >= 0 then
                        best = best or { kind = kind, net = net, p = p, pick = pick }
                        if now - tried[key] > ((p.lod or p.other.lod) and 0.8 or 3) then
                            tried[key] = -1
                            return { kind = kind, net = net, p = p, pick = pick }, true
                        end
                    end
                end
            end
        end
    end
    return best
end

function M.tick(pc)
    if S.join then -- la guía se queda puesta hasta que aparece la unión de verdad
        if shown and paths.savedOf(shown.p, shown.kind) or shown and paths.savedOf(shown.p.other, shown.kind) then M.hide() end
        return
    end
    local now, close = os.clock(), false
    for _, p in ipairs(S.portals) do close = close or p.ready end
    if not close then M.hide(); return end
    -- Con un poste en la mano la guía lo sigue de cerca; sin él basta con mirar de vez en cuando.
    if now < S.nextGuide then return end
    for _, kind in ipairs(K.list) do S.posts[kind.id] = census.near(kind.post, joiner.readPost, joiner.REACH, now) end
    local held = false
    for _, kind in ipairs(K.list) do held = held or anyHeld(S.posts[kind.id]) end
    S.nextGuide = now + (held and 0.03 or 0.2)
    local best
    for _, kind in ipairs(K.list) do
        local net = #S.posts[kind.id] > 0 and K.networkOf(kind)
        if net then
            local x, go = look(kind, net, now)
            if go then
                show(pc:GetWorld(), kind, net, x.p, x.pick)
                if joiner.unite(pc, kind, x.p, x.pick) == "ocupado" then tried[placeKey(kind, x.pick.a.actor, x.pick.b.actor)] = now + 5 end
                return
            end
            if x and (not best or x.held and not best.held) then best = x end
        end
    end
    if best then show(pc:GetWorld(), best.kind, best.net, best.p, best.pick) else M.hide() end
end

return M
