return {
    linkKey = "F7",      -- junto a un portal: canal siguiente
    unlinkKey = "F8",    -- junto a un portal: canal anterior
    dumpKey = "F9",      -- escribe un diagnóstico en PortalArch.log
    modeKey = "F10",     -- cambia el modo de la vista
    lockKey = "F5",      -- junto a un portal: fijarlo o soltarlo
    autoLock = true,     -- se fija solo al dejarlo en el suelo
    railKey = "F6",      -- experimental: une el raíl más cercano a cada lado del portal

    -- Hueco del arco XL en cm, medido en la malla del juego.
    window = { halfW = 930, zMin = -30, zMax = 1085 },

    showView = true,         -- ver el otro lado
    textureWidth = 1280,     -- resolución de la vista; bájala si pierdes fps
    outline = true,          -- ver por el portal el contorno del objeto señalado
    textureFormat = 6,       -- 6 = RGBA16f, 2 = RGBA8
    viewDistance = 12000,    -- a partir de aquí no se dibuja la vista (cm)

    loadFarTerrain = true,   -- fija el terreno del otro lado al acercarte
    requireTerrain = true,   -- no deja cruzar hasta que haya suelo al otro lado

    dev = false,             -- modo de pruebas: ejecuta dev.lua cada vez que cambia

    baseColor = { R = 0.25, G = 0.05, B = 0.9, A = 1 },
    edgeColor = { R = 0.8, G = 0.3, B = 1.0, A = 1 },
    backColor = { R = 0.02, G = 0.02, B = 0.05, A = 1 },
}
