-- lua tests/run.lua  (desde la carpeta del proyecto)
package.path = "PortalArch/Scripts/?.lua;" .. package.path
local G, L = require("geom"), require("links")
local win = dofile("PortalArch/config.lua").window
math.randomseed(7)
local n = 0
local function eq(a, b, tol, what) n = n + 1; if math.abs(a - b) > (tol or 1e-6) then error(what .. ": " .. a .. " ~= " .. b, 2) end end
local function veq(a, b, tol, what) eq(a.X, b.X, tol, what); eq(a.Y, b.Y, tol, what); eq(a.Z, b.Z, tol, what) end
local function yes(c, what) n = n + 1; if not c then error(what, 2) end end
local function r(a, b) return a + (b - a) * math.random() end
local function rrot() return { Pitch = r(-85, 85), Yaw = r(-180, 180), Roll = r(-180, 180) } end
local function rframe()
    local x, y, z = G.axes(rrot())
    return G.frame(G.v(r(-1e5, 1e5), r(-1e5, 1e5), r(-1e5, 1e5)), x, y, z, math.random() < .5 and 1 or -1, 1)
end

for _ = 1, 500 do
    local rot = rrot()
    local x, y, z = G.axes(rot)
    local x2, y2, z2 = G.axes(G.rotator(x, y, z))
    veq(x, x2, 1e-6, "rotX"); veq(y, y2, 1e-6, "rotY"); veq(z, z2, 1e-6, "rotZ")

    local a, b = rframe(), rframe()
    local p = G.v(r(-1e5, 1e5), r(-1e5, 1e5), r(-1e5, 1e5))
    veq(G.mapPoint(b, a, G.mapPoint(a, b, p)), p, 1e-4, "ida y vuelta")
    veq(G.mapDir(a, b, G.mul(a.F, -1)), b.F, 1e-9, "entrar = salir de frente")
    veq(G.mapDir(a, b, a.U), b.U, 1e-9, "arriba sigue arriba")

    -- Lámina: Z hacia el jugador, U a su derecha, V hacia abajo.
    local qx, qy, qz = G.axes(G.quadRot(a))
    veq(qz, a.F, 1e-6, "normal"); veq(qy, G.mul(a.U, -1), 1e-6, "V"); veq(qx, G.mul(a.R, -1), 1e-6, "U")

    -- Un punto del otro lado debe caer en la textura donde la recta ojo->punto corta la lámina.
    local eye = G.fromLocal(a, G.v(r(50, 5000), r(-1500, 1500), r(0, 1500)))
    local v = G.view(a, b, eye, win)
    local far = G.fromLocal(b, G.v(r(30, 9000), r(-3000, 3000), r(-500, 3000)))
    local cx, cy, cz = G.axes(v.rot)
    local d = G.sub(far, v.pos)
    local c = { G.dot(d, cy), G.dot(d, cz), G.dot(d, cx), 1 }
    local clip = {}
    for j = 1, 4 do clip[j] = c[1]*v.m[1][j] + c[2]*v.m[2][j] + c[3]*v.m[3][j] + c[4]*v.m[4][j] end
    local tu, tv = (clip[1] / clip[4] + 1) / 2, (1 - clip[2] / clip[4]) / 2
    local virt = G.mapPoint(b, a, far)
    local le, lp = G.toLocal(a, eye), G.toLocal(a, virt)
    local t = le.X / (le.X - lp.X)
    local hit = G.fromLocal(a, G.add(le, G.mul(G.sub(lp, le), t)))
    local rel = G.sub(hit, G.fromLocal(a, G.v(0, 0, (win.zMax + win.zMin) / 2)))
    eq(tu, 0.5 + G.dot(rel, qx) / (2 * win.halfW), 1e-5, "u")
    eq(tv, 0.5 + G.dot(rel, qy) / (win.zMax - win.zMin), 1e-5, "v")
    yes(clip[3] / clip[4] < 1, "lo que está tras la salida se ve")
end

local a = rframe()
yes(G.view(a, a, G.fromLocal(a, G.v(-10, 0, 100)), win) == nil, "por detrás no hay vista")
yes(G.crossed(G.v(5, 0, 100), G.v(-5, 0, 100), 1, win), "cruza de frente")
yes(not G.crossed(G.v(-5, 0, 100), G.v(5, 0, 100), 1, win), "por detrás no cruza")
yes(not G.crossed(G.v(5, 2000, 100), G.v(-5, 2000, 100), 1, win), "por fuera no cruza")
yes(not G.crossed(nil, G.v(-5, 0, 100), 1, win), "sin historial no cruza")
yes(G.crossed(G.v(900, 0, 100), G.v(-900, 0, 100), 1, win), "a gran velocidad cruza")

