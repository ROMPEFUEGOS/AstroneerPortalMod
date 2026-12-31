-- Los «caminos» del juego que van de poste a poste. Raíles y andamios funcionan igual por dentro y
-- solo cambian los nombres: para admitir otro, basta con añadirlo aquí.
local S = require("state")
local E = require("engine")
local ok = E.ok

local rail = {
    id = "rail", name = "vía", posts = "postes de raíl",
    done = "Raíles unidos a través del portal",
    blocks = "Hay una vía atravesando el portal: quítala antes",
    network = "RailNetwork", post = "RailPostComponent", slots = "RailSlots",
    from = "PostOneSlot", to = "PostTwoSlot", locals = "RailConnectionLocalData",
    mesh = "RailMesh", deform = "RailDeformDefaultParams",
    min = "MinRailAttachDistance", max = "MaxRailAttachDistance", angle = "RailAttachMaxAngleDegrees",
    cars = "RailCarBase", -- lo que circula por él pegado a la curva
}
function rail.items(net) return net.ReplicatedRailConnections.Items end
function rail.stoppers(net) return { net.StopperMeshes } end

local walk = {
    id = "walk", name = "pasarela", posts = "andamios",
    done = "Andamios unidos a través del portal",
    blocks = "Hay un andamio atravesando el portal: quítalo antes",
    network = "SplineNetwork", post = "SplinePost", slots = "SplineSlots",
    from = "SlotOne", to = "SlotTwo", locals = "SplineConnectionLocalData",
    mesh = "SplinePathwayMesh", deform = "SplineDeformDefaultParams",
    min = "MinSplineAttachDistance", max = "MaxSplineAttachDistance", angle = "SplineAttachMaxAngleDegrees",
    floor = true, -- se pisa: los trozos dibujados tienen que ser sólidos
}
function walk.items(net) return net.SplineConnections end
function walk.stoppers(net)
    local out = { net.StopperMeshes }
    net.InstancedStopperMap:ForEach(function(_, v) out[#out + 1] = v:get() end)
    return out
end

local K = { list = { rail, walk }, byId = { rail = rail, walk = walk } }

-- La red de cada tipo es única en la partida: se busca una vez.
function K.networkOf(kind)
    local net = S.nets[kind.id]
    if not ok(net) then net = E.all(kind.network)[1]; S.nets[kind.id] = net end
    return net
end

function K.connections(kind, net)
    local out = {}
    kind.items(net):ForEach(function(_, e)
        local c = e:get()
        local one, two = c[kind.from], c[kind.to]
        local a, b = one.Component, two.Component
        if ok(a) and ok(b) then
            out[#out + 1] = {
                id = c.ConnectionId, one = a:GetOwner(), two = b:GetOwner(), guide = c.bIsIndicator,
                oneId = a:GetOwner():GetAddress(), twoId = b:GetOwner():GetAddress(),
                from = { Component = a, SlotName = one.SlotName }, to = { Component = b, SlotName = two.SlotName },
            }
        end
    end)
    return out
end

function K.linked(kind, net, x, y)
    x, y = x:GetAddress(), y:GetAddress()
    for _, c in ipairs(K.connections(kind, net)) do
        local a, b = c.one:GetAddress(), c.two:GetAddress()
        if (a == x and b == y) or (a == y and b == x) then return c end
    end
end

-- Malla del juego para una unión, y sus colisiones aparte si las tiene.
function K.nativeOf(kind, net, id)
    local sp, hit = nil, {}
    net[kind.locals]:ForEach(function(k, v)
        if k:get() == id then
            local d = v:get()
            sp = d.Spline
            if kind == rail then
                E.try("colisiones de vía", function() d.CollisionMeshes:ForEach(function(_, e) local c = e:get(); if ok(c) then hit[#hit + 1] = c end end) end)
            end
        end
    end)
    return ok(sp) and sp or nil, hit
end

-- La malla del juego choca con el propio arco y lo empuja: sin colisión no lo mueve.
function K.ghostly(kind, net, id)
    local sp, hit = K.nativeOf(kind, net, id)
    if not sp then return end
    hit[#hit + 1] = sp
    for _, c in ipairs(hit) do c:SetCollisionEnabled(0) end
    return sp, hit
end

function K.limits(kind, net)
    return { min = net[kind.min], max = net[kind.max], angle = net[kind.angle], good = net.PercentageOfMaxDistanceToShowGoodIndicator }
end

return K
