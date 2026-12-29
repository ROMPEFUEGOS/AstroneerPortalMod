# PortalArch: portales con el Arco de sensor XL (ASTRONEER 1.47.12.0)

Portales de una sola entrada que se ven y se cruzan a pie, en vehículo o en tren, también entre planetas. Proyecto de aficionados, sin relación con System Era Softworks y en desarrollo: haz copia de tus partidas.

Mod Lua para UE4SS v4.0.0 más un `.pak` propio con el objeto «Portal XL». No modifica los archivos del juego.

## Uso
- **Portal XL**: objeto propio del catálogo (impresora grande, 10 000 bytes, 4 de tungsteno). El arco de sensor XL original no cambia.
- Cada portal tiene un canal (01-99) y lo muestra encima del arco. Dos portales con el mismo canal quedan unidos; el panel salta los canales completos.
- El canal se cambia con las flechas del panel, o con **F7** (siguiente) y **F8** (anterior) junto al portal.
- Al dejarlo en el suelo se fija solo, con el bloqueo de plataformas del juego. El botón grande del panel o **F5** lo sueltan para moverlo.
- Se entra por la cara del panel.
- Fijado no se puede arrancar con la mano: primero hay que soltarlo.
- Entre planetas, el juego oculta el terreno, las nubes y el cielo del planeta donde no estás (`AstroPlanet.IsLocallyVisible`). El mod los enseña solo a la cámara del portal (`SetVisibleInSceneCaptureOnly`); `farSky = false` en `config.lua` deja solo el terreno.
- Mientras algo atraviese el portal (vía, andamio, anclaje, cable o vehículo) no se puede cambiar el canal ni soltar el arco.
- El cursor atraviesa el portal: señalar, coger, colocar y pulsar lo que haya al otro lado, con el alcance normal contado a través del hueco. Solo a pie y parado: al andar o con la herramienta de terreno actúa en tu lado.
- Vías y andamios: con el poste en la mano se enseña el recorrido con los colores del juego y al soltarlo se unen. **F6** lo fuerza. **F9** escribe un diagnóstico.
- Anclajes de oxígeno: se unen solos al colocarlos.
- Cables eléctricos y de automatización: con el enchufe en la mano, apuntar por el portal al objeto del otro lado; aparece el cable y al soltar se conecta (o **F6**).
- Trenes: cada vagón está en su lado del portal aunque el tren vaya a medio cruzar.
- Vehículos con remolques: cruzan todos a la vez con el primero. Si detrás de la salida no caben (una pared, un monte), el convoy sale más adelante.
- Brazo automático: si su zona de recoger o de dejar cae detrás de la entrada, trabaja con lo que haya en ese sitio al otro lado.
- Repetidor de proximidad: si su alcance asoma por el portal, activa también lo que haya al otro lado.
- Objetos sueltos (lanzados, caídos, rodando) y lo que se lleva en la mano: cruzan.
- `config.lua` admite `autoRails`, `tethers`, `cables`, `arms`, `repeaters`, `loose`, `cursor`, `outline`, `farSky` y `autoLock` (`false` los desactiva).

## Qué conexiones cruzan
| Conexión del juego | Cruza | Motivo |
|---|---|---|
| Raíles, andamios, anclajes | Sí | |
| `PowerCable_Streaming` (plataformas, extensores, divisores, interruptores) | Sí | |
| `ActuatorConnection` (botones, sensores, temporizadores) | Sí | Si el origen tiene más cables, el original no se oculta: comparten malla |
| `VehiclePowerCable_Streaming` y T2, `WinchConnection` | No | Tiran físicamente del objeto y lo arrastrarían hasta el otro portal. Un remolque ya enganchado cruza con su vehículo |
| `SedimentHose` | No | Va de la mochila a la herramienta y viaja con el jugador |
| `PipelineFaucet` | No | No se ha encontrado ningún objeto que la use |

## Qué no pasa por el portal
Explosiones, luz, taladros y pavimentadora actúan donde están de verdad, no al otro lado. El dron del modo creativo no cruza.

## Instalación
Preparado para Linux con Steam y Proton. El objeto del catálogo no se incluye porque contiene datos del juego: se genera desde tu propia copia.

