-- Objetos del juego cerca de los portales activos. Una base grande tiene cientos de anclajes y postes, y
-- leer cada uno cuesta varias llamadas al motor: se leen una vez por pasada, sirven para todos los portales,
-- y los que quedan lejos solo se vuelven a mirar de vez en cuando.
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, all = E.ok, E.try, E.all
local M = {}

local MARGIN = 1500   -- holgura sobre el alcance pedido: lo que pueda acercarse antes de volver a mirarlo
local FAR_EVERY = 1.5 -- cada cuánto se vuelve a mirar uno lejano (más un reparto para que no caigan todos juntos)
local lists = {}

-- «read(c)» devuelve una ficha con P (posición en el mundo), o nil si el objeto no cuenta. Resultado: las
-- fichas, recién leídas, de los que están a menos de «reach» de algún portal con el terreno listo.
function M.near(class, read, reach, now)
    local l = lists[class]
    if not l then l = { at = 0, items = {}, what = "leer " .. class }; lists[class] = l end
    if now >= l.at then
        l.at = now + 1
        local old, items = {}, {}
        for _, it in ipairs(l.items) do old[it.id] = it end
        for i, c in ipairs(all(class)) do
            local id = c:GetAddress()
            local it = old[id] or { id = id, again = 0 }
            it.c = c
            items[i] = it
        end
        l.items = items
    end
    local at, out = {}, {}
    for _, p in ipairs(S.portals) do
        if p.ready or p.other.ready then at[#at + 1] = p.frame.O end
    end
    for i, it in ipairs(l.items) do
        if now >= it.again and ok(it.c) then
            local x = try(l.what, read, it.c)
            local close = false
            if x then for _, o in ipairs(at) do close = close or G.dist(o, x.P) < reach + MARGIN end end
            if close then out[#out + 1] = x else it.again = now + FAR_EVERY + (i % 8) / 8 end
        end
    end
    return out
end

function M.drop() lists = {} end

return M
