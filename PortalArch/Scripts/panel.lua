-- Lo que se ve y se toca de cada arco: rótulo con el número, panel, bloqueo en el suelo.
local channel = require("channel")
local portal = require("portal")
local blocked = require("guard")
local G = require("geom")
local S = require("state")
local E = require("engine")
local ok, try, log, static, planets, asset, toast = E.ok, E.try, E.log, E.static, E.planets, E.asset, E.toast
local ITEM = "/Game/Mods/PortalArch/PortalArch_IT.PortalArch_IT_C"
local SCREEN = "/Game/ControlPanels/GenericSelector/AtmosphericCondenserControlPanelPrimary.AtmosphericCondenserControlPanelPrimary_C"
local P = {}
local function paint(e)
    if not ok(e.arch) then return end
    local n = channel.get(e.arch)
    local text, planet = channel.status(e.arch, n)
    local key = n .. text .. (ok(planet) and planet:GetFName():ToString() or "")
    if ok(e.sign) and e.key ~= key then
        e.sign.TextRender:K2_SetText(FText(n > 0 and string.format("%02d", n) or "--"))
        e.sign.TextRender:SetTextRenderColor(text == "Enlazado" and { R = 190, G = 120, B = 255, A = 255 } or { R = 255, G = 170, B = 60, A = 255 })
    end
    e.key = key
    if ok(e.panel) then
        local w = e.panel.PrimaryScreen:GetUserWidgetObject()
        if ok(w) then
            if not e.told then e.told = true; log("pantalla del panel lista: %s", w:GetFName():ToString()) end
            local own = ok(planet) and planet or planets():GetPlanet(e.arch, false)
            try("pantalla", function() w:UpdateInfo(0, 1, asset(ITEM), n, own) end)
            w.ItemName = FText(n > 0 and string.format("CANAL %02d", n) or "SIN CANAL")
            if not ok(planet) then w.PlanetName = FText(text) end
            w.DensityValueText:SetText(FText(string.format("%02d", n)))
            w.DensityMetricText:SetText(FText(e.arch.BreadboardPlatform.REP_LockdownEnabled and "FIJO" or "SUELTO"))
        end
    end
end

-- Pasa al canal siguiente o anterior saltando los que ya tienen dos portales.
function P.cycle(arch, step)
    local why = blocked(arch)
    if why then toast(S.pc, why); return end
    local n = channel.get(arch)
    repeat n = (n + step) % (channel.LAST + 1) until n == 0 or #channel.others(arch, n) < 2
    channel.set(arch, n)
    for _, x in ipairs(S.arches) do if x.actor:GetAddress() == arch:GetAddress() then x.channel = n end end
    for _, e in pairs(S.decor) do try("pintar", paint, e) end
    S.nextScan = math.min(S.nextScan, os.clock() + 0.7) -- al pasar deprisa no rehace portales en cada número
    return n
end

-- Bloqueo del propio juego (púas en el suelo). Solo vale con el arco apoyado (estado 3), y el
-- juego lo quita si se pierde el suelo.
local function setLock(e, on)
    e.arch.BreadboardPlatform:AuthoritySetLockdownEnabled(on)
    if ok(e.panel) then e.panel:SetOperationActive(on) end
end

local USE_CONFIGURE = 50 -- EUseContext::UC_Configure
local holdFast
function P.toggleLock(e)
    local on = not e.arch.BreadboardPlatform.REP_LockdownEnabled
    if on and e.arch:GetMotionState() ~= 3 then return "Apóyalo en el suelo para fijarlo" end
    local why = not on and blocked(e.arch)
    if why then return why end
    e.free = not on
    setLock(e, on)
    holdFast(e)
    paint(e)
    return on and "Portal fijado" or "Portal suelto: ya puedes moverlo"
end

-- Fijado no se puede arrancar con la mano; con algo atravesándolo, tampoco.
function holdFast(e)
    local hold = e.arch.BreadboardPlatform.REP_LockdownEnabled or blocked(e.arch) ~= nil
    local c = e.arch.ClickableComponent
    if c.Unmovable ~= hold then
        c.Unmovable = hold
        log("%s %s", e.arch:GetFName():ToString(), hold and "no se puede arrancar" or "se puede mover")
    end
    -- El arco original dice «Desactivar»; aquí la tecla abre el panel.
    if c:GetActiveUseContext() ~= USE_CONFIGURE then c:SetActiveUseContext(USE_CONFIGURE) end
