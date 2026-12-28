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
    root.AttachChildren:ForEach(function(_, c) M.parts(c:get(), out) end)
    return out
end

local function captureOnly(root, on)
    local n = 0
    for _, c in ipairs(M.parts(root, {})) do
        if c.bVisibleInSceneCaptureOnly ~= on then c:SetVisibleInSceneCaptureOnly(on); n = n + 1 end
    end
    return n
end

local function skies(planet) return { planet.LowRezClouds, planet.AtmostphericFeatures } end

function M.light(planet)
    if lit and not same(lit.planet, planet) then M.dim() end
    local volume, now = planet.PlanetaryVoxelVolume, os.clock()
    if lit and now < lit.next and volume:IsVisible() then return end
    local first = not lit
    lit = lit or { planet = planet }
    lit.next = now + 1 -- el terreno crea trozos nuevos
    -- Primero se marcan y luego se muestran, para que no asomen en la vista normal.
    local n = captureOnly(volume, true)
    volume:SetVisibility(true, true)
    if S.cfg.farSky ~= false then
        for _, a in ipairs(skies(planet)) do
            if ok(a) then
                captureOnly(a:K2_GetRootComponent(), true)
                if a.bHidden then a:SetActorHiddenInGame(false) end
            end
        end
    end
    if first then log("terreno de %s a la vista del portal: %d trozos", planet:GetFName():ToString(), n) end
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
