-- Matemática pura del portal: sin llamadas al motor, se prueba con Lua normal.
-- Convención de Unreal: X = frente, Y = derecha, Z = arriba; centímetros y grados.
local G = {}

function G.v(x, y, z) return { X = x, Y = y, Z = z } end
function G.add(a, b) return G.v(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
function G.sub(a, b) return G.v(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
function G.mul(a, s) return G.v(a.X * s, a.Y * s, a.Z * s) end
function G.dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function G.len(a) return math.sqrt(G.dot(a, a)) end
function G.dist(a, b) return G.len(G.sub(a, b)) end

-- Marco del portal. front = 1 o -1: qué cara (±X del arco) es la entrada.
function G.frame(origin, fwd, right, up, front, scale)
    return { O = origin, F = G.mul(fwd, front), R = G.mul(right, front), U = up, S = scale or 1 }
end

-- Mundo -> coordenadas del portal. x > 0: delante de la entrada. Sin escalar.
function G.toLocal(f, p)
    local d = G.sub(p, f.O)
    return G.v(G.dot(d, f.F), G.dot(d, f.R), G.dot(d, f.U))
end

function G.dirFromLocal(f, l)
    return G.add(G.add(G.mul(f.F, l.X), G.mul(f.R, l.Y)), G.mul(f.U, l.Z))
end

function G.fromLocal(f, l) return G.add(f.O, G.dirFromLocal(f, l)) end

-- Entrar por delante de A equivale a salir por delante de B: media vuelta sobre la vertical.
function G.mapPoint(a, b, p)
    local l = G.toLocal(a, p)
    return G.fromLocal(b, G.v(-l.X, -l.Y, l.Z))
end

function G.mapDir(a, b, d)
    return G.dirFromLocal(b, G.v(-G.dot(d, a.F), -G.dot(d, a.R), G.dot(d, a.U)))
end

-- FRotationMatrix de Unreal.
function G.axes(r)
    local p, y, o = math.rad(r.Pitch), math.rad(r.Yaw), math.rad(r.Roll)
    local sp, cp, sy, cy, sr, cr = math.sin(p), math.cos(p), math.sin(y), math.cos(y), math.sin(o), math.cos(o)
    return G.v(cp * cy, cp * sy, sp),
        G.v(sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp),
        G.v(-(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp)
end

-- FMatrix::Rotator de Unreal.
function G.rotator(x, y, z)
    local pitch = math.atan(x.Z, math.sqrt(x.X * x.X + x.Y * x.Y))
    local yaw = math.atan(x.Y, x.X)
    local sy = G.v(-math.sin(yaw), math.cos(yaw), 0)
    return { Pitch = math.deg(pitch), Yaw = math.deg(yaw), Roll = math.deg(math.atan(G.dot(z, sy), G.dot(y, sy))) }
end

function G.mapRot(a, b, r)
    local x, y, z = G.axes(r)
    return G.rotator(G.mapDir(a, b, x), G.mapDir(a, b, y), G.mapDir(a, b, z))
end

-- Lámina visible: su +Z mira al jugador; U crece hacia su derecha y V hacia abajo.
function G.quadRot(f) return G.rotator(G.mul(f.R, -1), G.mul(f.U, -1), f.F) end
function G.frameRot(f) return G.rotator(f.F, f.R, f.U) end

-- Cámara virtual detrás de la salida. El hueco del portal ES la ventana de proyección,
-- así que la textura encaja en la lámina sin necesitar un material propio, y el plano
-- cercano recorta todo lo que hay detrás de la salida.
-- Devuelve nil si el ojo no está delante de la entrada.
function G.view(a, b, eye, win)
    local l = G.toLocal(a, eye)
    if l.X <= 0 then return nil end
    local d = math.max(l.X, 2)
    local ey, ez = -l.Y, l.Z
    local left, right = -win.halfW * a.S - ey, win.halfW * a.S - ey
    local bottom, top = win.zMin * a.S - ez, win.zMax * a.S - ez
    local w, h = right - left, top - bottom
    return {
        pos = G.fromLocal(b, G.v(-d, ey, ez)),
        rot = G.frameRot(b),
        -- Vector fila, Z invertida, plano lejano infinito.
        m = {
            { 2 * d / w, 0, 0, 0 },
            { 0, 2 * d / h, 0, 0 },
            { -(right + left) / w, -(top + bottom) / h, 0, 1 },
            { 0, 0, d + 20, 0 }, -- recorta también el campo luminoso de la salida
        },
    }
end

function G.inWindow(l, s, win)
    return math.abs(l.Y) <= win.halfW * s and l.Z >= (win.zMin - 100) * s and l.Z <= win.zMax * s
end

-- ¿El tramo prev -> cur atraviesa la entrada de delante hacia detrás, por dentro del hueco?
function G.crossed(prev, cur, s, win)
    if not prev or prev.X <= 0 or cur.X > 0 then return false end
    local t = prev.X / (prev.X - cur.X)
    return G.inWindow(G.add(prev, G.mul(G.sub(cur, prev), t)), s, win)
end

-- Cuaternión de Unreal llevado al otro portal.
function G.mapQuat(a, b, q)
    local x, y, z, w = q.X, q.Y, q.Z, q.W
    local X = G.mapDir(a, b, G.v(1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y)))
    local Y = G.mapDir(a, b, G.v(2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x)))
    local Z = G.mapDir(a, b, G.v(2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y)))
    local t, s = X.X + Y.Y + Z.Z, nil
    if t > 0 then
        s = 2 * math.sqrt(1 + t)
        return { W = s / 4, X = (Y.Z - Z.Y) / s, Y = (Z.X - X.Z) / s, Z = (X.Y - Y.X) / s }
    elseif X.X > Y.Y and X.X > Z.Z then
        s = 2 * math.sqrt(1 + X.X - Y.Y - Z.Z)
        return { W = (Y.Z - Z.Y) / s, X = s / 4, Y = (Y.X + X.Y) / s, Z = (Z.X + X.Z) / s }
    elseif Y.Y > Z.Z then
        s = 2 * math.sqrt(1 + Y.Y - X.X - Z.Z)
        return { W = (Z.X - X.Z) / s, X = (Y.X + X.Y) / s, Y = s / 4, Z = (Z.Y + Y.Z) / s }
    end
    s = 2 * math.sqrt(1 + Z.Z - X.X - Y.Y)
    return { W = (X.Y - Y.X) / s, X = (Z.X + X.Z) / s, Y = (Z.Y + Y.Z) / s, Z = s / 4 }
