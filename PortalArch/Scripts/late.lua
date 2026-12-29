-- Avisos a mitad del fotograma. El bucle del mod corre antes de que el juego mueva nada; los
-- temporizadores del motor se disparan después de mover todo y antes de colocar la cámara y dibujar.
-- Un temporizador que se repite llama a una función inofensiva de un objeto propio, y ese es el aviso.
-- Tiene que repetirse: uno de un solo uso no salta hasta el fotograma siguiente.
local S = require("state")
local E = require("engine")
local ok, same, try, static, spawn = E.ok, E.same, E.try, E.static, E.spawn
local L = { count = 0 } -- fotogramas con aviso, para F9
local EVERY = 0.004
local list, hooked = {}, false

local function fire()
    if #list == 0 then return end
    local due = list
    list = {}
    L.count = L.count + 1
    for _, fn in ipairs(due) do try("aviso tardío", fn) end
end

-- Al empezar el fotograma: lo que no llegó a avisarse en el anterior ya no sirve.
function L.begin() list = {} end

-- Llama a fn más tarde, en este mismo fotograma.
function L.run(world, fn)
    list[#list + 1] = fn
    if not hooked then
        hooked = true
        try("aviso tardío", RegisterHook, "/Script/Engine.Actor:ForceNetUpdate", function(self)
            if #list > 0 and same(self:get(), S.ticker) then fire() end
        end)
    end
    if ok(S.ticker) then return end
    S.ticker = spawn(world, "/Script/Engine.StaticMeshActor", S.portals[1].frame.O, { Pitch = 0, Yaw = 0, Roll = 0 })
    static("/Script/Engine.Default__KismetSystemLibrary"):K2_SetTimer(S.ticker, "ForceNetUpdate", EVERY, true, 0, 0)
end

return L
