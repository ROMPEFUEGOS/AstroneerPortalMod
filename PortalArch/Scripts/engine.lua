-- Acceso al motor: registro, errores, búsquedas y piezas. Lo único que toca UE4SS «en bruto».
local G = require("geom")
local S = require("state")
local E = {}

---------------------------------------------------------------- registro y errores

function E.log(fmt, ...)
    local line = string.format(fmt, ...)
    print("[PortalArch] " .. line .. "\n")
    local f = io.open(S.dir .. "PortalArch.log", "a")
    if f then f:write(os.date("%H:%M:%S "), line, "\n"); f:close() end
end
local log = E.log

-- Cada fallo distinto se escribe entero la primera vez, con su traza; luego solo se cuenta,
-- porque el bucle corre en cada frame. F9 enseña los totales.
E.errors = {}
function E.try(what, fn, ...)
    local r = table.pack(xpcall(fn, function(e)
        local key = what .. ": " .. tostring(e)
        local known = E.errors[key]
        E.errors[key] = (known or 0) + 1
        if not known then log("ERROR %s\n%s", key, debug.traceback("", 2)) end
        return e
    end, ...))
    if not r[1] then return nil end
    return table.unpack(r, 2, r.n)
end
local try = E.try

---------------------------------------------------------------- objetos

function E.ok(o)
    if o == nil then return false end
    local good, v = pcall(function() return o:IsValid() end)
    return good and v
end
local ok = E.ok

function E.same(a, b) return ok(a) and ok(b) and a:GetAddress() == b:GetAddress() end
function E.name(o) return ok(o) and o:GetFName():ToString() or "?" end
function E.static(path) return StaticFindObject(path) end
local static = E.static
function E.planets() return static("/Script/Astro.Default__PlanetStatics") end

function E.all(class)
    local out = {}
    for _, o in ipairs(FindAllOf(class) or {}) do if ok(o) then out[#out + 1] = o end end
    return out
end

function E.asset(path)
    local o = static(path)
    if not ok(o) then LoadAsset(path:match("^[^.]+")); o = static(path) end
    if not ok(o) then error("no se carga " .. path) end
    return o
end

function E.vec(u) return G.v(u.X, u.Y, u.Z) end
local vec = E.vec
function E.loc(a) return vec(a:K2_GetActorLocation()) end
function E.rotOf(a) local r = a:K2_GetActorRotation(); return { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll } end

function E.place(a, pos, rot, scale)
    a:K2_SetActorLocationAndRotation(pos, rot, false, {}, true)
    if scale then a:SetActorScale3D(scale) end
end

-- Actor del que cuelga todo lo demás: el rover de quien va sentado, por ejemplo.
function E.topOf(a)
    local top = a
    for _ = 1, 12 do
        local up = top:GetAttachParentActor()
        if not ok(up) then break end
        top = up
    end
    return top
end

---------------------------------------------------------------- piezas propias

function E.spawn(world, class, at, rot)
    local a = world:SpawnActor(static(class), at, rot)
    if not ok(a) then error("SpawnActor " .. class) end
    S.spawned[a:GetAddress()] = a
    return a
end

function E.destroy(list)
    for _, a in ipairs(list or {}) do
        if ok(a) then
            S.spawned[a:GetAddress()] = nil
            try("destruir", function() a:K2_DestroyActor() end)
        end
    end
end

function E.destroyAll()
    local list = {}
    for _, a in pairs(S.spawned) do list[#list + 1] = a end
    E.destroy(list)
end

function E.mid(world, path)
    local lib = static("/Script/Engine.Default__KismetMaterialLibrary")
    return lib:CreateDynamicMaterialInstance(world, E.asset(path), FName("None"), 0)
end

function E.meshActor(world, mesh, mat, f)
    local a = E.spawn(world, "/Script/Engine.StaticMeshActor", f.O, G.frameRot(f))
    a:SetMobility(2)
    local c = a.StaticMeshComponent
    c:SetStaticMesh(E.asset(mesh)); c:SetMaterial(0, mat); c:SetCastShadow(false)
    return a, c
end

---------------------------------------------------------------- tiempo y jugador

-- Acciones aplazadas; no dependen de las parejas para que nada quede a medias si se rehacen.
local later = {}
function E.after(seconds, fn) later[#later + 1] = { at = os.clock() + seconds, fn = fn } end
function E.runLater()
    local now, due = os.clock(), {}
    for i = #later, 1, -1 do if later[i].at <= now then table.insert(due, 1, table.remove(later, i)) end end
    for _, d in ipairs(due) do try("aplazado", d.fn) end
end

function E.controller()
    for _, pc in ipairs(E.all("PlayController")) do
        if try("IsLocal", function() return pc:IsLocalPlayerController() end) then return pc end
    end
end

function E.toast(pc, text)
    log("%s", text)
    try("toast", function()
        static("/Script/Astro.Default__AstroNotificationStatics"):PresentToastNotification(pc, {
            CustomBadgeColor = 3, ToastTitle = FText("Portal"), ToastText = FText(text), SoundEvent = "",
        }, true)
    end)
end

return E