1. Consigue [repak](https://github.com/trumank/repak).
2. Desde esta carpeta, con el juego cerrado:
   ```bash
   JUEGO="$HOME/.steam/debian-installation/steamapps/common/ASTRONEER"
   PAK="$JUEGO/Astro/Content/Paks/pakchunk0-WindowsNoEditor.pak"
   mkdir -p dist
   python3 pak/build.py /ruta/a/repak "$PAK" dist/PortalArch_P.pak
   stat -c %s "$PAK" > dist/version.txt
   ASTRO_DIR="$JUEGO" ./install.sh
   ```
3. En Steam, parámetros de lanzamiento: `WINEDLLOVERRIDES="dwmapi=n,b" %command%`

`install.sh` guarda antes una copia de las partidas en `backups/`. Para quitarlo: `./install.sh --uninstall`.

## Objeto nuevo
`pak/build.py <repak> <pakchunk0> dist/PortalArch_P.pak` lo genera desde la copia instalada del juego. Clona el arco, su ficha y su material, y amplía cinco recursos: MasterItemList, las dos listas de objetos conocidos, la lista creativa de la impresora y la propia impresora grande. Hay que regenerarlo cuando se actualice el juego (`dist/version.txt` guarda el tamaño del pak original). No redistribuir: contiene datos del juego.

## Estado (29/12/2026)
Comprobado en el juego:
- Con los arcos de sensor originales, en el mismo planeta: ver el otro lado, espalda sólida, cruzar a pie, en rover y en vagón, y vía partida.
- Con el objeto nuevo: catálogo, panel con flechas, rótulo, enlace por canal, guardar y cargar, y cruzar a pie entre planetas en los dos sentidos.

- Vías entre planetas, vista del terreno del otro planeta, y que con una vía no se cambie el canal ni se suelte el arco.
- Llevar algo en la mano y lanzar objetos por el portal, llamar a un vagón desde una estación al otro lado, y cargar una partida con una vía puesta. Cruzar con el VTOL. Conectar un cable eléctrico apuntando por el portal.
- Sacar un objeto de un vagón llamado desde el otro lado. Un vagón parado que salta a la otra punta de la vía sin que nadie lo llame vuelve a su sitio.

Sin comprobar en el juego (solo en la simulación de `tests/smoke.lua` o ni eso):
- Guía de vías, unión rápida y orientación del vagón entre planetas.
- Andamios, anclajes, cables eléctricos y de automatización, y sus bloqueos.
- Trenes de varios vagones, tractor con remolques, brazo automático y repetidor de proximidad a través del portal.
- El cursor a través del portal: coger, colocar y pulsar. El 29/12/2026 se confirmó coger, soltar, encajar en ranuras y accionar con F; también el cartel y el contorno del objeto señalado, los cables del otro lado y que andar hacia el portal no tuerce los controles. También que un vagón llamado rueda por el portal. Y señalar un vagón, montarse en él por el portal y llevarlo en la mano al otro lado. Las llamadas desde varios tramos de vía ruedan seguidas (confirmado en la partida). Al montarse por el portal, la cámara sale por el otro lado y se acerca como al montarse en cualquier sitio. Los trenes de varios vagones ruedan enteros por el portal, llamados en vacío o conducidos, también invirtiendo la marcha o bajándose a mitad (confirmado en la partida con seis vagones). Al cruzar conduciendo pueden verse un momento unas líneas blancas horizontales, que son las balizas del juego del astronauta y de la nave. Los remolques cruzan con el tractor; si uno reculaba en la salida se llevaba el convoy de vuelta (corregido, sin confirmar en la partida). Al unir raíles a través del portal, el poste podía engancharse también a otro poste cercano y quedarse sin ranura (corregido, sin confirmar). Llamado sin energía, el tren aparece en el poste tras unos segundos, como hace el juego con los postes lejanos.
- Cruce de raíles junto a un portal.
- Reparación de un poste si la partida se guarda a media unión (`moves.lua`).
- Que los cables guardados se vuelvan a conectar al cargar.
- Coste en survival (10000 bytes, 4 de tungsteno).
- Rover entre planetas y multijugador.

Tras actualizar el mod hay que reiniciar el juego.

## Pruebas
Desde esta carpeta: `tests/lint.sh` (sintaxis y variables sin declarar), `lua5.4 tests/run.lua` (geometría) y `lua5.4 tests/smoke.lua` (el mod entero contra un motor simulado).

## Organización del código
Todo en `PortalArch/Scripts/`. El estado común vive en `state.lua` y solo `engine.lua` habla «en bruto» con UE4SS.
- Base: `geom` (geometría pura), `links` (formato de guardado), `state`, `engine` (registro, errores, búsquedas).
- Portal: `channel`, `panel`, `scan` (encuentra arcos y forma parejas), `portal`, `view`, `planet`, `crossing`, `guard` (qué impide moverlo).
- Vías y andamios: `kinds` (diferencias entre los dos), `curves`, `paths`, `joiner`, `guide`.
- `cursor` (señalar, coger y colocar a través del portal), `beyond` (cartel y cables del otro lado) y `late` (avisos a mitad del fotograma).
- `trains` (vagones), `arms` (brazo automático), `repeaters` (repetidor de proximidad) y `loose` (objetos sueltos).
- Anclajes y cables: `rope` (dibujo común), `tethers`, `cables`.
- `main` (bucle y teclas) y `diagnose` (F9).

Cada error distinto sale una vez en `PortalArch.log` con su traza; F9 enseña cuántas veces se ha repetido.

## Reutilizado
- [RE-UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) v4.0.0 (MIT): se descarga al instalar, con SHA-256 fijado.
- [AstroTechies/astroneermodding](https://github.com/AstroTechies/astroneermodding): volcado de clases del juego, solo como consulta.
- [Astroneer-SphericalFlatten](https://github.com/c-jj55/Astroneer-SphericalFlatten) (MIT): referencia de compatibilidad y de los avisos en pantalla.
