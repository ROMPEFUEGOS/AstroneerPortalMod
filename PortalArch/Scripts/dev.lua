-- Modo de pruebas (config.lua: dev = true; apagado de serie). Cada vez que cambia dev.lua en la carpeta del
-- mod lo ejecuta con la partida abierta y escribe el resultado en dev.out: evita reiniciar para probar.
local S = require("state")
local D = {}
local nextLook, last = 0, S.cfg.dev and S.readFile("dev.lua")

function D.tick(pc)
    if not S.cfg.dev or os.clock() < nextLook then return end
    nextLook = os.clock() + 0.3
    local text = S.readFile("dev.lua")
    if not text or text == last then return end
    last = text
    local out = {}
    local fn, err = load(text, "dev.lua")
    local ok, res
    if fn then
        ok, res = xpcall(fn, debug.traceback, pc, function(...)
            local t = table.pack(...)
            for i = 1, t.n do t[i] = tostring(t[i]) end
            out[#out + 1] = table.concat(t, " ")
        end)
        err = not ok and res
    end
    if err then out[#out + 1] = "ERROR " .. tostring(err) elseif res ~= nil then out[#out + 1] = tostring(res) end
    S.writeFile("dev.out", table.concat(out, "\n") .. "\n--fin\n")
end

return D
