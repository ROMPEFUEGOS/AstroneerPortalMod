-- Lo que el juego deja a medias en un objeto del otro lado por estar tan lejos del jugador:
-- el cartel del objeto señalado, que cae fuera de la pantalla, y los cables, que dejan de moverse.
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, same, try, log, vec, loc = E.ok, E.same, E.try, E.log, E.vec, E.loc
local B = {}
local EVERYWHERE = 1e9
local SETTLE = 5 -- segundos que sigue despierto un cable después de soltarlo
local tip        -- cartel movido: componente y ancla del juego
local anchor     -- punto propio donde se ve el objeto a través del portal
local cables = {}

---------------------------------------------------------------- cartel

local function giveBack()
    local t = tip
    tip = nil
    if t and ok(t.comp) and ok(t.was) then try("devolver cartel", function() t.comp:SetCustomTooltipReferenceAnchor(t.was) end) end
end

-- El cartel sigue a un ancla: se cambia por un punto de este lado, donde se ve el objeto por el portal.
function B.tooltip(pc, tool, p)
    local comp = p and tool.CurrentFocusedTooltip
    if tip and not (ok(comp) and same(comp, tip.comp)) then giveBack() end
    if not ok(comp) then return end
    if not tip then
        local was = comp.AnchorReferenceComponent
        if not ok(was) then return end
        tip = { comp = comp, was = was }
    end
    if not ok(tip.was) then return end
    local at = vec(tip.was:K2_GetComponentLocation())
    if G.dist(at, p.frame.O) < G.dist(at, p.other.frame.O) then giveBack(); return end
    local flat = { Pitch = 0, Yaw = 0, Roll = 0 }
    local spot = G.mapPoint(p.other.frame, p.frame, at)
    if not ok(anchor) then
        anchor = E.spawn(pc:GetWorld(), "/Script/Engine.StaticMeshActor", spot, flat)
        anchor:SetMobility(2)
    end
    E.place(anchor, spot, flat)
    if not tip.set then
        tip.set = true
        comp:SetCustomTooltipReferenceAnchor(anchor.StaticMeshComponent)
    end
end

---------------------------------------------------------------- cables

-- Mantiene despierto un cable del otro lado mientras se lleva y un rato después.
function B.wake(cable)
    for _, c in ipairs(cables) do if same(c.cable, cable) then c.untilTime = os.clock() + SETTLE; return end end
    local slow = cable.AdaptiveTickComponent
    if not ok(slow) then return end
    cables[#cables + 1] = { cable = cable, slow = slow, far = slow.FarTickDistance, near = slow.NearTickDistance, untilTime = os.clock() + SETTLE }
    slow.FarTickDistance, slow.NearTickDistance = EVERYWHERE, EVERYWHERE
end

-- Si aun así el dibujo no ha llegado a la toma, se le lleva.
local function finish(c)
    if not c.cable.Built or not ok(c.cable.TargetSlot.Component) then return end
    local mesh = c.cable.SplineMeshComponent
    if not ok(mesh) then return end
    local goal = vec(c.cable.TargetSlot.Component:GetSlotTransform(c.cable.TargetSlot).Translation)
    local gap = G.dist(vec(mesh:GetEndPosition()), goal)
    log("cable del otro lado: el dibujo queda a %.0f cm de la toma", gap)
    if gap > 20 then mesh:SetEndPosition(goal, true) end
end

function B.tick()
    for i = #cables, 1, -1 do
        local c = cables[i]
        if not ok(c.cable) then table.remove(cables, i)
        elseif os.clock() > c.untilTime then
            table.remove(cables, i)
            if ok(c.slow) then c.slow.FarTickDistance, c.slow.NearTickDistance = c.far, c.near end
            try("acabar cable", finish, c)
        else c.cable:SetActorTickEnabled(true) end
    end
end

function B.drop()
    giveBack()
    for _, c in ipairs(cables) do if ok(c.slow) then c.slow.FarTickDistance, c.slow.NearTickDistance = c.far, c.near end end
    cables, anchor = {}, nil
end

return B
