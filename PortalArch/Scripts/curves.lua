-- Curvas que atraviesan un portal: se guardan enteras en el espacio de un lado («near») y se dibujan
-- partidas por el plano, cada trozo en su sitio.
local G = require("geom")
local S = require("state")
local E = require("engine")
local vec, static, spawn = E.vec, E.static, E.spawn
local C = {}
local APRON = 800 -- cuánto suelo invisible sigue tras el plano, para las ruedas que ya han pasado

function C.read(sp)
    return { s = vec(sp:GetStartPosition()), st = vec(sp:GetStartTangent()), e = vec(sp:GetEndPosition()), et = vec(sp:GetEndTangent()) }
end

-- Tramo [t0, t1] en coordenadas del mundo; «far»: en el lado del otro portal.
local function section(near, curve, twist, t0, t1, far)
    local f, g = near.frame, near.other.frame
    local w = G.mapRail(G.piece(curve, t0, t1), function(v) return G.fromLocal(f, v) end, function(v) return G.dirFromLocal(f, v) end)
    local up = G.dirFromLocal(f, twist.up)
    if far then
        w = G.mapRail(w, function(v) return G.mapPoint(f, g, v) end, function(v) return G.mapDir(f, g, v) end)
        up = G.mapDir(f, g, up)
    end
    w.up, w.r0, w.r1 = up, twist.r0 + (twist.r1 - twist.r0) * t0, twist.r0 + (twist.r1 - twist.r0) * t1
    return w
end

-- Los dos trozos visibles, o nil si la curva no cruza el plano.
function C.halves(near, curve, twist)
    local front, behind = G.cut(curve)
    if not front then return end
    return { section(near, curve, twist, front.t0, front.t1, false), section(near, curve, twist, behind.t0, behind.t1, true) }
end

-- Lo que seguiría al otro lado del plano en cada espacio.
function C.aprons(near, curve, twist)
    local front, behind = G.cut(curve)
    if not front then return end
    local out = {}
    for i, q in ipairs({ front, behind }) do
        local first = q.t0 == 0
        local at = first and q.t1 or q.t0
        local _, d = G.curve(curve, at)
        local dt = APRON / math.max(G.len(d), 1)
        local t0, t1 = at, math.min(1, at + dt)
        if not first then t0, t1 = math.max(0, at - dt), at end
        out[i] = section(near, curve, twist, t0, t1, i == 2)
    end
    return out
end

-- La curva entera, en el espacio de «near» o en el del otro portal.
function C.whole(near, curve, twist, far) return section(near, curve, twist, 0, 1, far) end

function C.bend(c, w, from)
    c:SetSplineUpDir(w.up, false)
    c:SetStartRoll(w.r0, false)
    c:SetEndRoll(w.r1, false)
    c:SetStartAndEnd(G.sub(w.s, from), w.st, G.sub(w.e, from), w.et, true)
end

local FLAT, ZERO = { Pitch = 0, Yaw = 0, Roll = 0 }, G.v(0, 0, 0)
function C.lay(c, w)
    c:K2_SetWorldLocationAndRotation(w.s, FLAT, false, {}, true)
    C.bend(c, w, w.s)
end

-- Una malla curvada. «look» le pone la malla, los materiales y, si hace falta, la colisión.
function C.mesh(a, w, axis, look)
    local c = a:AddComponentByClass(static("/Script/Engine.SplineMeshComponent"), false, {
        Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = ZERO, Scale3D = G.v(1, 1, 1),
    }, false)
    c:SetMobility(2)
    c:SetCollisionEnabled(0)
    look(c)
    c:SetForwardAxis(axis, false)
    C.lay(c, w)
    c:SetRelativeScale3D(G.v(1, 1, 1))
    c:SetHiddenInGame(false, true)
    c:SetVisibility(true, true)
    return c
end

function C.piece(world, w, axis, look)
    local a = spawn(world, "/Script/Engine.StaticMeshActor", w.s, FLAT)
    a:SetMobility(2)
    return a, C.mesh(a, w, axis, look)
end

return C