local s = function(p, x, f) return { planet = p, x = x, y = 0, z = 0, front = f or 1 } end
local list = {}
yes(L.link(list, s("Sylva", 0), s("Calidor", 0, -1), 300), "enlaza")
yes(not L.link(list, s("Sylva", 0), s("Sylva", 100), 300), "mismo arco no")
yes(L.link(list, s("Sylva", 50), s("Vesania", 0), 300) and #list == 1, "reenlazar sustituye")
local back = L.decode(L.encode(list))
yes(#back == 1 and back[1].b.planet == "Vesania", "guardar y leer")
yes(#L.decode("os.exit()") == 0, "archivo corrupto no rompe")
do -- cuaterniones: girar y mapear igual que con vectores
    local x, y, z = G.axes({ Pitch = 20, Yaw = 50, Roll = -10 })
    local x2, y2, z2 = G.axes({ Pitch = -35, Yaw = 200, Roll = 70 })
    local a = G.frame(G.v(1, 2, 3), x, y, z, 1)
    local b = G.frame(G.v(9, 8, 7), x2, y2, z2, -1)
    local function rot(q, v)
        local u = G.v(q.X, q.Y, q.Z)
        local function cr(m, n) return G.v(m.Y * n.Z - m.Z * n.Y, m.Z * n.X - m.X * n.Z, m.X * n.Y - m.Y * n.X) end
        local t = G.mul(cr(u, v), 2)
        return G.add(G.add(v, G.mul(t, q.W)), cr(u, t))
    end
    for i = 1, 300 do
        local q = { X = math.sin(i), Y = math.cos(i * 2.1), Z = math.sin(i * 3.7), W = math.cos(i * 5.3) }
        local n = math.sqrt(q.X ^ 2 + q.Y ^ 2 + q.Z ^ 2 + q.W ^ 2)
        for k, v in pairs(q) do q[k] = v / n end
        local v = G.v(1, -2, 0.5)
        assert(G.dist(rot(G.mapQuat(a, b, q), v), G.mapDir(a, b, rot(q, v))) < 1e-6, "mapQuat")
    end
end
do -- unión entre ranuras: da igual en qué lado del portal se calcule, y respeta las reglas del juego
    local function quat(p, y, r) -- giro cualquiera, ya normalizado
        local q = { X = math.sin(p), Y = math.cos(y), Z = math.sin(r), W = 1.3 }
        local n = math.sqrt(q.X ^ 2 + q.Y ^ 2 + q.Z ^ 2 + q.W ^ 2)
        for k, v in pairs(q) do q[k] = v / n end
        return q
    end
    local x, y, z = G.axes({ Pitch = 20, Yaw = 50, Roll = -10 })
    local x2, y2, z2 = G.axes({ Pitch = -35, Yaw = 200, Roll = 70 })
    local f, g = G.frame(G.v(1, 2, 3), x, y, z, 1), G.frame(G.v(9e4, 8, 7), x2, y2, z2, 1)
    local lim = { min = 1000, max = 5000, angle = 120, good = 0.7 }
    for i = 1, 300 do
        local a = G.slot(G.v(1000, i, 0), quat(i, i * 2, i * 3), z)
        local b = G.slot(G.v(-2000, 5 * i, 90), quat(i * 5, i * 7, i), z)
        local w, t = G.link(a, b)
        local w2, t2 = G.link(G.mapSlot(f, g, a), G.mapSlot(f, g, b))
        assert(G.dist(w2.st, G.mapDir(f, g, w.st)) < 1e-4 and G.dist(w2.e, G.mapPoint(f, g, w.e)) < 1e-4, "la curva viaja con los postes")
        assert(G.dist(t2.up, G.mapDir(f, g, t.up)) < 1e-6 and math.abs(t2.r0 - t.r0) < 1e-6 and math.abs(t2.r1 - t.r1) < 1e-6, "el giro viaja con los postes")
        assert(math.abs(G.len(w.st) - G.dist(a.P, b.P)) < 1e-6, "la tangente mide la distancia")
        local s1, v1 = G.fit(a, b, lim)
        local s2, v2 = G.fit(G.mapSlot(f, g, a), G.mapSlot(f, g, b), lim)
        assert(s1 == s2 and (not v1 or math.abs(v1 - v2) < 1e-3 * math.max(1, v1)), "vale lo mismo a los dos lados")
    end
    local up = G.v(0, 0, 1)
    local function at(px, dir) return { P = G.v(px, 0, 0), Z = G.v(dir, 0, 0), X = up, Y = G.v(0, dir, 0), U = up } end
    local function judge(d, dir) return (G.fit(at(0, 1), at(d, dir or -1), lim)) end
    assert(judge(900) == "bad" and judge(2500) == "ok" and judge(4800) == "good" and judge(5500) == "bad" and judge(7000) == nil, "cerca, bien, lejos y fuera")
    assert(judge(2500, 1) == nil, "un poste mirando al revés no vale")
    local _, t = G.link(at(0, 1), at(2500, -1))
    assert(G.dist(t.up, up) < 1e-9 and t.r0 == 0 and t.r1 == 0, "recta y sin giro")
end
do -- vía cortada por el plano
    local r = { s = G.v(900, 50, 200), st = G.v(-1800, 100, 0), e = G.v(-1000, 200, 260), et = G.v(-1900, 0, 90) }
    for _, x in ipairs({ r, G.reverse(r) }) do
        local f, b = G.cut(x)
        assert(math.abs((x == r and f.e or f.s).X) < 1e-3, "corte en el plano")
        assert(G.dist(x == r and f.e or f.s, x == r and b.s or b.e) < 1e-6, "los trozos se tocan")
        local half = G.curve(f, 0.5)
        local best = 1e9
        for i = 0, 2000 do best = math.min(best, G.dist(half, (G.curve(x, i / 2000)))) end
        assert(best < 2, "el trozo sigue la curva original")
    end
    assert(G.cut({ s = r.s, st = r.st, e = r.s, et = r.st }) == nil, "sin cruce no hay corte")
    local L = require("links")
    local k = { { a = { planet = "P", x = 1, y = 2, z = 3, front = 1 }, b = { planet = "P", x = 9, y = 2, z = 3, front = -1 }, rails = { { near = "a", oneNear = false, curve = r } } } }
    local back = L.decode(L.encode(k))[1].rails[1]
    assert(back.near == "a" and back.oneNear == false and math.abs(back.curve.et.Z - 90) < 1e-6, "la vía se guarda")
end
print("geom/links OK, " .. n .. " comprobaciones")
