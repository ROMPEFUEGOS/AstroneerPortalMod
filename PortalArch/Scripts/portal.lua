-- Un portal: arco + espalda sólida + lámina con la vista. Aquí se construye y se mantiene en su sitio.
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, vec, loc, static, planets, spawn, mid, meshActor, place = E.ok, E.try, E.log, E.vec, E.loc, E.static, E.planets, E.spawn, E.mid, E.meshActor, E.place
local cfg, win = S.cfg, S.win
local P = {}

function P.frameOf(arch, front)
    return G.frame(loc(arch), vec(arch:GetActorForwardVector()), vec(arch:GetActorRightVector()),
        vec(arch:GetActorUpVector()), front, arch:GetActorScale3D().X)
end

-- La lámina va delante del campo original del arco: ese material brilla en blanco
-- donde tiene algo opaco pegado por detrás. Lo que asoma queda como borde luminoso.
local function layout(p)
    local f, s = p.frame, p.frame.S
    local w, h, mid_ = 2 * win.halfW * s, (win.zMax - win.zMin) * s, (win.zMax + win.zMin) / 2 * s
    place(p.back, G.fromLocal(f, G.v(-14 * s, 0, mid_)), G.frameRot(f), G.v(0.16 * s, w / 100, h / 100))
    if p.quad then place(p.quad, G.fromLocal(f, G.v(8 * s, 0, mid_)), G.quadRot(f), G.v(w / 100, h / 100, 1)) end
end

-- El panel trasero ocupa parte del arco: si el arco está suelto y el panel es sólido, lo
-- empuja y sale volando. Mientras el arco se mueva, las piezas lo siguen y el panel no choca.
function P.follow(p)
    local f, old = P.frameOf(p.arch, p.front), p.frame
    local moved = G.dist(f.O, old.O) > 0.5 or G.dot(f.F, old.F) < 0.99999 or G.dot(f.U, old.U) < 0.99999
    if moved then p.frame = f; layout(p); p.moved = os.clock() end
    local loose = p.arch:K2_GetRootComponent():IsSimulatingPhysics(FName("None")) and not p.arch.bIsAttachedToTerrain
        or p.moved ~= nil and os.clock() - p.moved < 1
    if loose ~= (p.loose or false) then
        p.loose = loose
        log("arco %s %s", p.side or "?", loose and "suelto o en movimiento" or "quieto")
    end
end

local COLORS = { "BaseColor", "EdgeColor", "HighlightColor" }
function P.tint(p, on)
    local m = p.arch.StaticMeshComponent:GetMaterial(1)
    if not ok(m) or not m:GetFullName():find("^MaterialInstanceDynamic") then
        m = p.arch.StaticMeshComponent:CreateDynamicMaterialInstance(1, m, FName("None"))
    end
    for i, name in ipairs(COLORS) do
        if on then
            local c = m:K2_GetVectorParameterValue(FName(name))
            p.oldColor = p.oldColor or {}
            p.oldColor[i] = { R = c.R, G = c.G, B = c.B, A = c.A }
            m:SetVectorParameterValue(FName(name), i == 1 and cfg.baseColor or cfg.edgeColor)
        elseif p.oldColor then
            m:SetVectorParameterValue(FName(name), p.oldColor[i])
        end
    end
end

function P.solid(p, on)
    if p.solid == on then return end
    p.solid = on
    p.back.StaticMeshComponent:SetCollisionEnabled(on and 3 or 0)
end

function P.build(world, arch, front)
    local p = { arch = arch, front = front, frame = P.frameOf(arch, front) }
    local back = mid(world, "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial")
    back:SetVectorParameterValue(FName("Color"), cfg.backColor)
    local c
    p.back, c = meshActor(world, "/Engine/BasicShapes/Cube.Cube", back, p.frame)
    c:SetCollisionProfileName(FName("BlockAll"), true)
    P.solid(p, true)
    if cfg.showView then
        local h = math.floor(cfg.textureWidth * (win.zMax - win.zMin) / (2 * win.halfW))
        p.target = static("/Script/Engine.Default__KismetRenderingLibrary"):CreateRenderTarget2D(world,
            cfg.textureWidth, h, cfg.textureFormat, { R = 0, G = 0, B = 0, A = 1 }, false)
        p.mat = mid(world, "/Engine/EngineMaterials/Widget3DPassThrough_Opaque_OneSided.Widget3DPassThrough_Opaque_OneSided")
        p.mat:SetTextureParameterValue(FName("SlateUI"), p.target)
        p.quad, c = meshActor(world, "/Engine/BasicShapes/Plane.Plane", p.mat, p.frame)
        c:SetCollisionEnabled(0)
        p.cam = spawn(world, "/Script/Engine.SceneCapture2D", p.frame.O, G.frameRot(p.frame))
        local cc = p.cam.CaptureComponent2D
        cc.bCaptureEveryFrame = false
        cc.bCaptureOnMovement = false
        cc.bAlwaysPersistRenderingState = true
        cc.CaptureSource = cfg.captureSource
        cc.TextureTarget = p.target
        cc.bUseCustomProjectionMatrix = true
    end
    layout(p)
    try("tint", P.tint, p, true)
    return p
end

---------------------------------------------------------------- terreno lejano

function P.anchor(p, on)
    if not cfg.loadFarTerrain or p.anchored == on then return end
    p.anchored = on
    try("anchor", function()
        if not ok(p.lod) then
            if not on then return end
            p.lod = p.arch:AddComponentByClass(static("/Script/Astro.LodAnchorComponent"), false, {
                Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = G.v(0, 0, 0), Scale3D = G.v(1, 1, 1),
            }, false)
        end
        p.lod:SetActivated(on, true)
        if on then p.lod:UpdateInternal(p.frame.O) end
        log("terreno fijado=%s en %s, estado=%s", tostring(on), p.arch:GetFName():ToString(), tostring(p.lod.IsAnchored))
    end)
end

function P.groundReady(p)
    if not cfg.requireTerrain then return true end
    return try("terreno", function() return planets():IsTerrainReadyAtLocation(p.arch, p.frame.O, false) end) == true
end

return P
