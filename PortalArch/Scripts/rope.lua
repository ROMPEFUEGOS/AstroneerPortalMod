-- Dibuja un cable que cuelga entre dos puntos a los dos lados de un portal, con la malla que se le diga.
local C = require("curves")
local G = require("geom")
local S = require("state")
local E = require("engine")
local static, spawn = E.static, E.spawn
local R = {}
local FLAT = { up = G.v(0, 0, 1), r0 = 0, r1 = 0 }

-- Curva del cable en el espacio de p, desde s (delante de p) hasta e (delante del otro portal), los
-- dos en coordenadas del mundo. nil si no pasa por el hueco.
function R.curve(p, s, e, slack)
    local f = p.frame
    s, e = G.toLocal(f, s), G.toLocal(f, G.mapPoint(p.other.frame, f, e))
    local d, sag = G.sub(e, s), G.v(0, 0, slack * G.dist(s, e))
    local w = { s = s, st = G.sub(d, sag), e = e, et = G.add(d, sag) }
    local front = G.cut(w)
    if front and G.inWindow(front.t0 == 0 and front.e or front.s, f.S, S.win) then return w end
end

function R.moved(a, b) return G.dist(a.s, b.s) > 2 or G.dist(a.e, b.e) > 2 end

-- Una malla puede llevar varios materiales: en el cable eléctrico, la energía va en el segundo.
function R.copy(c, from)
    for i = 0, from:GetNumMaterials() - 1 do
        local want, have = from:GetMaterial(i), c:GetMaterial(i)
        if E.ok(want) and not (E.ok(have) and have:GetAddress() == want:GetAddress()) then c:SetMaterial(i, want) end
    end
end

function R.dress(r, from)
    for _, c in ipairs(r.comps) do if E.ok(c) then R.copy(c, from) end end
end

-- «style»: mesh, mat o from (malla de la que copiarlos), axis, scale {X, Y} y unit (largo de cada trozo; nil = uno solo por lado).
function R.draw(world, p, w, style)
    local out = { pieces = {}, comps = {}, w = w }
    for i, h in ipairs(C.halves(p, w, FLAT) or {}) do
        local a = spawn(world, "/Script/Engine.StaticMeshActor", h.s, { Pitch = 0, Yaw = 0, Roll = 0 })
        a:SetMobility(2)
        out.pieces[i] = a
        local n = style.unit and math.max(1, math.min(14, math.floor(G.dist(h.s, h.e) / style.unit + 0.5))) or 1
        for k = 1, n do
            local q = G.piece(h, (k - 1) / n, k / n)
            q.up, q.r0, q.r1 = h.up, 0, 0
            out.comps[#out.comps + 1] = C.mesh(a, q, style.axis, function(c)
                c:SetStaticMesh(style.mesh)
                if style.from then R.copy(c, style.from) else for m = 0, math.max(1, c:GetNumMaterials() or 1) - 1 do c:SetMaterial(m, style.mat) end end
                c:SetStartScale(style.scale, false)
                c:SetEndScale(style.scale, false)
            end)
        end
    end
    return out
end

-- El juego cambia el material según haya corriente u oxígeno: se copia el que tenga ahora.
function R.paint(r, mat)
    if not E.ok(mat) or (E.ok(r.mat) and r.mat:GetAddress() == mat:GetAddress()) then return end
    r.mat = mat
    for _, c in ipairs(r.comps) do if E.ok(c) then c:SetMaterial(0, mat) end end
end

R.HOSE_AXIS = 1 -- HardwareTether va a lo largo de Y y mide 2 m
function R.hose(g, mat) return { mesh = g.SegmentMesh, mat = mat, axis = R.HOSE_AXIS, unit = 200 * g.SegmentScale, scale = { X = g.SegmentScale, Y = g.SegmentScale } } end

-- Ajustes y materiales de los anclajes; de aquí sale también el material de las guías.
function R.globals()
    local g = static("/Game/Globals/TetherGlobals.TetherGlobals")
    return E.ok(g) and g or nil
end

return R