end

-- Se fija solo al quedarse quieto. Si alguien lo suelta, sigue suelto hasta que lo mueva.
local function autoLock(e)
    if S.cfg.autoLock == false then return end
    local now = os.clock()
    if e.arch:GetMotionState() ~= 3 then e.rest, e.free, e.tries = nil, nil, 0; return end
    e.rest = e.rest or now
    if e.free or now - e.rest < 1.5 or (e.tries or 0) >= 3 or e.arch.BreadboardPlatform.REP_LockdownEnabled then return end
    e.tries = (e.tries or 0) + 1
    setLock(e, true)
    log("fijar %s: %s", e.arch:GetFName():ToString(), tostring(e.arch.BreadboardPlatform.REP_LockdownEnabled))
end

-- En la máquina que manda, el panel no pasa por las funciones Server*: esas son para los clientes.
local hooked = false
local function hookPanel()
    if hooked then return end
    hooked = true
    local base = "/Game/ControlPanels/GenericSelector/GenericSelectorControlPanel_BASE.GenericSelectorControlPanel_BASE_C:"
    local function left(e) return P.cycle(e.arch, -1) end
    local function right(e) return P.cycle(e.arch, 1) end
    local function press(e)
        local text = P.toggleLock(e)
        toast(S.pc, text)
    end
    for name, action in pairs({
        OnNavigateLeftBP = left, ServerNavigateLeft = left, OnNavigateRightBP = right, ServerNavigateRight = right,
        PressBigButton = press, ServerBigButtonClicked = press,
    }) do
        try("boton " .. name, RegisterHook, base .. name, function(self)
            local who = self:get():GetAddress()
            for _, e in pairs(S.decor) do
                if ok(e.panel) and e.panel:GetAddress() == who then
                    log("panel: %s -> %s", name, tostring((try("boton del panel", action, e))))
                end
            end
        end)
    end
end

local function attach(a, arch) a:K2_AttachToActor(arch, FName("None"), 1, 1, 1, false) end

function P.drop(e)
    if ok(e.sign) then try("quitar rotulo", function() e.sign:K2_DestroyActor() end) end
end

local function plain(world, class, at, rot)
    local a = world:SpawnActor(class, at, rot)
    if not ok(a) then error("SpawnActor") end
    return a
end

function P.sync(world)
    local here = {}
    for _, x in ipairs(S.arches) do
        local id = x.actor:GetAddress()
        here[id] = true
        local e = S.decor[id]
        if not e or not ok(e.arch) then
            e = { arch = x.actor }
            S.decor[id] = e
            local f = portal.frameOf(x.actor, 1)
            local turn = G.frameRot(f)
            try("rotulo", function()
                e.sign = plain(world, static("/Script/Engine.TextRenderActor"), G.fromLocal(f, G.v(215 * f.S, 0, 1200 * f.S)), turn)
                local t = e.sign.TextRender
                t:SetMobility(2)
                t:SetHorizontalAlignment(1); t:SetVerticalAlignment(2)
                t:SetWorldSize(190 * f.S)
                attach(e.sign, x.actor)
            end)
        end
        -- El panel es una pieza del objeto (pak/build.py): lo crea y lo guarda el juego.
        if not ok(e.panel) then
            e.panel = x.panel
            try("panel", function()
                hookPanel()
                e.panel.DisplayWidgetClass = asset(SCREEN)
                e.panel:SetupDisplayPanel()
                e.panel:SetCanUseArrowButtons(true)
                e.panel:SetCanUseBigButton(true)
                e.panel:SetOperationActive(e.arch.BreadboardPlatform.REP_LockdownEnabled)
                log("panel listo en %s", x.actor:GetFName():ToString())
            end)
        end
        try("fijar", autoLock, e)
        try("sujetar", holdFast, e)
        try("pintar", paint, e)
    end
    for id, e in pairs(S.decor) do
        if not here[id] or not ok(e.arch) then P.drop(e); S.decor[id] = nil end
    end
end

return P
