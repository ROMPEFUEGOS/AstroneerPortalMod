-- Estado compartido por todos los módulos. Es siempre la misma tabla: reset() la vacía por dentro.
local L = require("links")

local DIR = (debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/"):match("^(.*/)[Ss]cripts/")) or "ue4ss/Mods/PortalArch/"
local cfg = dofile(DIR .. "config.lua")

local S = {
    dir = DIR, cfg = cfg, win = cfg.window,
    SPOT_TOL = 300, -- margen en cm para reconocer un objeto por su posición guardada
    decor = {},     -- rótulo y panel por arco; no depende de las parejas
    known = {},     -- arcos ya vistos y dónde estaban
    born = os.clock(), -- cuándo se entró en la partida
    samples = {},   -- arcos de muestra (catálogo, impresora)
    join = nil,     -- unión en curso: función que se llama en cada frame hasta que se retira
    abort = nil,    -- la deja como estaba si hay que cortarla a medias
}

-- Todo lo que depende de las parejas de portales presentes.
function S.reset()
    S.arches, S.portals, S.movers = {}, {}, {}
    S.paths = {}   -- vías y andamios que atraviesan un portal
    S.tethers = {} -- cables de anclaje que atraviesan un portal
    S.cables = {}  -- cables eléctricos y de automatización que atraviesan un portal
    S.trips = {}   -- trenes que lleva el mod rodando hasta el poste que los llama
    S.loose = {}   -- objetos sueltos en movimiento cerca de un portal
    S.arms = {}    -- brazos automáticos con sus zonas de recoger y dejar
    S.failed, S.posts, S.cars, S.spawned, S.nets = {}, {}, {}, {}, {}
    S.nextScan, S.nextPosts, S.nextGuide = 0, 0, 0
    S.sig, S.pc, S.me, S.shown, S.shot, S.ticker = nil, nil, nil, nil, nil, nil
end

-- Al entrar en otra partida.
function S.newWorld()
    S.reset()
    S.known, S.samples = {}, {}
    S.born = os.clock()
end

function S.readFile(name)
    local f = io.open(DIR .. name, "r")
    if not f then return nil end
    local text = f:read("a")
    f:close()
    return text
end

function S.writeFile(name, text)
    local f = io.open(DIR .. name, "w")
    if not f then return false end
    f:write(text)
    f:close()
    return true
end

local saved = S.readFile("links.lua")
S.links = saved and L.decode(saved) or {}
function S.saveLinks()
    if not S.writeFile("links.lua", L.encode(S.links)) then print("[PortalArch] ERROR no se puede escribir links.lua\n") end
end

S.reset()
return S
