-- La vista a través del portal: una cámara detrás de la salida, capturada en la lámina de la entrada.
local planet = require("planet")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, same, try, log, vec, static, planets, place = E.ok, E.same, E.try, E.log, E.vec, E.static, E.planets, E.place
local cfg, win = S.cfg, S.win
local V = {}

-- El contorno del objeto señalado es un efecto de pantalla: hay que capturar después de los efectos. Los demás se
-- anulan en esta cámara, porque la pantalla ya los aplica encima de la vista.
local ONE, ZERO = { X = 1, Y = 1, Z = 1, W = 1 }, { X = 0, Y = 0, Z = 0, W = 0 }
local NEUTRAL = {
    AutoExposureMethod = 2, AutoExposureBias = 0, AutoExposureApplyPhysicalCameraExposure = false,
    WhiteTemp = 6500, WhiteTint = 0, ColorGradingIntensity = 0, SceneColorTint = { R = 1, G = 1, B = 1, A = 1 },
    BlueCorrection = 0, ExpandGamut = 0, ToneCurveAmount = 0,
    VignetteIntensity = 0, BloomIntensity = 0, GrainIntensity = 0, SceneFringeIntensity = 0, LensFlareIntensity = 0, MotionBlurAmount = 0,
}
for _, range in ipairs({ "", "Shadows", "Midtones", "Highlights" }) do
    for _, k in ipairs({ "Saturation", "Contrast", "Gamma", "Gain" }) do NEUTRAL["Color" .. k .. range] = ONE end
    NEUTRAL["ColorOffset" .. range] = ZERO
end

local function neutral(cc, on)
    local ps = cc.PostProcessSettings
    for k, v in pairs(NEUTRAL) do
        if on and type(v) == "table" then
            local cur = ps[k]
            for axis, n in pairs(v) do cur[axis] = n end
        elseif on then ps[k] = v end
        ps["bOverride_" .. k] = on
    end
end

-- Variantes de captura; F10 las recorre para averiguar cuál se ve bien en este juego.
local MODES = {
    { "HDR con contornos", source = 8, matrix = true, neutral = true },
    { "HDR, ventana exacta", source = 1, matrix = true },
    { "color final, ventana exacta", source = 2, matrix = true },
    { "HDR, camara normal", source = 1 },
    { "color final, camara normal", source = 2 },
    { "prueba: magenta liso", clear = true },
}
local mode = cfg.outline == false and 2 or 1

local function setMode(p)
    local m, cc = MODES[mode], p.cam.CaptureComponent2D
    p.mode = mode
    cc.CaptureSource = m.source or 1
    try("efectos de la vista", neutral, cc, m.neutral or false)
    cc.bUseCustomProjectionMatrix = m.matrix or false
    cc.FOVAngle = 90
end

local function shoot(p, v)
    local m, cc = MODES[mode], p.cam.CaptureComponent2D
    if p.mode ~= mode then setMode(p) end
    if m.clear then
        static("/Script/Engine.Default__KismetRenderingLibrary"):ClearRenderTarget2D(p.arch, p.target, { R = 1, G = 0, B = 1, A = 1 })
        return
    end
    place(p.cam, v.pos, v.rot)
    if m.matrix then
        local mx = cc.CustomProjectionMatrix
        for i, name in ipairs({ "XPlane", "YPlane", "ZPlane", "WPlane" }) do
            local row, src = mx[name], v.m[i]
            row.X, row.Y, row.Z, row.W = src[1], src[2], src[3], src[4]
        end
    end
    cc:CaptureScene()
end

