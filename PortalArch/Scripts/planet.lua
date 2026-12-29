-- De los planetas donde no está el jugador, el juego oculta el terreno, las nubes y el cielo y pone
-- en su lugar una bola lejana (AstroPlanet, IsLocallyVisible). Aquí se vuelven a mostrar, pero solo
-- para la cámara del portal: en la vista normal saldría un planeta entero flotando.
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, same, try, log, static, planets = E.ok, E.same, E.try, E.log, E.static, E.planets
local M = {}

local lit

function M.of(p)
    if not ok(p.planet) then p.planet = planets():GetPlanet(p.arch, false) end
    return p.planet
end

function M.parts(root, out)
    if not ok(root) then return out end
    if root:IsA(static("/Script/Engine.PrimitiveComponent")) then out[#out + 1] = root end
    -- Por índice: el juego quita trozos de terreno mientras se recorren, y ForEach falla con los ya borrados.
    local kids = root.AttachChildren
    for i = 1, #kids do M.parts(kids[i], out) end
    return out
end

local function captureOnly(root, on)
    local n = 0
    for _, c in ipairs(M.parts(root, {})) do
        if c.bVisibleInSceneCaptureOnly ~= on then c:SetVisibleInSceneCaptureOnly(on); n = n + 1 end
    end
    return n
end

-- El terreno son miles de trozos y repasarlo de golpe da un tirón: cada fotograma se miran unos pocos.
-- Los nuevos se añaden al final, y esos se miran enseguida.
local STEP, HURRY = 60, 400 -- «HURRY»: mientras no se ve nada aún
local function mark(c)
    if ok(c) and c:IsA(static("/Script/Engine.PrimitiveComponent")) and not c.bVisibleInSceneCaptureOnly then
        c:SetVisibleInSceneCaptureOnly(true)
        lit.new = true
    end
end

local function sweep(root, step)
    local top = root.AttachChildren
    local count = #top
    for i = math.max(1, (lit.count or 0) + 1), count do for _, c in ipairs(M.parts(top[i], {})) do mark(c) end end
    lit.count = count
    lit.walk = lit.walk or { { root, 0 } }
    for _ = 1, step do
        local at = lit.walk[#lit.walk]
        if not at then break end
        at[2] = at[2] + 1
        local kids = ok(at[1]) and at[1].AttachChildren
        if not kids or at[2] > #kids then table.remove(lit.walk)
        else
            local c = kids[at[2]]
            mark(c)
            if ok(c) and #c.AttachChildren > 0 then lit.walk[#lit.walk + 1] = { c, 0 } end
        end
    end
    if #lit.walk > 0 then return false end
    lit.walk = nil
    return true
end

local function skies(planet) return { planet.LowRezClouds, planet.AtmostphericFeatures } end

function M.light(planet)
    if lit and not same(lit.planet, planet) then M.dim() end
    local volume, now = planet.PlanetaryVoxelVolume, os.clock()
    local first = not lit
    lit = lit or { planet = planet, next = 0 }
    -- Primero se marcan y luego se muestran, para que no asomen en la vista normal.
    local seen = volume:IsVisible()
    if seen and now < lit.next then return end
    if first then lit.count = #volume.AttachChildren end -- estos los mira el repaso, por partes
    if not sweep(volume, seen and not lit.fresh and STEP or HURRY) then lit.fresh = lit.fresh or first; return end
    lit.fresh = nil
    lit.next = now + 0.5 -- el terreno crea trozos nuevos
    if seen and not lit.new then return end -- volver a mostrarlo todo da un tirón
    lit.new = nil
    volume:SetVisibility(true, true)
    if S.cfg.farSky ~= false then
        for _, a in ipairs(skies(planet)) do
            if ok(a) then
                captureOnly(a:K2_GetRootComponent(), true)
                if a.bHidden then a:SetActorHiddenInGame(false) end
            end
        end
    end
    if not lit.told then lit.told = true; log("terreno de %s a la vista del portal: %d trozos sueltos", planet:GetFName():ToString(), lit.count) end
end

-- «here»: planeta donde está el jugador. Si es el que se enseñaba, se queda visible para todos.
function M.dim(here)
    if not lit then return end
    local planet = lit.planet
    lit = nil
    if not ok(planet) then return end
    local keep = same(here, planet) or planet.IsLocallyVisible
    try("ocultar planeta", function()
        if not keep then planet.PlanetaryVoxelVolume:SetVisibility(false, true) end
        captureOnly(planet.PlanetaryVoxelVolume, false)
        for _, a in ipairs(skies(planet)) do
            if ok(a) then
                if not keep then a:SetActorHiddenInGame(true) end
                captureOnly(a:K2_GetRootComponent(), false)
            end
        end
    end)
    log("terreno de %s: %s", planet:GetFName():ToString(), keep and "ya es el del jugador" or "oculto de nuevo")
end

-- El planeta que se está enseñando, con «used» = última vez que hizo falta.
function M.lit() return lit end

return M