end

-- Tramo de vía: cúbica de Hermite {s, st, e, et}, la misma que usa SplineMeshComponent.
function G.curve(r, t)
    local a, b = t * t, t * t * t
    local function mix(p, q, u, v) return G.add(G.add(G.mul(r.s, p), G.mul(r.st, q)), G.add(G.mul(r.e, u), G.mul(r.et, v))) end
    return mix(2 * b - 3 * a + 1, b - 2 * a + t, -2 * b + 3 * a, b - a),
        mix(6 * a - 6 * t, 3 * a - 4 * t + 1, -6 * a + 6 * t, 3 * a - 2 * t)
end

function G.piece(r, t0, t1)
    local s, ds = G.curve(r, t0)
    local e, de = G.curve(r, t1)
    return { s = s, st = G.mul(ds, t1 - t0), e = e, et = G.mul(de, t1 - t0) }
end

function G.reverse(r) return { s = r.e, st = G.mul(r.et, -1), e = r.s, et = G.mul(r.st, -1) } end

-- Aplica fp a los extremos y fd a las tangentes.
function G.mapRail(r, fp, fd) return { s = fp(r.s), st = fd(r.st), e = fp(r.e), et = fd(r.et) } end

-- Ranura de un poste {P, X, Y, Z, U}: la vía sale por Z y su cara de arriba mira a X.
function G.slot(pos, q, up)
    local x, y, z, w = q.X, q.Y, q.Z, q.W
    return {
        P = pos, U = up,
        X = G.v(1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y)),
        Y = G.v(2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x)),
        Z = G.v(2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y)),
    }
end

function G.mapSlot(a, b, s)
    return { P = G.mapPoint(a, b, s.P), U = G.mapDir(a, b, s.U), X = G.mapDir(a, b, s.X), Y = G.mapDir(a, b, s.Y), Z = G.mapDir(a, b, s.Z) }
end

local function unit(a) local n = G.len(a); return n > 1e-6 and G.mul(a, 1 / n) or G.v(0, 0, 1) end
local function angle(a, b) return math.acos(math.max(-1, math.min(1, G.dot(a, b)))) end
local function cross(a, b) return G.v(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end

-- Curva entre dos ranuras y su giro, como los calcula el juego (1.47.12.0, 0x141c5c290).
function G.link(a, b)
    local d = G.dist(a.P, b.P)
    local up = unit(G.add(a.X, b.X))
    local function roll(s, flip)
        local p = unit(G.sub(up, G.mul(s.Z, G.dot(up, s.Z))))
        local r, side = angle(s.X, p), G.dot(s.Y, p) * flip
        return side < 0 and -r or r
    end
    local r0, r1 = roll(a, 1), roll(b, -1)
    if r1 - r0 > math.pi then r1 = r1 - 2 * math.pi elseif r1 - r0 < -math.pi then r1 = r1 + 2 * math.pi end
    return { s = a.P, st = G.mul(a.Z, d), e = b.P, et = G.mul(b.Z, -d) }, { up = up, r0 = r0, r1 = r1 }
end

-- ¿Vale esa unión? Mismas reglas que el juego (0x141cf4230). Devuelve nil si ni la propondría,
-- "bad" (roja), "ok" o "good" (larga), y una nota: menor es mejor.
function G.fit(a, b, lim)
    local d = G.dist(a.P, b.P)
    local k = (d / lim.max) ^ 2
    if d < 1 or k >= 1.4 then return nil end
    local function bend(s, o)
        local dir = unit(G.sub(o.P, s.P))
        local r = math.deg(angle(dir, s.Z))
        return G.dot(cross(dir, s.Z), s.U) < 0 and -r or r
    end
    local p, q = bend(a, b), bend(b, a)
    if (p > 0) == (q > 0) then p, q = p * 1.3, q * 1.3 end
    p, q = math.abs(p), math.abs(q)
    if p >= lim.angle + 20 or q >= lim.angle + 20 then return nil end
    local most = lim.angle * (0.6 + 0.4 * math.min(k, 1))
    local score = p * q * d * d
    if d <= lim.min or d >= lim.max or p > most or q > most then return "bad", score end
    return k < lim.good and "ok" or "good", score
end

-- Parte un tramo en coordenadas del portal por x = 0: devuelve lo de delante y lo de detrás,
-- cada uno con el intervalo (t0, t1) que ocupa.
function G.cut(r)
    local front = r.s.X > 0
    if front == (r.e.X > 0) then return nil end
    local lo, hi = 0, 1
    for _ = 1, 40 do
        local m = (lo + hi) / 2
        if (G.curve(r, m).X > 0) == front then lo = m else hi = m end
    end
    local one, two = G.piece(r, 0, lo), G.piece(r, lo, 1)
    one.t0, one.t1, two.t0, two.t1 = 0, lo, lo, 1
    if front then return one, two end
    return two, one
end

return G
