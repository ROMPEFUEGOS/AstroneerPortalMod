-- Arranca main.lua contra un motor simulado: enlazar, ver, cruzar, bloquear y separar.
local ROOT = "PortalArch/"
package.path = ROOT .. "Scripts/?.lua;" .. package.path
local G = require("geom")
local addr = 0
local function obj(t)
    addr = addr + 1
    local id = addr
    t = t or {}
    t.IsValid = t.IsValid or function(s) return not s.dead end
    t.GetAddress = function() return id end
    t.GetFName = function() return { ToString = function() return t.name or "obj" end } end
    t.GetFullName = function() return (t.kind or "Object") .. " " .. (t.name or "obj") end
    return setmetatable(t, { __index = function(_, k)
        if type(k) == "string" and k:match("^[A-Z]") and not k:match("^b[A-Z]") and k ~= "AstroMovementComponent" then return function() end end
    end })
end
local calls, keys, tick = {}, {}, nil
function FName(s) return s end
local function actor(name, pos, rot)
    local a = obj({ name = name, pos = pos, rot = rot or { Pitch = 0, Yaw = 0, Roll = 0 } })
    a.K2_GetActorLocation = function() return a.pos end
    a.K2_GetActorRotation = function() return a.rot end
    a.K2_SetActorLocationAndRotation = function(_, p, r) a.pos, a.rot = p, r end
    a.GetActorForwardVector = function() return (G.axes(a.rot)) end
    a.GetActorRightVector = function() return (select(2, G.axes(a.rot))) end
    a.GetActorUpVector = function() return (select(3, G.axes(a.rot))) end
    a.GetActorScale3D = function() return G.v(1, 1, 1) end
    a.GetAttachParentActor = function() return nil end
    a.K2_DestroyActor = function() a.dead = true end
    a.K2_GetRootComponent = function() return obj({ IsSimulatingPhysics = function() return false end }) end
    a.IsA = function() return false end
    a.parts = {}
    a.AddComponentByClass = function() local c = obj({ GetNumMaterials = function() return 1 end,
        CreateDynamicMaterialInstance = function() return obj({ SetVectorParameterValue = function(_, k, v) if k == "HologramColorFill" then calls.tint = v.R end end }) end,
        K2_GetComponentLocation = function() return a.pos end, GetEndPosition = function() return G.v(0, 0, 0) end, IsVisible = function() return true end, SetActivated = function(_, on) calls.anchor = on end, IsAnchored = 1 })
        c.SetCollisionEnabled = function(_, v) c.collision = v end
        c.mats = {}
        c.SetMaterial = function(_, i, m) c.mats[i] = m end
        c.GetMaterial = function(_, i) return c.mats[i] end
        c.SetVisibility = function(_, v) c.shown = v end
        c.SetStartAndEnd = function(_, s, st, e, et) c.s, c.st, c.e, c.et = s, st, e, et end
        a.parts[#a.parts + 1] = c
        return c end
    local m = obj({ kind = "MaterialInstanceDynamic", K2_GetVectorParameterValue = function() return { R = 0, G = 0, B = 1, A = 1 } end })
    a.StaticMeshComponent = obj({ GetMaterial = function() return m end,
        SetCollisionEnabled = function(_, v) a.collision = v end })
    a.ItemComponent = { StartingAmount = 1 }
    a.ClickableComponent = obj({ Unmovable = false })
    a.lock = { REP_LockdownEnabled = false }
    a.lock.AuthoritySetLockdownEnabled = function(_, on) a.lock.REP_LockdownEnabled = on end
    a.BreadboardPlatform = a.lock
    a.TextRender = obj({ K2_SetText = function(_, t) a.text = t end })
    a.widget = obj({ DensityValueText = obj(), DensityMetricText = obj() })
    a.PrimaryScreen = obj({ GetUserWidgetObject = function() return a.widget end })
    a.CaptureComponent2D = obj({ CustomProjectionMatrix = { XPlane = {}, YPlane = {}, ZPlane = {}, WPlane = {} },
        PostProcessSettings = setmetatable({}, { __index = function(t, k) if k:match("^Color[SCGO]") and k ~= "ColorGradingIntensity" or k == "SceneColorTint" then t[k] = {} return rawget(t, k) end end }),
        CaptureScene = function() calls.capture = (calls.capture or 0) + 1; if onShot then onShot() end end })
    return a
end
local A = actor("ArcoA", G.v(0, 0, 0))
local B = actor("ArcoB", G.v(1e6, 0, 0), { Pitch = 0, Yaw = 90, Roll = 0 })
for _, a in ipairs({ A, B }) do
    a.bIsAttachedToTerrain = true
    a.GetMotionState = function() return a.state or 3 end
    a.root = obj({ IsSimulatingPhysics = function() return a.sim or false end, SetSimulatePhysics = function(_, on) a.sim = on end })
    a.K2_GetRootComponent = function() return a.root end
    a.SetIsAttachedToTerrain = function(_, on) a.bIsAttachedToTerrain = on end
end
-- El juego crea el panel de cada arco. El catálogo enseña además un arco en miniatura.
local panels = {}
local function withPanel(a)
    local c = actor("Panel", a.pos)
    c.GetParentActor = function() return a end
    panels[#panels + 1] = c
    return c
end
local panel = withPanel(A)
withPanel(B)
local sample = actor("Muestra", G.v(300, 0, 0))
sample.GetMotionState = function() return 0 end -- tamaño real y sin panel, como se vio en el juego
local pl = {}
local function part(kids)
    local c = obj({ bVisibleInSceneCaptureOnly = false, vis = false })
    c.IsA = function() return true end
    c.AttachChildren = kids or {}
    c.IsVisible = function() return c.vis end
    c.SetVisibility = function(_, on) c.vis = on; for _, k in ipairs(kids or {}) do k.vis = on end end
    c.SetVisibleInSceneCaptureOnly = function(_, on) c.bVisibleInSceneCaptureOnly = on end
    return c
end
local function planet(i)
    local chunk, sky, clouds = part(), part(), part()
    sky.at = G.v(9, 9, 9)
    sky.K2_GetComponentLocation = function() return sky.at end
    sky.K2_SetWorldLocation = function(_, v) sky.at = v end
    local cloud = obj({ bHidden = i ~= 1, K2_GetRootComponent = function() return clouds end })
    cloud.SetActorHiddenInGame = function(_, h) cloud.bHidden = h end
    local none = obj({ IsValid = function() return false end })
    local volume = part({ chunk })
    volume.m_foliageActor = none
    volume:SetVisibility(i == 1)
    return obj({ name = "Planeta" .. i, chunk = chunk, sky = sky, cloud = cloud, PlanetaryVoxelVolume = volume, FogMesh = sky,
        LowRezClouds = cloud, AtmostphericFeatures = none, LowRezProxyClouds = none, IsLocallyVisible = i == 1,
        GetProxy = function() return none end, GetCenter = function() return G.v(0, 0, -5e4) end })
end
for i, a in ipairs({ A, B }) do pl[a] = planet(i) end
local ready = true
local statics = obj({
    GetPlanet = function(_, a) if a == pawn then return pawn.pos.X > 5e5 and pl[B] or pl[A] end return pl[a] or a.pos and (a.pos.X > 5e5 and pl[B] or pl[A]) end,
    IsTerrainReadyAtLocation = function() return ready end,
    CreateDynamicMaterialInstance = function() return obj() end,
    CreateRenderTarget2D = function() return obj() end,
    K2_SetTimer = function(_, who, fn, _, loop) calls.timer = { who = who, name = fn, loop = loop } end,
    PresentToastNotification = function() calls.toast = (calls.toast or 0) + 1 end,
})
pawn = actor("Astro", G.v(500, 100, 50), { Pitch = 0, Yaw = 180, Roll = 0 })
pawn.AstroMovementComponent = obj({ Velocity = G.v(-600, 0, 0) })
pawn.GetLocalSolarBody = function() return pl[A] end
pawn.AuthoritySetLocalSolarBody = function(_, p) calls.body = p end
local spawned = {}
extras = {}
local hooks = {}
rover = actor("Rover", G.v(9e5, 9e5, 0), { Pitch = 0, Yaw = 180, Roll = 0 })
local function body(offset)
    local c = obj({ pos = G.add(rover.pos, offset), rot = { Pitch = 0, Yaw = 180, Roll = 0 }, vel = G.v(-900, 0, 0) })
    c.K2_GetComponentLocation = function() return c.pos end
    c.K2_GetComponentRotation = function() return c.rot end
    c.K2_SetWorldLocationAndRotation = function(_, p, r) c.pos, c.rot = p, r end
    c.IsSimulatingPhysics = function() return true end
    c.GetPhysicsLinearVelocity = function() return c.vel end
    c.GetPhysicsAngularVelocityInDegrees = function() return G.v(0, 0, 0) end
    c.SetPhysicsLinearVelocity = function(_, v) c.vel = v end
    return c
end
local offs = { G.v(-300, 200, 0), G.v(300, -200, 0) }
local wheels = { body(offs[1]), body(offs[2]) }
rover.K2_GetRootComponent = function() return rover.rootBody end
rover.rootBody = body(G.v(0, 0, 0))
local chassis = obj({ WheelColliders = { ForEach = function(_, f) for i, w in ipairs(wheels) do f(i, { get = function() return w end }) end end } })
rover.GetComponentByClass = function() return chassis end
local world = obj({ SpawnActor = function(_, class, p, r)
    local a = actor("spawn", p, r)
    a.CameraComponent = {}
    if class.path then a.path = class.path; extras[#extras + 1] = a else spawned[#spawned + 1] = a end
    return a
end })
local pc = obj({ Pawn = pawn, IsLocalPlayerController = function() return true end, GetWorld = function() return world end,
    PlayerCameraManager = obj({ GetCameraLocation = function() return G.add(pawn.pos, G.v(300, 0, 200)) end }),
    GetControlRotation = function() return { Pitch = 0, Yaw = 180, Roll = 0 } end,
    SetControlRotation = function(_, r) calls.control = r end })
-- Red de raíles: une los postes al soltar uno a menos de 50 m del otro.
local function list(t) return { ForEach = function(_, f) for i, v in ipairs(t) do f(i, { get = function() return v end }) end end } end
local function splineMesh()
    local c = obj({ hidden = false })
    c.SetStartAndEnd = function(_, s, st, e, et) c.s, c.st, c.e, c.et = s, st, e, et end
    c.GetStartPosition = function() return c.s end
    c.GetEndPosition = function() return c.e end
    c.GetStartTangent = function() return c.st end
    c.GetEndTangent = function() return c.et end
    c.GetSplineUpDir = function() return G.v(0, 0, 1) end
    c.SetSplineUpDir = function(_, v) c.up = v end
    c.SetStartRoll = function(_, v) c.r0 = v end
    c.GetNumMaterials = function() return 1 end
    c.GetCollisionEnabled = function() return 1 end
    c.SetHiddenInGame = function(_, h) c.hidden = h end
    return c
end
local posts = { actor("PosteA", G.v(1200, 0, 0)), actor("PosteB", G.v(1e6, 1300, 0)) }
local conns, native, drawn = {}, splineMesh(), {}
local function tone(r) return { FillColor = { R = r, G = 0, B = 0, A = 1 }, RimColor = { R = r, G = 0, B = 0, A = 1 } } end
local net = obj({ RailDeformDefaultParams = { Intensity = 7 }, MinRailAttachDistance = 1000, MaxRailAttachDistance = 5000, RailAttachMaxAngleDegrees = 120,
    PercentageOfMaxDistanceToShowGoodIndicator = 0.7, ConnectionIndicatorColors = tone(1), ConnectionIndicatorColorsOptimal = tone(2), ConnectionIndicatorColorsInvalid = tone(3) })
net.ReplicatedRailConnections = { Items = list(conns) }
local noMesh = false
net.RailConnectionLocalData = { ForEach = function(_, f)
    if noMesh then return end
    for _, c in ipairs(conns) do f({ get = function() return c.ConnectionId end }, { get = function() return { Spline = native, CollisionMeshes = list({}) } end }) end
end }
local comps = {}
stub = splineMesh()
stub.s, stub.e, stub.st, stub.et = G.v(0, 0, 9e6), G.v(0, 0, 9e6), G.v(1, 0, 0), G.v(1, 0, 0)
-- Ranura que mira al portal, con su cara de arriba según el suelo de cada planeta.
local lean = G.v(0.6, 0, 0.8) -- «arriba» del poste B: en otro planeta apunta a otro sitio
local function facing(Z, X)
    local Y = G.v(Z.Y * X.Z - Z.Z * X.Y, Z.Z * X.X - Z.X * X.Z, Z.X * X.Y - Z.Y * X.X)
    local w = math.sqrt(math.max(0, 1 + X.X + Y.Y + Z.Z)) / 2
    if w > 1e-3 then return { W = w, X = (Y.Z - Z.Y) / (4 * w), Y = (Z.X - X.Z) / (4 * w), Z = (X.Y - Y.X) / (4 * w) } end
    local x = math.sqrt(math.max(1e-12, 1 + X.X - Y.Y - Z.Z)) / 2
    return { W = (Y.Z - Z.Y) / (4 * x), X = x, Y = (Y.X + X.Y) / (4 * x), Z = (Z.X + X.Z) / (4 * x) }
end
local turns = { facing(G.v(-1, 0, 0), G.v(0, 0, 1)), facing(G.v(0, -1, 0), lean) }
local slotName = { ToString = function() return "RailSlotOne" end }
for i, a in ipairs(posts) do
    a.state = 2 -- en la mochila hasta que toque probar los raíles
    a.GetMotionState = function() return a.state end
    comps[i] = obj({ GetSlotTransform = function() return { Translation = a.pos, Rotation = turns[i] } end, GetOwner = function() return a end, HandlePickedUp = function() for k in pairs(conns) do conns[k] = nil end end })
    comps[i].HandleDropped = function()
        if G.dist(posts[1].pos, posts[2].pos) > 5000 then return end
        local d = G.sub(posts[1].pos, posts[2].pos)
        native:SetStartAndEnd(posts[2].pos, d, posts[1].pos, d)
        conns[1] = { ConnectionId = 21, bIsIndicator = false, PostOneSlot = { Component = comps[2], SlotName = slotName }, PostTwoSlot = { Component = comps[1], SlotName = slotName },
            PostOneSlotName = { ToString = tostring }, PostTwoSlotName = { ToString = tostring } }
        A.pos, A.sim = G.v(400, 0, 0), true -- el juego suelta y empuja el arco
        stub.s, stub.e = G.add(posts[2].pos, G.v(-300, 0, 0)), G.add(posts[2].pos, G.v(300, 0, 0))
        stub.st, stub.et = G.v(600, 0, 0), G.v(600, 0, 0)
    end
end
for _, c in ipairs(comps) do c.RailSlots = list({ { Component = c, SlotName = slotName } }) end
local car = actor("Vagon", G.v(1200, 0, 0))
cars = { car }
car.ReplicatedMovementData = { CurrentRailConnectionID = -1, DistanceFromTargetPost = 0 }
function FindAllOf(c)
    if c == "RailNetwork" then return { net } elseif c == "SplineMeshComponent" then return { native, stub } elseif c == "RailPostComponent" then return comps elseif c == "RailCarBase" then return cars end
    if c == "AstroPlanet" then return { pl[A], pl[B] } end
    if c == "VehicleBase" then return { rover } elseif c == "PlayController" then return { pc } elseif c == "PortalArch_C" then return { A, B, sample } elseif c == "GenericSelectorControlPanel_C" then return panels end
end
local classes = {}
function StaticFindObject(path)
    if path:match("TextRenderActor$") or path:match("RailCarBase$") or path:match("VtolItem$") or path:match("%.VehicleBase$") then
        classes[path] = classes[path] or obj({ path = path })
        return classes[path]
    end
    return statics
end
function LoadAsset() end
function RegisterHook(path, f) hooks[path:match(":(.*)")] = f end
function FName(s) return s end
function FText(s) return s end
function ExecuteInGameThread(f) f() end
function RegisterKeyBind(k, f) keys[k] = f end
function LoopInGameThreadAfterFrames(_, f) tick = f end
Key = setmetatable({}, { __index = function(_, k) return k end })
local lines, realprint, realopen = {}, print, io.open
print = function(s) lines[#lines + 1] = s end
local disk = {}
io.open = function(path, mode)
    if not path:match("PortalArch.log$") and not path:match("links.lua$") and not path:match("channels.lua$") and not path:match("moves.lua$") then return realopen(path, mode) end
    if mode == "r" then if not disk[path] then return nil end; return { read = function() return disk[path] end, close = function() end } end
    return { write = function(_, ...) if path:match("%.lua$") then disk[path] = table.concat({ ... }) end end, close = function() end }
end
local clock = 0
os.clock = function() return clock end
local function step(k) for _ = 1, k or 1 do clock = clock + 0.016; tick() end end
local function check(c, what) if not c then realprint(table.concat(lines)); error(what, 2) end end

dofile(ROOT .. "Scripts/main.lua")
clock = 5; step(); clock = clock + 2; step()
check(#spawned == 0, "sin canal no crea portales")
check(#extras == 2, "un rótulo por arco y ninguno en la muestra del catálogo, hay " .. #extras)
check(panel.DisplayWidgetClass, "configura el panel")
clock = clock + 2; step(); clock = clock + 2; step()
check(A.lock.REP_LockdownEnabled and B.lock.REP_LockdownEnabled, "se fijan solos al quedar apoyados")
hooks.PressBigButton({ get = function() return panel end })
clock = clock + 5; step(); clock = clock + 5; step()
check(not A.lock.REP_LockdownEnabled, "el botón grande lo suelta y no se vuelve a fijar solo")
A.state = 1; clock = clock + 3; step(); A.state = 3
clock = clock + 3; step(); clock = clock + 3; step()
check(A.lock.REP_LockdownEnabled, "se fija al colocarlo de nuevo")
local sign
for _, a in ipairs(extras) do
    if G.dist(a.pos, A.pos) < 2000 then sign = a end
end
check(sign.text == "--", "rótulo sin canal")
hooks.OnNavigateRightBP({ get = function() return panel end })
check(sign.text == "01" and math.abs(A.ItemComponent.StartingAmount - 1.001) < 1e-9, "la flecha del panel cambia el canal y lo guarda")
hooks.OnNavigateLeftBP({ get = function() return panel end })
hooks.OnNavigateLeftBP({ get = function() return panel end })
check(sign.text == "99", "da la vuelta")
hooks.OnNavigateRightBP({ get = function() return panel end })
pawn.pos = G.v(500, 100, 50); keys.F7()
pawn.pos = G.v(1e6, 500, 50); keys.F7()
clock = clock + 1; pawn.pos = G.v(500, 100, 50); step(2)
check(panel.widget.ItemName == "CANAL 01", "la pantalla muestra el canal")
check(not panel.dead, "el panel sigue abierto al enlazar")
check(#spawned == 6, "dos portales con tres piezas cada uno, hay " .. #spawned)
check((calls.capture or 0) > 0, "dibuja la vista")
check(A.ClickableComponent.Unmovable, "fijado no se puede arrancar")
local far = pl[B]
check(far.chunk.vis and far.chunk.bVisibleInSceneCaptureOnly, "enseña el terreno del otro planeta solo a la cámara")
check(not far.cloud.bHidden, "y sus nubes")
do -- trozos que nacen mientras se enseña: uno suelto y otro colgado de uno que ya estaba
    local kids, base = far.PlanetaryVoxelVolume.AttachChildren, far.chunk
    local new, deep = { vis = false }, { vis = false }
    for _, c in ipairs({ new, deep }) do
        c.IsValid, c.IsA, c.AttachChildren = function() return true end, function() return true end, {}
        c.SetVisibleInSceneCaptureOnly = function(_, on) c.bVisibleInSceneCaptureOnly = on end
    end
    kids[#kids + 1] = new
    base.AttachChildren[#base.AttachChildren + 1] = deep
    step(120)
    check(new.bVisibleInSceneCaptureOnly and new.vis and deep.bVisibleInSceneCaptureOnly, "los trozos nuevos también")
    table.remove(kids); table.remove(base.AttachChildren)
end
check(not pl[A].chunk.bVisibleInSceneCaptureOnly, "sin tocar el planeta del jugador")
onShot = function() calls.sky = far.sky.at.Z end
step(); onShot = nil
check(calls.sky == -5e4 and far.sky.at.Z == 9, "el cielo se mueve solo para la foto")
check(calls.anchor == true, "fija el terreno del destino")
check(spawned[1].collision == 0, "abierto para quien viene de frente")

ready = false; step()
check(spawned[1].collision == 3, "cerrado si no hay suelo al otro lado")
pawn.pos = G.v(-20, 100, 50); step()
check(pawn.pos.X == -20, "no teletransporta sin suelo")
ready = true
pawn.pos = G.v(-800, 100, 50); step()
check(spawned[1].collision == 3, "la espalda es sólida")
pawn.pos = G.v(300, 100, 50); step()
check(pawn.pos.X == 300, "desde detrás no teletransporta")

pawn.pos = G.v(-10, 100, 50); step()
check(math.abs(pawn.pos.X - 1e6 - 100) < 1e-3 and math.abs(pawn.pos.Y - 10) < 1e-3, "aparece delante de B")
check(math.abs(pawn.AstroMovementComponent.Velocity.Y - 600) < 1e-3, "conserva la velocidad hacia fuera")
check(calls.body == pl[B], "cambia de planeta")
check(far.chunk.vis and not far.chunk.bVisibleInSceneCaptureOnly, "al cruzar, el suelo nuevo se ve al momento")
pl[A].IsLocallyVisible, pl[B].IsLocallyVisible = false, true
pl[A].PlanetaryVoxelVolume:SetVisibility(false) -- el juego oculta el planeta que se deja
step(3)
check(pawn.pos.X > 9e5, "no rebota")
local function drive(x)
    rover.pos = G.v(x, 100, 50); rover.rootBody.pos = rover.pos
    for i, w in ipairs(wheels) do w.pos = G.add(rover.pos, offs[i]) end
end
pawn.pos = G.v(500, 500, 50); clock = clock + 3; drive(600); step(2); drive(-10); step()
check(math.abs(rover.pos.X - 1e6 - 100) < 1e-3 and math.abs(rover.pos.Y - 10) < 1e-3, "el rover sale por B")
for _, w in ipairs(wheels) do
    check(math.abs(G.dist(w.pos, rover.pos) - math.sqrt(300 ^ 2 + 200 ^ 2)) < 1e-3, "las ruedas viajan con el chasis")
    check(math.abs(w.vel.Y - 900) < 1e-3, "las ruedas conservan la velocidad")
end
drive(9e5); clock = clock + 5; step()
posts[1].state, posts[2].state = 1, 3; clock = clock + 1.1; step()
local g1, g2 = spawned[#spawned - 1], spawned[#spawned]
check(not g1.dead and not g2.dead and G.dist(g2.pos, G.v(1e6, 0, 0)) < 200, "con un poste en la mano enseña la vía a los dos lados")
check(calls.tint == 1, "color de válida")
posts[1].pos = G.v(3300, 0, 0); step(3); check(calls.tint == 2, "color de larga")
posts[1].pos = G.v(4200, 0, 0); step(3); check(calls.tint == 3, "color de demasiado lejos")
posts[1].pos = G.v(1200, 0, 0); step(3); check(calls.tint == 1 and not g1.dead, "vuelve a valer sin rehacerla")
local before = #spawned
posts[1].state = 3 -- al soltarlo se une solo
for _ = 1, 150 do step() end
check(#conns == 1 and g1.dead == true and #spawned == before + 2, "unida en unos 2 s y sin guía")
local upB = native.up
check(math.abs(upB.Z) > 0.5, "la vía tiene un arriba")
for _ = 1, 500 do step() end
check(G.dist(A.pos, G.v(0, 0, 0)) < 1, "el arco no se queda desplazado")
check(G.dist(posts[2].pos, G.v(1e6, 1300, 0)) < 1, "el poste vuelve a su sitio")
check(not A.sim, "el arco queda fijo")
check(math.abs(stub.s.X - 1e6) < 1 and math.abs(stub.s.Y - 1300) < 301, "el tramo del poste vuelve con él")
check(net.RailDeformDefaultParams.Intensity == 7, "restaura la excavación")
check(#spawned == before + 2 and native.hidden, "dos trozos dibujados y malla nativa oculta")
check(G.dist(spawned[before + 1].pos, G.v(0, 0, 0)) < 1, "un trozo empieza en el plano de A")
check(G.dist(spawned[before + 2].pos, G.v(1e6, 1300, 0)) < 1, "el otro empieza en el poste de B")
car.ReplicatedMovementData.CurrentRailConnectionID = 21
car.pos = G.v(200, 0, 0); step()
check(car.pos.X == 200, "el vagón sigue en A antes del plano")
car.pos = G.v(-20, 0, 0); step()
check(math.abs(car.pos.X - 1e6) < 1e-3 and math.abs(car.pos.Y - 20) < 1e-3, "el vagón pasa a B")
check(G.dist(native.s, posts[2].pos) < 1, "la curva pasa al espacio de B")
check(G.dist(native.up, upB) > 0.05 and G.dot(native.up, lean) > 0.9, "y su arriba también: el vagón no sale tumbado")
car.pos = G.v(1e6, -20, 0); clock = clock + 1; step()
check(math.abs(car.pos.X - 20) < 1e-3, "y vuelve a A")
-- Al dejarlo en el poste de B, el juego puede girarlo con la curva que está en A: quedaría de lado.
do
    local r = require("state").paths[1]
    local a, b, rot = r.near.frame, r.near.other.frame, car.rot
    local x = G.dirFromLocal(a, G.sub(r.curve.e, r.curve.s)); x = G.mul(x, 1 / G.len(x))
    local u = G.dirFromLocal(a, r.twist.up); u = G.sub(u, G.mul(x, G.dot(u, x))); u = G.mul(u, 1 / G.len(u))
    local y = G.v(u.Y * x.Z - u.Z * x.Y, u.Z * x.X - u.X * x.Z, u.X * x.Y - u.Y * x.X)
    local function turned(q, want) local f, _, up = G.axes(q); local f2, _, up2 = G.axes(want); return G.dot(f, f2) > 0.999 and G.dot(up, up2) > 0.999 end
    local inA = G.rotator(x, y, u)
    local inB = G.mapRot(a, b, inA)
    check(not turned(inA, inB), "los dos portales no miran igual")
    local far = r.near.side == "a" and G.v(1e6, 1000, 0) or G.v(1200, 0, 0)
    car.pos, car.rot = far, inA; clock = clock + 1; step()
    check(turned(car.rot, inB) and G.dist(car.pos, far) < 1, "en el poste del otro lado se endereza sin moverse")
    step(5); check(turned(car.rot, inB), "y no se vuelve a girar")
    car.pos, car.rot = G.v(200, 0, 0), rot; r.rest = nil; clock = clock + 1; step(3)
end
-- Llamado sin nadie a bordo, el juego lo deja quieto y luego lo teletransporta: mientras, se le lleva por la vía.
do
    local r = require("state").paths[1]
    local d, power, long, old = car.ReplicatedMovementData, { CurrentAvailablePower = 4 }, 1, car.rot
    power.IsValid = function() return true end
    car.PowerComponents, car.MaxSpeed, car.AccelerationRate = list({ power }), 2500, 1.2
    car.GetCurrentCaravanLength = function() return long end
    d.movementState, d.CurrentDriver, d.CurrentSpeedMultiplier = 1, {}, 0
    local extra = actor("PosteAnterior"); extra.pos = G.v(1200, 5000, 0)
    local other = obj({ GetOwner = function() return extra end })
    local function hush() d.DesiredPath = {}; step() end
    local first, last = G.v(1200, 0, 0), G.v(1e6, 1300, 0)
    local function call(from, ends)
        hush(); car.pos = from; r.rest = nil; step()
        local l = {}
        for i, c in ipairs(ends) do l[i] = { Component = c, SlotName = "x" } end
        d.DistanceFromTargetPost = 2500
        for i = 1, #ends - 1 do
            local on = (ends[i] == other or ends[i + 1] == other) and 22 or 21
            if on == d.CurrentRailConnectionID then d.TargetSlot = { Component = ends[i + 1], SlotName = "x" } end
        end
        d.DesiredPath = setmetatable(list(l), { __len = function() return #l end })
    end
    -- Una vía normal que llega al poste de A.
    local plain = splineMesh()
    plain.s, plain.st, plain.e, plain.et, plain.up = G.v(1200, 5000, 0), G.v(0, -5000, 0), G.v(1200, 0, 0), G.v(0, -5000, 0), G.v(0, 0, 1)
    local locals = net.RailConnectionLocalData.ForEach
    net.RailConnectionLocalData.ForEach = function(_, f)
        for _, c in ipairs(conns) do f({ get = function() return c.ConnectionId end }, { get = function() return { Spline = c.ConnectionId == 22 and plain or native, CollisionMeshes = list({}) } end }) end
    end
    conns[2] = { ConnectionId = 22, bIsIndicator = false, PostOneSlot = { Component = other, SlotName = "x" }, PostTwoSlot = { Component = comps[1], SlotName = "x" } }
    for _, way in ipairs({ { first, last }, { last, first } }) do
        call(way[1], way[1] == first and { comps[1], comps[2] } or { comps[2], comps[1] })
        local prev, jumps, fast, crossed = way[1], 0, 0, 0
        for _ = 1, 175 do -- 2,8 s
            step()
            local gone = G.dist(car.pos, prev)
            if gone > 1e5 then crossed = crossed + 1 elseif gone > 60 then jumps = jumps + 1 end
            if gone < 1e5 then fast = math.max(fast, gone) end
            prev = car.pos
        end
        check(crossed == 1 and jumps == 0 and fast > 20, "rueda seguido y cruza una vez")
        check(G.dist(car.pos, way[2]) < 1 and d.DistanceFromTargetPost == 2500, "y llega a su poste antes de los 3 s")
        local x = G.axes(car.rot)
        local _, t = G.curve(r.curve, G.dist(G.toLocal(r.near.frame, G.dist(way[2], first) < 1 and first or G.mapPoint(r.near.other.frame, r.near.frame, last)), r.curve.s) < 1 and 0 or 1)
        local side = (way[2] == first) == (r.near.side == "a") and r.near or r.near.other
        local w = G.dirFromLocal(r.near.frame, t); if side ~= r.near then w = G.mapDir(r.near.frame, side.frame, w) end
        check(math.abs(G.dot(x, w)) / G.len(w) > 0.999, "derecho sobre la vía")
    end
    local function still(what) step(60); check(G.dist(car.pos, first) < 1, what) end
    d.CurrentRailConnectionID = 22; call(first, { comps[1], other }); still("si no pasa por el portal, es cosa del juego"); d.CurrentRailConnectionID = 21
    power.CurrentAvailablePower = 0; call(first, { comps[1], comps[2] }); still("sin energía no rueda"); power.CurrentAvailablePower = 4
    d.CurrentDriver = { pawn }; call(first, { comps[1], comps[2] }); still("con alguien a bordo lo mueve el juego"); d.CurrentDriver = {}
    call(first, { comps[1], comps[2] })
    for _ = 1, 60 do d.DistanceFromTargetPost = d.DistanceFromTargetPost - 5; step() end
    check(G.dist(car.pos, first) < 1, "si el juego ya lo mueve, no se toca")
    call(first, { comps[1], comps[2] }); step(60); d.CurrentDriver = { pawn }; step()
    check(d.DistanceFromTargetPost > 100 and d.DistanceFromTargetPost < 2400, "si alguien se sube a medio camino, el juego sigue desde ahí"); d.CurrentDriver = {}
    -- Viene lanzado de otro tramo y el juego lo congela al entrar en el del portal.
    call(first, { other, comps[1], comps[2] }); d.CurrentSpeedMultiplier = 1
    step(4); local early = car.pos; step(6)
    check(G.dist(car.pos, early) > 150, "sigue a la velocidad que traía")
    step(160); check(G.dist(car.pos, last) < 1, "y llega al poste del otro lado"); d.CurrentSpeedMultiplier = 0
    -- Congelado ya en el tramo anterior: rueda por los dos, y el salto que da el juego a los 3 s no se ve.
    d.CurrentRailConnectionID = 22; call(extra.pos, { other, comps[1], comps[2] })
    local prev, jumps, crossed = car.pos, 0, 0
    for i = 1, 330 do
        if i == 187 then onShot = function() if G.dist(car.pos, G.v(1200, 900, 0)) < 1 then jumps = jumps + 1 end end; car.pos = G.v(1200, 900, 0) end
        step(); onShot = nil
        local gone = G.dist(car.pos, prev)
        if gone > 1e5 then crossed = crossed + 1 elseif gone > 60 then jumps = jumps + 1 end
        prev = car.pos
    end
    check(jumps == 0 and crossed == 1, "por varios tramos rueda seguido y cruza una vez")
    check(G.dist(car.pos, last) < 1, "y llega al poste que llama antes de que lo ponga el juego")
    hush(); d.CurrentRailConnectionID = 21
    -- Un tren entero: la máquina detrás, dos vagones delante, ocupando los dos tramos. El camino solo lo lleva la cabeza.
    do
        local near, far = G.v(1200, 0, 0), {}
        local function wagon(name, y, dad)
            local w = actor(name, G.v(1200, y, 0), car.rot)
            w.ReplicatedMovementData = { CurrentRailConnectionID = 22, DistanceFromTargetPost = y, TargetSlot = { Component = comps[1], SlotName = "x" }, movementState = 1, CurrentDriver = {}, CurrentSpeedMultiplier = 0, DesiredPath = {} }
            w.PowerComponents, w.MaxSpeed, w.AccelerationRate = list({}), 2500, 1.2
            w.GetAttachParentActor = function() return dad end
            return w
        end
        hush(); d.CurrentRailConnectionID, d.TargetSlot, d.DistanceFromTargetPost, d.CurrentDriver = 22, { Component = comps[1], SlotName = "x" }, 2400, {}
        car.pos = G.v(1200, 2400, 0); r.rest = nil
        local mid = wagon("Medio", 1700, car); local head = wagon("Cabeza", 1000, mid)
        cars[2], cars[3] = mid, head; clock = clock + 3; step(3)
        head.ReplicatedMovementData.DesiredPath = setmetatable(list({ { Component = other }, { Component = comps[1] }, { Component = comps[2] } }), { __len = function() return 3 end })
        local crossed, jumps, prev, gaps = 0, 0, {}, 0
        for _ = 1, 260 do
            step()
            for i, c in ipairs(cars) do
                local gone = prev[i] and G.dist(c.pos, prev[i]) or 0
                if gone > 1e5 then crossed = crossed + 1 elseif gone > 60 then jumps = jumps + 1 end
                prev[i] = c.pos
            end
            local a, b = G.dist(car.pos, mid.pos), G.dist(mid.pos, head.pos)
            if a < 1e5 and (a > 710 or a < 450) or b < 1e5 and (b > 710 or b < 450) then gaps = gaps + 1 end
        end
        check(jumps == 0 and gaps == 0, "el tren rueda entero, sin saltos y sin separarse")
        check(G.dist(head.pos, last) < 1 and mid.pos.X > 9e5 and G.dist(mid.pos, last) < 760, "la cabeza llega a su poste y los demás quedan detrás")
        check(crossed >= 2, "y cada vagón cruza el portal")
        -- Con el jugador en la máquina, empujando hacia el otro planeta.
        head.ReplicatedMovementData.DesiredPath = {}; step(2)
        local chair, hang, set, home = actor("Asiento"), pawn.GetAttachParentActor, pawn.K2_SetActorLocation, pawn.pos
        chair.GetAttachParentActor = function() return car end
        pawn.GetAttachParentActor = function() return chair end
        pawn.RootComponent = { RelativeLocation = G.v(1, 2, 3) }
        local lent, back = nil, nil
        pawn.K2_SetActorLocation = function(_, p) lent = p; pawn.pos = p end
        pawn.K2_SetActorRelativeLocation = function(_, p) back = p; pawn.pos = home end
        car.pos, home = G.v(1200, 2400, 0), G.v(1200, 2400, 100); pawn.pos = home
        local ticks = {}
        pc.SetActorTickEnabled = function(_, on) ticks[#ticks + 1] = on end
        d.CurrentRailConnectionID, d.TargetSlot = 22, { Component = comps[1], SlotName = "x" }
        step(3)
        check(not lent, "mientras la máquina va a un poste de este lado, no hace falta")
        d.CurrentRailConnectionID, d.TargetSlot, d.DistanceFromTargetPost = 21, { Component = comps[2], SlotName = "x" }, 2100
        car.pos, home = G.v(1100, 0, 0), G.v(1100, 0, 100); pawn.pos = home
        step()
        check(lent and G.dist(lent, last) < 400 and ticks[#ticks] == false, "si va a uno del otro planeta, el juego calcula con el jugador junto a él, sin creer que ha cambiado de planeta")
        step()
        check(back and back.Y == 2 and G.dist(pawn.pos, home) < 1 and ticks[#ticks] == true, "y si falta el aviso, vuelve a su asiento al fotograma siguiente")
        pc.SetActorTickEnabled = nil
        for _, c in ipairs(cars) do c.ReplicatedMovementData.movementState = 0 end
        pawn.GetAttachParentActor, pawn.K2_SetActorLocation, pawn.pos = hang, set, first
        cars[2], cars[3] = nil, nil; d.movementState, d.CurrentRailConnectionID = 1, 21; step(2)
    end
    hush(); d.DesiredPath, d.movementState = nil, nil
    conns[2] = nil; net.RailConnectionLocalData.ForEach = locals
    car.pos, car.rot = G.v(200, 0, 0), old; r.rest = nil; clock = clock + 1; step(3)
end
-- Parado, el juego lo lleva de golpe a la otra punta (al sacar algo de él): vuelve a su sitio.
do
    local d, post = car.ReplicatedMovementData, comps[2]
    d.TargetSlot, d.DistanceFromTargetPost, d.bInvertRotation = { Component = post, SlotName = "x" }, 0, false
    d.CurrentRailConnectionID = -1; step(3); d.CurrentRailConnectionID = 21
    car.pos = G.v(1e6, 1000, 0); step(60)
    d.TargetSlot.Component, d.DistanceFromTargetPost = comps[1], 7
    car.pos = G.v(1200, 0, 0); step()
    check(G.dist(car.pos, G.v(1e6, 1000, 0)) < 1, "el vagón parado no se va al otro lado")
    check(d.TargetSlot.Component == post and d.DistanceFromTargetPost == 0, "y sigue apuntando a su poste")
    d.CurrentRailConnectionID = -1; step(1); d.CurrentRailConnectionID = 21
    car.pos = G.v(1200, 0, 0); step()
    check(car.pos.X == 1200, "si se quita y se pone en otro sitio, se queda donde se ponga")
    d.CurrentRailConnectionID = -1; step(3); d.CurrentRailConnectionID = 21
    car.pos = G.v(1e6, 1000, 0); step(60)
    d.DesiredPath = { 1, 2 }; step(60); d.DesiredPath = {}
    car.pos = G.v(1200, 0, 0); step()
    check(car.pos.X == 1200, "si lo han llamado desde el otro poste, se queda en él")
    step(120)
    car.pos = G.v(1e6, 1000, 0); step()
    check(car.pos.X == 1200, "pasada la llamada, la protección sigue")
    local hand = pawn.HeldItem
    pawn.HeldItem = car
    car.pos = G.v(700, 0, 0); step(3)
    check(car.pos.X == 700, "en la mano lo mueve el jugador")
    pawn.HeldItem = hand
    d.TargetSlot, d.CurrentRailConnectionID = nil, -1; step(3); d.CurrentRailConnectionID = 21
end
-- Un tren a medias: el vagón enganchado cuelga del primero y el juego los coloca juntos en cada frame.
car.pos = G.v(1200, 0, 0); clock = clock + 1; step()
local tail = actor("VagonCola", G.v(700, 0, 0))
tail.ReplicatedMovementData = { CurrentRailConnectionID = 21 }
tail.GetAttachParentActor = function() return car end
cars[2] = tail
local moveCar = car.K2_SetActorLocationAndRotation
car.K2_SetActorLocationAndRotation = function(_, p, r)
    local d = G.sub(p, car.pos)
    moveCar(_, p, r)
    tail.pos = G.add(tail.pos, d) -- lo que cuelga se va con él
end
local function native_(x) car.pos, tail.pos = G.v(x, 0, 0), G.v(x + 300, 0, 0) end -- el juego, sobre la curva de A
clock = clock + 3; step() -- vuelve a buscar vagones
native_(-20)
local timer = calls.timer
check(timer and timer.name == "ForceNetUpdate" and timer.loop, "pide un aviso para el mismo frame")
hooks.ForceNetUpdate({ get = function() return car end })
check(car.pos.X == -20, "el aviso de otro objeto no cuenta")
hooks.ForceNetUpdate({ get = function() return timer.who end })
check(math.abs(car.pos.X - 1e6) < 1e-3 and math.abs(car.pos.Y - 20) < 1e-3, "el primero ya está en B")
check(math.abs(tail.pos.X - 280) < 1e-3 and math.abs(tail.pos.Y) < 1e-3, "el segundo sigue en A")
clock = clock + 1; step()
check(G.dist(native.s, posts[2].pos) < 1, "la curva se va con el vagón que manda")
check(math.abs(tail.pos.X - 280) < 1e-3, "sin mover al segundo")
car.pos, tail.pos = G.v(1e6, 320, 0), G.v(1e6, 20, 0); hooks.ForceNetUpdate({ get = function() return calls.timer.who end })
check(math.abs(tail.pos.X - 1e6) < 1e-3 and math.abs(tail.pos.Y - 20) < 1e-3 and math.abs(car.pos.Y - 320) < 1e-3, "y al final están los dos en B")
cars[2] = nil
A.sim, A.bIsAttachedToTerrain = true, false; step()
check(spawned[1].collision == 0, "con el arco suelto el panel no lo empuja")
A.sim, A.bIsAttachedToTerrain = false, true; step()
local had = A.ItemComponent.StartingAmount
hooks.OnNavigateRightBP({ get = function() return panel end })
check(A.ItemComponent.StartingAmount == had, "con una vía puesta no cambia de canal")
hooks.PressBigButton({ get = function() return panel end })
check(A.lock.REP_LockdownEnabled, "con una vía puesta no se suelta")
local kept = conns[1]
conns[1] = nil; clock = clock + 3; step()
check(spawned[before + 1].dead and not native.hidden, "al quitar la vía se limpia")
-- Una partida anterior a quitarla: la unión existe y el mod no la tiene apuntada. Su malla tarda en salir.
local state_ = require("state")
conns[1], noMesh = kept, true; clock = clock + 3; step()
check(#state_.paths == 0, "sin malla todavía no la dibuja")
noMesh = false; clock = clock + 3; step()
check(#state_.paths == 1 and native.hidden, "la recupera cuando aparece")
hooks.OnNavigateRightBP({ get = function() return panel end })
check(A.ItemComponent.StartingAmount == had, "y vuelve a bloquear el canal")
conns[1] = nil; clock = clock + 3; step()
-- Unión cortada a medias: el poste y la excavación vuelven a su sitio.
for _, a in ipairs(posts) do a.state = 3 end
posts[1].pos = G.v(1250, 0, 0)
for _ = 1, 900 do if not state_.join then step() end end
check(state_.join and posts[2].pos.X < 5e5, "el poste está fuera de su sitio mientras se une")
check(net.MaxRailAttachDistance < 5000, "y no alcanza a otros postes de este lado")
local ghost = posts[2].pos
state_.abort(); for _, a in ipairs(posts) do a.state = 2 end
check(not state_.join and G.dist(posts[2].pos, G.v(1e6, 1300, 0)) < 1 and net.RailDeformDefaultParams.Intensity == 7 and net.MaxRailAttachDistance == 5000, "al cortarla todo vuelve a su sitio")
-- Si aun así se engancha a un vecino, se quita esa unión; si el vecino tiene otras, se respeta.
do
    local K, J = require("kinds"), require("joiner")
    local near, far, was = actor("Vecino", G.v(2500, 900, 0)), actor("Lejano", G.v(6000, 900, 0)), net.ReplicatedRailConnections
    local ups, downs = 0, 0
    local function post(a) return obj({ GetOwner = function() return a end, HandlePickedUp = function() ups = ups + 1 end, HandleDropped = function() downs = downs + 1 end }) end
    local function conn(id, x, y) return { ConnectionId = id, bIsIndicator = false, PostOneSlot = { Component = x, SlotName = slotName }, PostTwoSlot = { Component = y, SlotName = slotName } } end
    local pn, pf = post(near), post(far)
    local fake = { conn(1, comps[2], comps[1]), conn(2, comps[2], pn), conn(3, pn, pf) }
    net.ReplicatedRailConnections = { Items = list(fake) }
    check(J.unhook(K.byId.rail, net, posts[2], posts[1]) == true and ups == 0, "un vecino con otra vía no se toca")
    fake[3] = nil
    check(J.unhook(K.byId.rail, net, posts[2], posts[1]) == false and ups == 1, "un vecino suelto se desengancha")
    clock = clock + 1; step(2)
    check(downs == 1 and G.dist(near.pos, G.v(2500, 900, 0)) < 1, "y se queda donde estaba")
    net.ReplicatedRailConnections = was
end
-- Los dos postes con un tramo a su lado: al unirlos se coge uno, y su vecino lo acompaña para no perder ese tramo.
do
    local K, J, ST2 = require("kinds"), require("joiner"), require("state")
    for _, a in ipairs(posts) do a.state = 3 end
    local free = { ToString = function() return "RailSlotTwo" end }
    local home1 = posts[1].pos
    local side, other = actor("Vecino1", G.v(5000, 0, 0)), actor("Vecino2", G.v(1e6, 5000, 0))
    local cs, co = obj({ GetOwner = function() return side end }), obj({ GetOwner = function() return other end })
    local function conn(id, x, y) return { ConnectionId = id, bIsIndicator = false, PostOneSlot = { Component = x, SlotName = free }, PostTwoSlot = { Component = y, SlotName = free } } end
    conns[1], conns[2] = conn(31, comps[1], cs), conn(32, comps[2], co)
    local dropped2, picked, bothHere = {}, {}, nil
    local stops, shown2 = {}, {}
    net.StopperMeshes = obj({ GetInstanceCount = function() return #stops end,
        GetInstanceTransform = function(_, i, out) out.Translation, out.Rotation, out.Scale3D = stops[i + 1], { X = 0, Y = 0, Z = 0, W = 1 }, G.v(1, 1, 1) end,
        UpdateInstanceTransform = function(_, i, t) stops[i + 1] = t.Translation end })
    local hide0 = native.SetHiddenInGame
    native.SetHiddenInGame = function(c, h) hide0(c, h); shown2[#shown2 + 1] = h end
    local keep = { comps[1].HandleDropped, comps[1].HandlePickedUp, comps[2].HandleDropped, comps[2].HandlePickedUp }
    for i = 1, 2 do
        comps[i].HandlePickedUp = function() picked[#picked + 1] = i; for k = #conns, 1, -1 do if conns[k].ConnectionId == 30 + i then table.remove(conns, k) end end end
        comps[i].HandleDropped = function()
            dropped2[#dropped2 + 1] = i
            local mate = i == 1 and side or other
            if #dropped2 == 1 then
                stops[1] = G.add(mate.pos, G.v(0, 0, 300)) -- el juego dibuja aquí el tope del vecino
                bothHere = G.dist(posts[1].pos, posts[2].pos) < 5000 and G.dist(posts[i].pos, mate.pos) < 5000
                native:SetStartAndEnd(posts[2].pos, G.v(1, 0, 0), posts[1].pos, G.v(1, 0, 0))
                conns[#conns + 1] = conn(41, comps[2], comps[1]); conns[#conns].PostOneSlot.SlotName, conns[#conns].PostTwoSlot.SlotName = slotName, slotName
                conns[#conns + 1] = conn(42, comps[i], i == 1 and cs or co)
            end
        end
    end
    local p1 = ST2.portals[1].side == "a" and ST2.portals[1] or ST2.portals[2]
    p1.link.rails = nil
    -- Un vagón en el tramo del poste B: se coge el A. Si hay vagones en los dos, se espera.
    local railCars = cars
    local function wagon(id) local w = actor("V" .. id, G.v(0, 0, 0)); w.ReplicatedMovementData = { CurrentRailConnectionID = id }; w.GetAttachParentActor = function() return nil end; return w end
    cars = { wagon(31), wagon(32) }
    check(J.unite(pc, K.byId.rail, p1) == "ocupado" and #picked == 0 and not ST2.join, "con vagones en los dos tramos espera")
    cars = { wagon(32) }
    J.unite(pc, K.byId.rail, p1)
    check(picked[1] == 1 and #picked == 1, "coge el del tramo vacío")
    for _ = 1, 400 do if ST2.join then step() end end
    check(bothHere, "su vecino está con él al unirse")
    check(G.dist(stops[1], side.pos) < 400, "el tope del vecino vuelve con él")
    check(shown2[1] == true, "y su tramo no se enseña mientras está fuera de sitio")
    net.StopperMeshes, native.SetHiddenInGame = nil, hide0
    check(G.dist(side.pos, G.v(5000, 0, 0)) < 1 and G.dist(posts[1].pos, home1) < 1 and #dropped2 == 2, "y los dos vuelven a su sitio")
    local ids = {}; for _, c in ipairs(conns) do ids[c.ConnectionId] = true end
    check(ids[41] and ids[42] and ids[32], "quedan la del portal y los dos tramos")
    cars = railCars
    for k in pairs(conns) do conns[k] = nil end
    comps[1].HandleDropped, comps[1].HandlePickedUp, comps[2].HandleDropped, comps[2].HandlePickedUp = table.unpack(keep)
    clock = clock + 3; step(2)
    for _, a in ipairs(posts) do a.state = 2 end
end
conns[1] = nil; clock = clock + 3; step()
posts[2].pos, state_.born = ghost, clock; clock = clock + 3; step()
check(G.dist(posts[2].pos, G.v(1e6, 1300, 0)) < 1, "si la partida se guardó así, se repara al entrar")
posts[1].pos = G.v(1200, 0, 0); conns[1] = nil; A.pos, A.sim = G.v(0, 0, 0), false; clock = clock + 3; step(2)

-- Andamio: igual que la vía, pero se pisa.
for _, a in ipairs(posts) do a.state = 2 end
local deck = splineMesh()
deck.collision = 3
deck.SetCollisionEnabled = function(_, v) deck.collision = v end
deck.GetCollisionEnabled = function() return deck.collision end
deck.GetCollisionProfileName = function() return { ToString = function() return "Pasarela" end } end
deck.GetStartRoll, deck.GetEndRoll = function() return 0 end, function() return 0 end
local walks, decks = { actor("AndamioA", G.v(1500, 0, 0)), actor("AndamioB", G.v(1e6, 1500, 0)) }, {}
local walkNet = obj({ SplineConnections = list(decks), SplineDeformDefaultParams = { Intensity = 5 }, MinSplineAttachDistance = 500, MaxSplineAttachDistance = 5000,
    SplineAttachMaxAngleDegrees = 120, PercentageOfMaxDistanceToShowGoodIndicator = 0.75, InstancedStopperMap = { ForEach = function() end },
    ConnectionIndicatorColors = tone(1), ConnectionIndicatorColorsOptimal = tone(2), ConnectionIndicatorColorsInvalid = tone(3) })
walkNet.SplineConnectionLocalData = { ForEach = function(_, f)
    for _, c in ipairs(decks) do f({ get = function() return c.ConnectionId end }, { get = function() return { Spline = deck } end }) end
end }
local feet = {}
for i, a in ipairs(walks) do
    a.state = 3
    a.GetMotionState = function() return a.state end
    feet[i] = obj({ GetSlotTransform = function() return { Translation = a.pos, Rotation = turns[i] } end, GetOwner = function() return a end })
    feet[i].HandleDropped = function()
        if G.dist(walks[1].pos, walks[2].pos) > 5000 then return end
        local d = G.sub(walks[2].pos, walks[1].pos)
        deck:SetStartAndEnd(walks[1].pos, d, walks[2].pos, d)
        decks[1] = { ConnectionId = 21, bIsIndicator = false, SlotOne = { Component = feet[1], SlotName = slotName }, SlotTwo = { Component = feet[2], SlotName = slotName } }
    end
    feet[i].SplineSlots = list({ { Component = feet[i], SlotName = slotName } })
end
local base = FindAllOf
FindAllOf = function(c)
    if c == "SplineNetwork" then return { walkNet } elseif c == "SplinePost" then return feet end
    return base(c)
end
before = #spawned
for _ = 1, 450 do step() end
check(#decks == 1 and #spawned == before + 6, "el andamio se une: guía, dos trozos y dos suelos, hay " .. #spawned - before)
local made = {}
for i = before + 3, before + 6 do made[#made + 1] = spawned[i].parts[1] end
check(made[1].collision == 3 and made[2].collision == 3, "los trozos se pueden pisar")
check(deck.hidden and deck.collision == 0, "la pasarela del juego no se ve ni estorba")
check(made[3].shown == false and made[4].shown == false, "el suelo de apoyo es invisible")
check(G.toLocal({ O = G.v(0, 0, 0), F = G.v(1, 0, 0), R = G.v(0, 1, 0), U = G.v(0, 0, 1) }, G.add(spawned[before + 5].pos, made[3].e)).X < -500, "y sigue por detrás del plano")
check(walkNet.SplineDeformDefaultParams.Intensity == 5, "restaura la excavación del andamio")
pawn.pos = G.v(3000, 3000, 50); step(2)
check(made[3].collision == 0, "nadie cruzando: detrás del portal no hay suelo invisible")
pawn.pos = G.v(500, 100, 50); step(2)
check(made[3].collision == 3, "al acercarse alguien, sí")
hooks.OnNavigateRightBP({ get = function() return panel end })
check(A.ItemComponent.StartingAmount == had, "con un andamio no cambia de canal")
decks[1] = nil; clock = clock + 3; step()
check(spawned[before + 3].dead and spawned[before + 5].dead, "al quitar el andamio se limpia todo")
for _, a in ipairs(walks) do a.state = 2 end

-- Anclajes: el juego solo los une de cerca y corta el cable al alejarlos.
local pins, comps2, edges, cable = { actor("AnclajeA", G.v(1000, 0, 100)), actor("AnclajeB", G.v(1e6, 800, 100)) }, {}, {}, obj({ vis = true })
cable.IsVisible = function() return cable.vis end
cable.SetVisibility = function(_, v) cable.vis = v end
cable.GetMaterial = function() return obj() end
local tg = obj({ BreakDistance = 2550, SegmentLength = 200, SegmentScale = 1 })
local joined = {}
for i, a in ipairs(pins) do
    a.GetMotionState = function() return a.state or 3 end
    local slot = obj({ GetSlotTransform = function() return { Translation = a.pos } end })
    comps2[i] = obj({ Placed = true, Placing = false, GetOwner = function() return a end,
        AttachComponent = obj({ TetherAttachDistance = 2500, Slot = { Component = slot, SlotName = "x" }, ConnectedTetherPosts = { ForEach = function(_, f)
            if joined[1] then f(1, { get = function() return comps2[3 - i].AttachComponent end }) end
        end } }) })
    comps2[i].AttachTethers = function()
        if G.dist(pins[1].pos, pins[2].pos) < 2500 then
            joined[1] = true
            edges[1] = { Edge = { A = comps2[1].AttachComponent, B = comps2[2].AttachComponent }, View = { MeshComponent = cable } }
        end
    end
    local move = a.K2_SetActorLocationAndRotation
    a.K2_SetActorLocationAndRotation = function(...)
        move(...)
        if G.dist(pins[1].pos, pins[2].pos) > tg.BreakDistance then joined[1], edges[1] = nil, nil end
    end
end
local before2 = FindAllOf
FindAllOf = function(c)
    if c == "TetherPostComponent" then return comps2 elseif c == "TetherManager" then return { obj({ repState = { StableEdgeArray = list(edges) } }) } end
    return before2(c)
end
local find2 = StaticFindObject
StaticFindObject = function(p) if p:match("TetherGlobals") then return tg end return find2(p) end
before = #spawned
pins[1].state = 1; clock = clock + 1; step(20)
check(not joined[1] and #spawned == before + 2, "con el anclaje en la mano enseña el cable")
pins[1].state = 3; clock = clock + 1
for _ = 1, 60 do step() end
check(joined[1], "al colocarlo se une a través del portal y no se corta al devolverlo")
check(G.dist(pins[2].pos, G.v(1e6, 800, 100)) < 1e-3 and tg.BreakDistance == 2550, "el anclaje y el límite del juego quedan como estaban")
check(spawned[before + 1].dead and #spawned == before + 4, "la guía se cambia por el cable")
check(not cable.vis, "el cable recto del juego no se ve")
local parts1, parts2 = spawned[before + 3].parts, spawned[before + 4].parts
check(#parts1 == 5 and #parts2 == 4, "trozos de tamaño normal, hay " .. #parts1 .. " y " .. #parts2)
hooks.OnNavigateRightBP({ get = function() return panel end })
check(A.ItemComponent.StartingAmount == had, "con un cable no cambia de canal")
joined[1], edges[1], comps2[1].Placed, pins[1].state = nil, nil, false, 2
clock = clock + 2; step(2)
check(spawned[before + 3].dead and cable.vis, "al quitar el anclaje se retira el cable")
-- Cables: con el enchufe en la mano y apuntando por el portal se enseña y al soltar se conecta.
local function slotName2(s) return { ToString = function() return s end } end
local class = obj({ name = "PowerCable" })
local cdo = { BreakDistance = 1300 }
class.GetCDO = function() return cdo end
local wires, sockets, brains, plugged = {}, {}, {}, 0
local function socket(a, slot)
    local c = obj({ GetOwner = function() return a end, GetSlotTransform = function() return { Translation = a.pos } end })
    c.Slots = list({ { Name = slotName2(slot), ConnectionClass = class } })
    sockets[#sockets + 1] = c
    return c
end
local ends = { actor("PlataformaA", G.v(600, 0, 100)), actor("PlataformaB", G.v(1e6, 500, 100)) }
local plugA, plugB = socket(ends[1], "Salida"), socket(ends[2], "Entrada")
local function wireMesh()
    local c = obj({ vis = true, StaticMesh = obj(), GetForwardAxis = function() return 0 end, GetNumMaterials = function() return 2 end, GetStartScale = function() return { X = 1, Y = 1 } end, mats = { [0] = obj(), obj() } })
    c.GetMaterial = function(_, i) return c.mats[i] end
    c.IsVisible = function() return c.vis end
    c.SetVisibility = function(_, v) c.vis = v end
    return c
end
local function conn(from, to, t)
    local c = obj({ IsIndicator = false, UsePhysicsConstraint = false, CanConnectSlots = true, Built = to ~= nil, BreakDistance = 1300, ComponentBreakDistance = 0,
        SourceSlot = { Component = from, SlotName = slotName2("Salida") }, TargetSlot = { Component = to or false, SlotName = slotName2("Entrada") }, ConnectedComponent = false,
        m_replicationData = { Destroying = false, bIsRetracting = false }, DestroyTimer = { Handle = 0 }, SegmentScale = 0.25, SplineMeshComponent = wireMesh(), SegmentComponent = false })
    c.TargetPoint = obj({ K2_GetComponentLocation = function() return c.tip end })
    c.GetClass = function() return class end
    c.IsA = function() return c.wire or false end
    c.CanConnect = function(_, r) return c.BreakDistance > 1e6 and r.Component == plugB end
    c.BreakImmediately = function() c.dead = true end
    for k, v in pairs(t or {}) do c[k] = v end
    wires[#wires + 1] = c
    return c
end
statics.MakeConnection = function(_, a, b, k)
    check(cdo.BreakDistance > 1e6 and k == class, "se crea sin límite de distancia")
    plugged = plugged + 1
    return conn(a.Component, b.Component)
end
local before3 = FindAllOf
FindAllOf = function(c)
    if c == "SlotConnection" then return wires elseif c == "SlotsComponent" then return sockets elseif c == "ActuatorComponent" then return brains end
    return before3(c)
end
pawn.pos = G.v(600, 0, 50)
-- El enchufe se dibuja por encima del cursor y no pasa del largo del cable: no indica a dónde se apunta.
local looking
local function aim(c, at)
    looking = at
    c.tip = G.add(pawn.pos, G.v(0, 900, 400))
end
pc.GetCursorVector = function(_, o, d)
    local eye = G.add(pawn.pos, G.v(300, 0, 200))
    local r = G.sub(looking, eye)
    o.X, o.Y, o.Z = eye.X, eye.Y, eye.Z
    d.X, d.Y, d.Z = r.X / G.len(r), r.Y / G.len(r), r.Z / G.len(r)
    return true
end
local seen = G.v(-500, 0, 100) -- la toma de B tal como se ve por el portal
before = #spawned
local hitch = conn(plugA, nil, { UsePhysicsConstraint = true }); aim(hitch, seen)
clock = clock + 3; step(30)
check(#spawned == before, "el enganche de un vehículo no se ofrece")
hitch.dead = true
local breath = conn(socket(pawn, "Oxigeno")); aim(breath, seen) -- el oxígeno del jugador, siempre a medias
local hand = conn(plugA); aim(hand, G.v(600, 3000, 100))
clock = clock + 3; step(30)
check(#spawned == before, "sin apuntar a la toma no hay guía")
-- Más cerca de la toma que del centro de la mirada: cuenta dónde da el cursor al otro lado.
statics.LineTraceSingle = function(_, _, from, to, _, _, _, _, hit)
    if from.X < 5e5 then return false end
    hit.ImpactPoint = G.v(1e6 + 250, 500, 100)
    return true
end
aim(hand, G.v(-900, 550, 100)); step(3)
check(#spawned == before + 2, "vale con apuntar al objeto aunque la toma quede a un lado")
statics.LineTraceSingle = nil
aim(hand, G.v(600, 3000, 100)); step(40)
check(spawned[before + 1].dead and hand.SplineMeshComponent.vis, "al apartar el cursor se quita la guía y vuelve el cable del juego")
before = #spawned
aim(hand, seen); step(3)
check(not hand.SplineMeshComponent.vis, "con la guía no se ve el cable que se va por detrás del arco")
check(#spawned == before + 2 and hand.BreakDistance == 1300, "apuntando enseña el cable y no toca el límite del que está en la mano")
hand.m_replicationData.bIsRetracting = true; step()
check(not spawned[before + 1].dead, "la guía aguanta hasta que está el cable definitivo")
step(60)
check(plugged == 1 and hand.dead and cdo.BreakDistance == 1300, "al soltarlo se conecta y el límite general queda como estaba")
clock = clock + 1.1; step(2)
local put = wires[#wires]
check(put.BreakDistance > 1e6 and spawned[before + 1].dead and not put.SplineMeshComponent.vis, "no se corta, sin guía y sin la malla recta del juego")
check(#spawned == before + 4, "dos trozos de cable, hay " .. #spawned - before)
local lit = spawned[before + 3].parts[1]
check(lit.mats[1] == put.SplineMeshComponent.mats[1], "la capa de la energía también se copia")
put.SplineMeshComponent.mats[1] = obj(); clock = clock + 1.1; step(2)
check(lit.mats[1] == put.SplineMeshComponent.mats[1], "y sigue a la del juego cuando cambia")
local function stored() for _, t in pairs(disk) do if t:match("cables=") then return true end end return false end
check(stored(), "el cable queda guardado")
hooks.OnNavigateRightBP({ get = function() return panel end })
check(A.ItemComponent.StartingAmount == had, "con un cable eléctrico no cambia de canal")
require("cables").drop() -- como al cargar la partida: el juego ya lo ha cortado
check(put.SplineMeshComponent.vis, "al soltar el portal devuelve la malla del juego")
put.dead = true; clock = clock + 1.1; step(2)
check(plugged == 2 and stored(), "al cargar lo vuelve a conectar")
local socks = sockets
for i = 1, 7 do -- rehacer portales muchas veces, con las tomas tardando en cargar
    require("cables").drop(); wires[#wires].dead = true; sockets = {}
    for _ = 1, 40 do clock = clock + 0.5; step() end
    check(plugged == 1 + i and stored(), "sin tomas espera y no lo olvida")
    sockets = socks; clock = clock + 61; step(2)
    check(plugged == 2 + i, "y lo repone al aparecer, vez " .. i)
end
wires[#wires].dead = true; clock = clock + 1.1; step(2); clock = clock + 1.1; step(2)
check(plugged == 9 and not stored(), "si lo desconecta el jugador no vuelve")
for _, a in ipairs({ table.unpack(spawned, before + 1) }) do check(a.dead, "no quedan trozos de cable") end
-- Un cable que nace al otro lado y se trae a una toma de este.
local back = conn(plugB)
back.CanConnect = function(_, r) return back.BreakDistance > 1e6 and r.Component == plugA end
before = #spawned
aim(back, G.v(600, 3000, 100)); clock = clock + 3; step(3)
check(#spawned == before, "sin apuntar a la toma de este lado no hay guía")
aim(back, ends[1].pos); clock = clock + 1; step(3)
check(#spawned == before + 2, "un cable del otro lado se ofrece a la toma de este")
back.dead = true; clock = clock + 1; step(3)
check(plugged == 9, "si no se suelta no conecta")

-- Automatización: el cable de la mano es el que se termina, justo al soltarlo.
local auto = conn(plugA, nil, { wire = true, BreakDistance = 3000, ComponentBreakDistance = 3000 })
auto.MakeComponentConnection = function(_, c) auto.made = c; auto.dead = true end
local links = {}
local function brain(a, t)
    brains[#brains + 1] = obj({ GetOwner = function() return a end, Connections = { Connectors = list(t) }, CableMeshes = wireMesh() })
    return brains[#brains]
end
local source = brain(ends[1], links)
brain(ends[2], {})
aim(auto, seen); clock = clock + 3; step(3)
hooks.ServerReleaseCable({ get = function() return auto end })
check(auto.made == ends[2].StaticMeshComponent, "conecta el botón con el objeto del otro lado")
ends[2].StaticMeshComponent.GetOwner = function() return ends[2] end
links[1] = { bInUse = true, TargetComponent = ends[2].StaticMeshComponent }
before = #spawned
clock = clock + 1.1; step(2)
check(#spawned == before + 2 and not source.CableMeshes.vis, "dibuja el cable de automatización")
hooks.OnNavigateRightBP({ get = function() return panel end })
check(A.ItemComponent.StartingAmount == had, "con un cable de automatización no cambia de canal")
pawn.pos = G.v(1e6, 500, 50); clock = clock + 1.1; step(2); clock = clock + 1.1; step(2)
check(#require("state").cables == 1 and not source.CableMeshes.vis, "desde el otro lado se sigue viendo y vigilando")
pawn.pos = G.v(600, 0, 50); clock = clock + 1.1; step(2)
links[1] = nil; clock = clock + 1.1; step(2)
check(spawned[before + 1].dead and source.CableMeshes.vis, "al quitarlo se limpia")
sockets, brains, wires = {}, {}, {}

-- Brazo automático: la zona de dejar cae detrás del portal y la de recoger, delante.
local arm = actor("Brazo", G.v(500, 0, 50))
local function zone(at)
    local c = obj({ RelativeLocation = G.sub(at, arm.pos), RelativeRotation = { Pitch = 0, Yaw = 0, Roll = 0 }, pos = at })
    c.K2_GetComponentLocation = function() return c.pos end
    c.K2_GetComponentRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end
    c.K2_SetWorldLocationAndRotation = function(_, p) c.pos = p end
    c.K2_SetRelativeLocationAndRotation = function(_, p) c.pos = G.add(arm.pos, p) end
    return c
end
arm.PickupCollider, arm.DropoffCollider = zone(G.v(1100, 0, 50)), zone(G.v(-100, 0, 50))
local before4 = FindAllOf
FindAllOf = function(c) if c == "AutoCrane" then return { arm } end return before4(c) end
clock = clock + 3; step(2)
check(G.dist(arm.DropoffCollider.pos, G.v(1e6, 100, 50)) < 1e-3, "la zona de dejar pasa al otro lado")
check(G.dist(arm.PickupCollider.pos, G.v(1100, 0, 50)) < 1e-3, "la de recoger no se toca")
arm.pos = G.v(500, 3000, 50); arm.PickupCollider.pos = G.v(1100, 3000, 50); clock = clock + 1; step()
check(G.dist(arm.DropoffCollider.pos, G.v(-100, 3000, 50)) < 1e-3, "al apartar el brazo vuelve a su sitio")
arm.pos = G.v(500, 0, 50); arm.DropoffCollider.pos, arm.PickupCollider.pos = G.v(-100, 0, 50), G.v(1100, 0, 50); clock = clock + 1; step()
require("arms").drop()
check(G.dist(arm.DropoffCollider.pos, G.v(-100, 0, 50)) < 1e-3, "al separar los portales también")
FindAllOf = before4

-- Tractor con remolque: cruzan juntos y, si detrás de la salida hay una pared, salen más adelante.
local trailer = actor("Remolque", G.v(500, 100, 50), { Pitch = 0, Yaw = 180, Roll = 0 })
trailer.IsA = function() return true end
trailer.GetComponentByClass = function() return obj({ IsValid = function() return false end }) end
local before5 = FindAllOf
FindAllOf = function(c)
    if c == "SlotConnection" then
        local function owner(a) return { Component = obj({ GetOwner = function() return a end }), SlotName = "x" } end
        return { obj({ BreakDistance = 1000, SourceSlot = owner(rover), TargetSlot = owner(trailer) }) }
    end
    return before5(c)
end
for _, wall in ipairs({ false, true }) do
    statics.LineTraceSingle = function(_, _, a, b) return wall and b.Y < a.Y - 1 and math.abs(a.X - b.X) < 1 end
    pawn.pos = G.v(500, 500, 50); clock = clock + 5; drive(9e5); step(2)
    drive(300); trailer.pos = G.v(700, 100, 50); clock = clock + 3; step(2)
    drive(-10); trailer.pos = G.v(390, 100, 50); step()
    local gap = G.sub(rover.pos, trailer.pos)
    check(rover.pos.X > 9e5 and trailer.pos.X > 9e5, "cruzan los dos")
    check(math.abs(G.len(gap) - 400) < 1e-3, "y conservan la distancia del enganche")
    check(math.abs(trailer.pos.Y - (wall and 300 or -390)) < 1e-3, "remolque en y=" .. trailer.pos.Y)
end
statics.LineTraceSingle = nil
-- Convoy largo: el último aparece a más de 15 m por detrás de la salida y también tiene que poder pasar.
local ST, Rail, Vtol, Base = require("state"), StaticFindObject("/Script/Astro.RailCarBase"), StaticFindObject("/Script/Astro.VtolItem"), StaticFindObject("/Script/Astro.VehicleBase")
local function kindOf(...) local t = { ... }; return function(_, c) for _, x in ipairs(t) do if x == c then return true end end return false end end
trailer.IsA = kindOf(Base)
local before6 = FindAllOf
FindAllOf = function(c) if c == "VehicleBase" then return { rover, trailer } end return before6(c) end
pawn.pos = G.v(500, 500, 50); drive(9e5); clock = clock + 5; step(2)
drive(300); trailer.pos = G.v(2000, 100, 50); clock = clock + 3; step(2)
drive(-10); trailer.pos = G.v(1690, 100, 50); step()
check(trailer.pos.X > 9e5 and trailer.pos.Y < -1500, "el último sale lejos")
for y = -1600, 100, 100 do
    trailer.pos = G.v(1e6 + 100, y, 50); rover.pos = G.v(1e6 + 5000, 0, 50); pawn.pos = G.v(1e6 + 1300, 900, 50); step()
    for _, p in ipairs(ST.portals) do if p.arch == B then check(p.back.collision == 0, "la espalda no lo frena en y=" .. y) end end
end
-- Un remolque que recula en la salida no devuelve el convoy; si recula el primero, sí.
pawn.pos = G.v(500, 500, 50); drive(9e5); clock = clock + 5; step(2)
drive(300); trailer.pos = G.v(700, 100, 50); clock = clock + 3; step(2)
drive(-10); trailer.pos = G.v(390, 100, 50); step()
check(rover.pos.X > 9e5 and trailer.pos.Y < 0, "sale el tractor y el remolque queda detrás")
pawn.pos = G.v(1e6 + 600, 500, 50); rover.pos = G.v(1e6 + 100, 450, 50); trailer.pos = G.v(1e6 + 100, 40, 50); clock = clock + 0.5; step(2)
trailer.pos = G.v(1e6 + 100, -40, 50); step()
check(rover.pos.X > 9e5 and trailer.pos.X > 9e5, "el remolque recula y nadie vuelve")
for _, p in ipairs(ST.portals) do if p.arch == B then check(p.back.collision == 0, "y la espalda no lo frena") end end
rover.pos = G.v(1e6 + 100, 40, 50); trailer.pos = G.v(1e6 + 100, -360, 50); step()
rover.pos = G.v(1e6 + 100, -40, 50); trailer.pos = G.v(1e6 + 100, -440, 50); step()
check(rover.pos.X < 9e5 and trailer.pos.X < 9e5, "recula el tractor y vuelven los dos")
FindAllOf = before5

-- Avión: guarda su velocidad aparte. Y lo que se lleva en la mano pasa con quien lo lleva.
local plane = actor("VTOL", G.v(400, 0, 300))
plane.IsA = kindOf(Base, Vtol)
plane.MovementComponent = obj({ Velocity = G.v(-800, 0, 0) })
FindAllOf = function(c) if c == "VehicleBase" then return { plane } end return before5(c) end
pawn.pos = G.v(500, 500, 50); clock = clock + 5; step(2)
plane.pos = G.v(-20, 0, 300); step()
check(plane.pos.X > 9e5 and math.abs(plane.MovementComponent.Velocity.Y - 800) < 1e-3, "el avión sale volando hacia delante")
FindAllOf = before5
local thing = actor("EnLaMano", G.v(-200, 0, 100))
pawn.HeldItem = thing
pawn.pos = G.v(100, 0, 50); step(2); pawn.pos = G.v(-10, 0, 50); step()
check(pawn.pos.X > 9e5 and G.dist(thing.pos, G.v(1e6, 200, 100)) < 1e-3, "lo que lleva en la mano cruza con él")
thing.pos = G.v(-300, 0, 100); clock = clock + 1; step()
check(G.dist(thing.pos, G.v(1e6, 300, 100)) < 1e-3, "si el juego lo deja al otro lado, se trae")
pawn.HeldItem = nil

-- Objetos sueltos: los que ruedan cruzan; los quietos ni se miran.
local ball, rock = actor("Pelota", G.v(300, 0, 100)), actor("Piedra", G.v(300, 200, 100))
for _, a in ipairs({ ball, rock }) do a.GetMotionState = function() return 0 end; a.GetVelocity = function() return a == ball and G.v(-500, 0, 0) or G.v(0, 0, 0) end end
statics.SphereOverlapActors = function(_, _, at, r, _, _, _, out)
    for _, a in ipairs({ ball, rock }) do if G.dist(a.pos, at) < r then out[#out + 1] = { type = function() return "RemoteUnrealParam" end, get = function() return a end } end end
end
pawn.pos = G.v(500, 500, 50); clock = clock + 3; step(2)
check(#ST.loose == 1, "solo sigue al que se mueve")
ball.pos = G.v(-15, 0, 100); step()
check(G.dist(ball.pos, G.v(1e6, 15, 100)) < 1e-3, "la pelota cruza")
statics.SphereOverlapActors = nil; clock = clock + 1; step()

-- El cursor pasa por el portal: durante el cálculo del juego la cámara está a la salida y luego vuelve.
do
    local rig, tool = actor("Brazo de camara", G.v(0, 0, 0)), obj({ MaxDistance = 1500, SmallItemMaxDistance = 1200, MaxInteractionWidgetDistance = 900, ToolActive = obj(), PrimaryComponentTick = { TickGroup = 7 } })
    local pcm, comp = pc.PlayerCameraManager, pc.GetComponentByClass
    pcm.ViewTarget, pcm.PendingViewTarget = { Target = rig }, {}
    local pov = { Location = G.v(800, 0, 250), Rotation = { Pitch = -10, Yaw = 180, Roll = 0 } }
    pcm.CameraCachePrivate = { POV = pov }
    pc.GetComponentByClass = function() return tool end
    pc.GrabbedCable, pc.CachedMoveDirection, pc.CurrentCursorHit = false, G.v(0, 0, 0), { ImpactPoint = G.v(0, 0, 0) }
    local ground, block = G.v(1e6, 400, 0), false
    local channel
    statics.LineTraceSingle = function(_, _, from, to, ch, _, _, _, hit)
        channel = ch
        if from.X < 5e5 then hit.ImpactPoint = to; return block end
        if G.dist(from, ground) > G.dist(from, to) then return false end
        hit.ImpactPoint = ground
        return true
    end
    local function late() hooks.ForceNetUpdate({ get = function() return calls.timer.who end }) end
    pawn.pos = G.v(500, 0, 50); looking = G.v(-400, 0, 0)
    local item = actor("EnLaMano2", G.v(-100, 0, 100)); item.ToolMoveTier = 1
    pawn.HeldItem = item
    clock = clock + 3; step()
    check(pov.Location.X == 800, "sin avisos tardíos no toca la cámara")
    late(); step()
    local yaw = pov.Rotation.Yaw % 360
    check(pov.Location.X > 9e5 and math.abs(pov.Location.Y - 1) < 1 and math.abs(yaw - 90) < 1e-3, "la cámara sale por el otro portal mirando hacia fuera")
    check(pcm.PendingViewTarget.Target == rig and tool.MaxDistance > 9e5 and tool.MaxDistance < 1.1e6, "el alcance llega justo hasta allí")
    check(channel == 4, "mira por el canal del cursor del juego: el de visibilidad no ve los vagones")
    check(item.pos.X > 9e5, "lo que lleva en la mano pasa con el cursor")
    check(tool.PrimaryComponentTick.TickGroup == 0, "el cursor se calcula antes del aviso tardío")
    late()
    check(pov.Location.X == 800 and pov.Rotation.Yaw == 180 and tool.MaxDistance == 1500 and tool.SmallItemMaxDistance == 1200 and tool.PrimaryComponentTick.TickGroup == 7 and not pcm.PendingViewTarget.Target, "antes de dibujar todo vuelve a su sitio")
    local moves, put_ = 0, item.K2_SetActorLocationAndRotation
    item.K2_SetActorLocationAndRotation = function(...) moves = moves + 1; put_(...) end
    clock = clock + 1; step(); late(); check(item.pos.X > 9e5 and moves == 0, "sigue al otro lado mientras se apunta por el portal, sin ir y venir")
    looking = G.v(500, 3000, 0); step(); late()
    check(item.pos.X < 5e5, "al apartar el cursor vuelve a este lado")
    looking = G.v(-400, 0, 0)
    local function untouched(what) step(); check(pov.Location.X == 800 and tool.MaxDistance == 1500, what); late() end
    step(); late()
    pc.CachedMoveDirection = G.v(1, 0, 0); untouched("andando no se toca la cámara: torcería los controles"); pc.CachedMoveDirection = G.v(0, 0, 0)
    step(); late(); step(); check(tool.MaxDistance > 9e5, "y al parar vuelve"); late()
    pc.ToolActiveItem = obj(); untouched("con la herramienta de terreno tampoco"); pc.ToolActiveItem = nil
    pc.GrabbedCable = { IsValid = function() return true end, SourceSlot = { Component = obj({ GetOwner = function() return A end }) },
        PrimaryActorTick = { TickGroup = 5 }, AdaptiveTickComponent = obj({ FarTickDistance = 10000, NearTickDistance = 5000 }), Built = true,
        GetAddress = function() return -1 end, SetActorTickEnabled = function() end }
    untouched("ni con un cable de este lado, que ya tiene su guía")
    pc.GrabbedCable.SourceSlot.Component = obj({ GetOwner = function() return B end })
    step(); late(); step(); check(tool.MaxDistance > 9e5, "un cable que nace al otro lado lo lleva el juego")
    local far = pc.GrabbedCable
    check(far.PrimaryActorTick.TickGroup == 0 and far.AdaptiveTickComponent.FarTickDistance > 1e6, "se calcula con la cámara del otro lado y no se duerme"); late()
    check(far.PrimaryActorTick.TickGroup == 5, "y vuelve a su turno")
    local goal, tip = G.v(1e6, 300, 40), G.v(1e6, 100, 0)
    far.TargetSlot = { Component = obj({ GetSlotTransform = function() return { Translation = goal } end }) }
    far.SplineMeshComponent = obj({ GetEndPosition = function() return tip end, SetEndPosition = function(_, v) tip = v end })
    pc.GrabbedCable = false
    clock = clock + 6; step(); late()
    check(G.dist(tip, goal) < 1 and far.AdaptiveTickComponent.FarTickDistance == 10000, "al soltarlo el dibujo acaba en la toma y vuelve a dormirse")
    local peg = obj({ K2_GetComponentLocation = function() return G.v(1e6, 500, 100) end })
    local sign = obj({ AnchorReferenceComponent = peg })
    sign.SetCustomTooltipReferenceAnchor = function(_, c) sign.AnchorReferenceComponent = c end
    tool.CurrentFocusedTooltip = sign
    step(); late(); step()
    local mine = spawned[#spawned]
    check(sign.AnchorReferenceComponent == mine.StaticMeshComponent and G.dist(mine.pos, G.v(-500, 0, 100)) < 1e-3, "el cartel sale donde se ve el objeto por el portal")
    late(); looking = G.v(500, 3000, 0); step()
    check(sign.AnchorReferenceComponent == peg, "y al apartar el cursor recupera su sitio")
    tool.CurrentFocusedTooltip = nil; looking = G.v(-400, 0, 0); step(); late(); step(); late()
    block = true; untouched("si hay algo delante del portal, manda eso"); block = false
    ground = G.v(1e6, 1800, 0); untouched("más allá del alcance normal no llega"); ground = G.v(1e6, 400, 0)
    pcm.PendingViewTarget.Target = obj(); untouched("en un cambio de cámara no se mete"); pcm.PendingViewTarget.Target = nil
    late(); step(); late(); step()
    check(tool.MaxDistance > 9e5, "vuelve a activarse")
    pov.Location = G.v(810, 0, 250); looking = G.v(500, 3000, 0); step()
    check(tool.MaxDistance == 1500 and pov.Location.X == 810, "si faltó el aviso, se repara sin pisar la cámara nueva")
    looking = G.v(-400, 0, 0); step(); late(); step(); step()
    check(tool.MaxDistance == 1500, "tras un fotograma sin aviso, espera a que vuelva a llegar")
    local lens = require("state").shown.cam.CaptureComponent2D
    check(lens.CaptureSource == 8 and lens.PostProcessSettings.bOverride_ColorGradingIntensity and lens.PostProcessSettings.ColorGain.W == 1, "la vista lleva los contornos y no corrige el color dos veces")
    -- Se monta en algo del otro lado: el juego cambia de cámara en mitad del cálculo.
    pov.Location = G.v(800, 0, 250)
    late(); step(); late(); step()
    check(tool.MaxDistance > 9e5, "apunta al otro lado antes de montarse")
    local seatRig, view, turns = actor("Camara del vagon", G.v(1e6, 900, 300)), nil, 0
    pc.SetViewTargetWithBlend = function(_, t, blend) view = { t, blend } end
    pcm.PendingViewTarget.Target = seatRig
    seatRig.SetActorTickEnabled, seatRig.bAdoptTransitionSourceView = function(_, on) seatRig.on = on end, true
    local was, turn, hang = pawn.pos, pc.SetControlRotation, pawn.GetAttachParentActor
    pc.SetControlRotation = function() turns = turns + 1 end
    pawn.GetAttachParentActor = function() return car end
    local start_, pa_ = pawn.pos, nil
    for _, p in ipairs(require("state").portals) do if G.dist(start_, p.frame.O) < 5000 then pa_ = p end end
    late()
    local eye = view and view[1]
    check(eye and eye ~= rig and eye ~= seatRig and view[2] == 0 and not pcm.PendingViewTarget.Target, "primero se ve desde la salida del portal")
    check(G.dist(pawn.pos, G.mapPoint(pa_.frame, pa_.other.frame, start_)) < 1 and G.toLocal(pa_.other.frame, eye.pos).X > 0 and G.dist(eye.pos, pa_.other.frame.O) < 1000, "el jugador y la vista salen por el otro portal, sin volar de un planeta a otro")
    for i = 1, 40 do seatRig.pos = G.v(1e6 + math.max(0, 9e5 - i * 1e5), 900, 300); step(); if i == 9 then check(seatRig.on and seatRig.bAdoptTransitionSourceView == false and view[2] == 5 and not pcm.PendingViewTarget.Target, "mientras la del vagón se asienta no se enseña") end end
    check(view[1] == seatRig and view[2] < 1 and seatRig.bAdoptTransitionSourceView == true, "y desde allí entra la del vagón, heredando la vista")
    step(80); check(eye.dead, "la auxiliar se retira")
    check(turns == 1, "la mirada cruza con él una sola vez")
    -- Sin cambio de cámara, el asiento tarda un poco en llevárselo: entonces gira.
    pawn.pos, pawn.GetAttachParentActor, turns = was, hang, 0
    clock = clock + 1; step(); late(); step(); late(); step(); late()
    check(tool.MaxDistance == 1500 and tool.PrimaryComponentTick.TickGroup == 7, "y el alcance vuelve")
    pawn.GetAttachParentActor = function() return car end
    step(3); check(turns == 0, "mientras el asiento no lo lleva, no gira")
    pawn.pos = G.v(1e6, 800, 50)
    step(3)
    check(turns == 1, "al llegar gira, una sola vez")
    pawn.pos, pawn.GetAttachParentActor, pc.SetControlRotation = was, hang, turn
    pawn.HeldItem, pc.GetComponentByClass, statics.LineTraceSingle = nil, comp, nil
end

-- Modo de pruebas: apagado no ejecuta nada; encendido, una vez por cambio.
do
    local st, dev = require("state"), require("dev")
    local read, wr, text, runs, out = st.readFile, st.writeFile, "RUNS = (RUNS or 0) + 1; return 'hola'", 0, nil
    st.readFile = function(n) if n == "dev.lua" then return text end return read(n) end
    st.writeFile = function(n, t) if n == "dev.out" then out = t; return true end return wr(n, t) end
    clock = clock + 1; dev.tick(pc)
    check(RUNS == nil and out == nil, "apagado de serie")
    st.cfg.dev = true
    clock = clock + 1; dev.tick(pc); clock = clock + 1; dev.tick(pc)
    check(RUNS == 1 and out:match("^hola\n%-%-fin"), "se ejecuta una vez")
    text = "error('x')"; clock = clock + 1; dev.tick(pc)
    check(out:match("^ERROR"), "un fallo se devuelve, no rompe el mod")
    st.cfg.dev, st.readFile, st.writeFile, RUNS = false, read, wr, nil
end

-- Repetidor de proximidad: repite la búsqueda al otro lado una sola vez y recoge su esfera.
local rep = actor("Repetidor", G.v(300, 0, 50))
local ball_ = zone(rep.pos); ball_.GetScaledSphereRadius = function() return 600 end
ball_.RelativeLocation = G.v(0, 0, 0)
ball_.K2_SetWorldLocation = function(_, p) ball_.pos = p end
ball_.K2_SetRelativeLocation = function(_, p) ball_.pos = G.add(rep.pos, p) end
local fired = 0
rep.ShapeCastCollision = ball_
rep.Actuator = obj({ AuthorityScheduleActuation = function() fired = fired + 1; calls.at = ball_.pos end })
FindAllOf = function(c) if c == "Actuator_Proximity_C" then return { rep } end return before5(c) end
clock = clock + 3; step(2)
local onUse = hooks["BndEvt__Actuator_K2Node_ComponentBoundEvent_0_Signal__DelegateSignature"]
local function use() onUse({ get = function() return rep end }) end
use(); step()
check(fired == 1 and G.dist(calls.at, G.v(1e6, -300, 50)) < 1e-3, "busca también al otro lado")
local other = actor("Repetidor2", G.v(1e6, 300, 50))
other.ShapeCastCollision = zone(other.pos); other.ShapeCastCollision.GetScaledSphereRadius = function() return 600 end
other.Actuator = rep.Actuator
onUse({ get = function() return other end }); step()
check(fired == 1, "el repetidor del otro lado no devuelve la misma activación")
use(); clock = clock + 0.2; step()
check(fired == 1 and G.dist(ball_.pos, rep.pos) < 1e-3, "su propia repetición no cuenta y la esfera vuelve")
clock = clock + 1; use(); step(); require("repeaters").drop()
check(fired == 2 and G.dist(ball_.pos, rep.pos) < 1e-3, "al separar los portales también vuelve")
rep.pos = G.v(900, 0, 50); ball_.pos = rep.pos; clock = clock + 1; use(); step()
check(fired == 2, "lejos del portal no hace nada")
FindAllOf = before5

-- Dos portales tan juntos que las dos imágenes de la vía se cruzan: se cambia de lado una sola vez.
do
    local pa = { side = "a", arch = A, frame = G.frame(G.v(0, 0, 0), G.v(1, 0, 0), G.v(0, 1, 0), G.v(0, 0, 1), 1) }
    local pb = { side = "b", arch = B, frame = G.frame(G.v(1000, -1500, 0), G.v(0, 1, 0), G.v(-1, 0, 0), G.v(0, 0, 1), 1), other = pa }
    pa.other = pb
    local r = { id = 5, near = pa, curve = { s = G.v(2000, 0, 0), st = G.v(-4000, 0, 0), e = G.v(-2000, 0, 0), et = G.v(-4000, 0, 0) }, twist = { up = G.v(0, 0, 1), r0 = 0, r1 = 0 } }
    local wagon, turned = actor("Vagon2", G.v(1990, 0, 0)), 0
    wagon.ReplicatedMovementData = { CurrentRailConnectionID = 5, DistanceFromTargetPost = 0 }
    pawn.GetAttachParentActor = function() return wagon end
    local keep = pc.SetControlRotation
    pc.SetControlRotation = function() turned = turned + 1 end
    for i = 0, 400 do
        local at = G.v(1990 - i * 9.9, 0, 0)
        wagon.pos = at
        require("trains").arrange(pc, r, { wagon }, { wagon })
        check(G.dist(wagon.pos, at.X >= -5 and at or G.mapPoint(pa.frame, pb.frame, at)) < 1, "vagón en su lado en x=" .. at.X)
        require("trains").arrange(pc, r, { wagon }, { wagon })
    end
    for _, a in pairs(ST.spawned) do check(not a.dead, "las piezas destruidas no se quedan apuntadas") end
    check(turned == 1, "la cámara gira una vez y no " .. turned)
    pc.SetControlRotation, pawn.GetAttachParentActor = keep, function() return nil end
end

-- Un rover a medio cruzar.
drive(200); clock = clock + 3; step(2)
hooks.OnNavigateRightBP({ get = function() return panel end })
check(A.ItemComponent.StartingAmount == had, "con un rover en medio no cambia de canal")
drive(9e5); clock = clock + 3; step(2)

pawn.pos = G.v(1e6, 500, 50); arm.pos = G.v(500, 0, 50)
arm.DropoffCollider.pos, arm.PickupCollider.pos = G.v(-100, 0, 50), G.v(1100, 0, 50)
FindAllOf = function(c) if c == "AutoCrane" then return { arm } end return before5(c) end
clock = clock + 3; step(2)
check(arm.DropoffCollider.pos.X > 9e5, "el brazo vuelve a trabajar al otro lado")
keys.F8(); clock = clock + 3; step()
check(G.dist(arm.DropoffCollider.pos, G.v(-100, 0, 50)) < 1e-3, "y al separar los portales recupera su zona")
check(next(require("state").spawned) == nil, "no quedan piezas apuntadas")
for _, a in ipairs(spawned) do check(a.dead, "separar limpia todo") end
for _, a in ipairs(extras) do check(not a.dead, "rótulos y paneles se quedan") end
-- Un tercer portal no puede entrar en un canal completo.
A.ItemComponent.StartingAmount, B.ItemComponent.StartingAmount = 1.004, 1.004
local C = actor("ArcoC", G.v(0, 5e5, 0)); pl[C] = pl[A]; C.GetMotionState = function() return 3 end; withPanel(C)
C.ItemComponent.StartingAmount = 1.003
local find = FindAllOf
FindAllOf = function(c) if c == "PortalArch_C" then return { A, B, C } end return find(c) end
clock = clock + 3; step(); pawn.pos = G.v(500, 5e5, 50); keys.F7()
check(math.abs(C.ItemComponent.StartingAmount - 1.005) < 1e-9, "salta el canal ocupado")
B.dead = true; FindAllOf = function(c) if c == "PortalArch_C" then return { A, C } end return find(c) end
clock = clock + 3; step(2)
local alive = 0
for _, a in ipairs(extras) do if not a.dead then alive = alive + 1 end end
check(alive == 2, "al desaparecer un arco se va su rótulo")
-- Un arco nuevo donde antes hubo otro no hereda su canal.
local S_ = require("state"); S_.born = clock
A.pos = G.v(0, 6000, 0); clock = clock + 3; step()
local D = actor("ArcoD", G.v(0, 0, 0)); pl[D] = pl[A]; D.GetMotionState = function() return 3 end; withPanel(D)
FindAllOf = function(c) if c == "PortalArch_C" then return { A, C, D } end return find(c) end
clock = clock + 3; step()
check(D.ItemComponent.StartingAmount == 1, "el arco nuevo empieza sin canal")
for _, l in ipairs(lines) do check(not l:find("ERROR"), "errores en el registro: " .. l) end
realprint("smoke OK")