-- Lo que no debe salir en la vista: las láminas del otro portal, y entre planetas, el terreno del
-- planeta de este lado (está cerca de verdad) y la bola que sustituye al otro.
local function screen(p, near, far)
    local now = os.clock()
    if p.hid and (not far or now < p.hid) then return end
    p.hid = now + 2
    local cc = p.cam.CaptureComponent2D
    cc:ClearHiddenComponents()
    local out = { p.other.quad, p.other.back }
    if far then
        out[#out + 1] = near
        out[#out + 1] = near.PlanetaryVoxelVolume.m_foliageActor
        out[#out + 1] = near.LowRezClouds
        out[#out + 1] = near.AtmostphericFeatures
        out[#out + 1] = far:GetProxy()
        out[#out + 1] = far.LowRezProxyClouds
    end
    for i = 1, 8 do if ok(out[i]) then cc:HideActorComponents(out[i], true) end end
end

function V.tick(pc, eye)
    local lit = planet.lit()
    if lit then
        local here = planets():GetPlanet(pc.Pawn, false)
        if same(here, lit.planet) then planet.dim(here) end
    end
    local best, bd
    for _, p in ipairs(S.portals) do
        if p.cam then
            local d = G.dist(p.frame.O, eye)
            if d < cfg.viewDistance and G.toLocal(p.frame, eye).X > 0 and (not bd or d < bd) then best, bd = p, d end
        end
    end
    -- Entre portales vecinos manda el que ya se veía mientras otro no esté claramente más cerca: cambiar de
    -- planeta enseñado es repasar miles de trozos de terreno, y andando entre ellos saltaba cada segundo.
    local was = S.shown
    if best and was and was ~= best and was.cam and ok(was.arch) then
        local d = G.dist(was.frame.O, eye)
        if d < cfg.viewDistance and G.toLocal(was.frame, eye).X > 0 and bd > d * 0.75 then best = was end
    end
    if not best then
        if lit and os.clock() > (lit.used or 0) + 3 then planet.dim(planets():GetPlanet(pc.Pawn, false)) end
        return
    end
    local v = G.view(best.frame, best.other.frame, eye, win)
    local near, far = planet.of(best), planet.of(best.other)
    if not ok(near) or not ok(far) or same(near, far) then far = nil end
    if far and not same(planets():GetPlanet(pc.Pawn, false), far) then try("enseñar planeta", planet.light, far) end
    lit = planet.lit()
    if lit then lit.used = os.clock() end
    try("ocultar en la vista", screen, best, near, far)
    S.shown, S.shot = best, v
    -- El cielo de un planeta es una malla que el juego deja en la bola lejana: se trae para la foto.
    local fog = far and lit and cfg.farSky ~= false and far.FogMesh
    local from = ok(fog) and vec(fog:K2_GetComponentLocation())
    if from then fog:K2_SetWorldLocation(vec(far:GetCenter()), false, {}, true) end
    try("foto", shoot, best, v)
    if from then fog:K2_SetWorldLocation(from, false, {}, true) end
end

-- Lee la textura de vuelta en cada modo: separa «no se captura» de «no se muestra».
function V.dump()
    local p, v = S.shown, S.shot
    if not p then log("vista: ningún portal a la vista"); return end
    local lib = static("/Script/Engine.Default__KismetRenderingLibrary")
    local tex = p.mat:K2_GetTextureParameterValue(FName("SlateUI"))
    log("vista: destino=%s %s, material usa=%s, malla usa=%s", tostring(ok(p.target)), ok(p.target) and p.target:GetFullName() or "-",
        ok(tex) and tex:GetFullName() or "nada", p.quad.StaticMeshComponent:GetMaterial(0):GetFullName())
    local tt = p.cam.CaptureComponent2D.TextureTarget
    log("vista: camara escribe en %s", ok(tt) and tt:GetFullName() or "nada")
    local keep = mode
    for i, m in ipairs(MODES) do
        mode = i
        try("modo " .. i, function()
            shoot(p, v)
            local out = {}
            for _, uv in ipairs({ { .5, .1 }, { .5, .5 }, { .5, .9 } }) do
                local c = lib:ReadRenderTargetRawUV(p.arch, p.target, uv[1], uv[2])
                out[#out + 1] = string.format("(%.3g %.3g %.3g)", c.R, c.G, c.B)
            end
            log("  modo %d %s: %s", i, m[1], table.concat(out, " "))
        end)
    end
    mode = keep
    local mx = p.cam.CaptureComponent2D.CustomProjectionMatrix
    for i, n in ipairs({ "XPlane", "YPlane", "ZPlane", "WPlane" }) do
        local r, w = mx[n], v.m[i]
        log("  matriz %s leida=(%.3f %.3f %.3f %.3f) pedida=(%.3f %.3f %.3f %.3f)", n, r.X, r.Y, r.Z, r.W, w[1], w[2], w[3], w[4])
    end
end

function V.nextMode()
    mode = mode % #MODES + 1
    return "Vista " .. mode .. ": " .. MODES[mode][1]
end

return V
