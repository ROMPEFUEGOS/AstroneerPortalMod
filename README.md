# PortalArch: portales para ASTRONEER

Portales de una sola entrada que se ven y se cruzan a pie, en vehículo o en tren, también entre planetas. Lo que pasa por ellos se comporta como si los dos lados fuesen el mismo sitio: raíles, andamios, cables, objetos y hasta el cursor.

**En desarrollo.** Se irá actualizando con el tiempo; más abajo está [lo que se ha probado y lo que no](#qué-se-ha-probado). Haz copia de tus partidas antes de usarlo.

Es un proyecto de aficionados, sin relación con System Era Softworks. Está hecho con Lua para [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) v4.0.0, más un objeto propio, el «Portal XL». No modifica los archivos del juego.

| | |
|---|---|
| Versión del juego | 1.47.12.0 (Steam) |
| Sistema | Linux con Proton. En Windows no se ha probado |
| Partida | Un jugador. Multijugador sin probar |

## Instalación

### Linux (Steam y Proton)
Hace falta `git`, `python3`, `curl`, `unzip` y [repak](https://github.com/trumank/repak/releases) (probado con la 0.2.3; el fichero `x86_64-unknown-linux-gnu`). El juego tiene que haberse abierto al menos una vez.

1. Cierra el juego y descarga el mod:
   ```bash
   git clone https://github.com/ROMPEFUEGOS/AstroneerPortalMod.git
   cd AstroneerPortalMod
   ```
2. Instálalo, indicando dónde has descomprimido repak:
   ```bash
   REPAK=/ruta/a/repak ./install.sh
   ```
3. En Steam, ASTRONEER > Propiedades > Parámetros de lanzamiento, pon:
   ```
   WINEDLLOVERRIDES="dwmapi=n,b" %command%
   ```
4. Abre el juego. El «Portal XL» sale en el catálogo de investigación.

El instalador guarda una copia de tus partidas en `backups/`, descarga UE4SS si no lo tienes y crea el objeto «Portal XL» a partir de tu copia del juego. Ese objeto no se puede descargar de aquí porque contiene datos del juego.

Si no encuentra el juego o las partidas, indícale las carpetas:
```bash
ASTRO_DIR="/ruta/a/steamapps/common/ASTRONEER" ASTRO_SAVED="/ruta/a/Astro/Saved" REPAK=/ruta/a/repak ./install.sh
```

### Actualizar
Con el juego cerrado, desde la carpeta del mod:
```bash
git pull
./install.sh
```
Conserva tu `config.lua` y tus portales. Si te pide repak es porque ha cambiado el juego o el objeto: repite el paso 2.

### Desinstalar
`./install.sh --uninstall`. Antes de quitarlo, recoge en el juego lo que cruce por los portales: sin el mod, los objetos «Portal XL» dejan de existir y no se ha probado cómo queda una partida que los tenga. UE4SS solo se borra si lo puso este instalador y no hay otros mods.

### Windows (sin probar)
El mod debería funcionar, pero nadie lo ha comprobado y `install.sh` es solo para Linux. A mano, después de copiar tus partidas de `%LOCALAPPDATA%\Astro\Saved\SaveGames`:

1. Descomprime [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0) en `ASTRONEER\Astro\Binaries\Win64`.
2. En `ue4ss\UE4SS-settings.ini`, pon `MajorVersion = 4` y `MinorVersion = 27`.
3. Copia la carpeta `PortalArch` de este repositorio en `ue4ss\Mods`.
4. Con Python y repak, crea el objeto y déjalo junto al del juego:
   ```
   python pak\build.py C:\ruta\repak.exe "...\ASTRONEER\Astro\Content\Paks\pakchunk0-WindowsNoEditor.pak" PortalArch_P.pak
   ```
   Copia `PortalArch_P.pak` a `ASTRONEER\Astro\Content\Paks`.

Si lo pruebas, cuenta cómo ha ido en las [incidencias](https://github.com/ROMPEFUEGOS/AstroneerPortalMod/issues).

## Primeros pasos
1. Investiga el «Portal XL» (10 000 bytes) e imprime dos en la impresora grande (4 de tungsteno cada uno).
2. Coloca uno en cada sitio. Se fijan solos al suelo.
3. Pon el mismo canal en los dos con las flechas del panel. En unos segundos se ve el otro lado.
4. Entra por la cara del panel. La espalda es sólida.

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

## Qué se ha probado
A 29/12/2026, en ASTRONEER 1.47.12.0, un jugador, Linux con Proton.

### Funciona en el juego
- **Portal:** catálogo, panel con canales, bloqueo, vista del otro lado y espalda sólida, en el mismo planeta y entre planetas.
- **Cruzar:** a pie, en rover, en VTOL, en tractor con dos remolques, y con algo en la mano o lanzándolo.
- **Raíles:** se unen por el portal, también si los postes ya tienen otros tramos.
- **Trenes:** probados con una máquina y cinco vagones. Conducidos (empujando, tirando, invirtiendo la marcha o bajándose a mitad) y llamados en vacío, también desde varios tramos.
- **Vagones por el portal:** señalarlos, montarse con F y llevarlos en la mano al otro lado.
- **Cursor por el portal:** coger, soltar, encajar en ranuras y accionar con F, con su cartel y su contorno.
- **Conexiones:** cables eléctricos, andamios y anclajes de oxígeno se enganchan.
- **Guardar y cargar:** los portales y una vía que los cruza.

### Sin probar en el juego
Programado y comprobado solo en la simulación de `tests/smoke.lua`:
- Brazo automático y repetidor de proximidad a través del portal.
- Cables de automatización (botones, sensores).
- Que los cables y andamios sigan unidos al guardar y cargar.
- Recuperar un poste si la partida se guarda justo mientras se une una vía.

Sin probar de ninguna forma, o no confirmado:
- Andar por una pasarela que cruza y que el oxígeno llegue por los anclajes: se ha visto que se unen, no lo demás.
- Montarse por el portal en un rover o un VTOL (en vagones sí funciona).
- Conseguirlo en una partida survival normal, con su coste.
- Multijugador, servidores dedicados, Windows y otras versiones del juego.

### Límites conocidos
- Al pasar de un planeta a otro puede notarse un tirón breve.
- Cada portal admite una sola vía y una sola pasarela.
- Mientras se unen dos postes pueden verse unos 2 segundos detrás del portal.
- Con vagones en los tramos de los dos lados no se unen los raíles: hay que apartar el tren.
- Un tren llamado sin energía aparece en el poste tras unos segundos, como hace el juego con los postes lejanos.
- Los raíles que coinciden cerca de un portal con otra vía no se han revisado.

## Si algo falla
Con el juego cerrado y una copia de la partida a mano, abre una [incidencia](https://github.com/ROMPEFUEGOS/AstroneerPortalMod/issues) contando qué hacías. Pulsa antes **F9** junto al portal y adjunta `Astro/Binaries/Win64/ue4ss/Mods/PortalArch/PortalArch.log`: guarda nombres de objetos, posiciones y errores. Échale un vistazo antes, porque los errores pueden incluir rutas de tu equipo.

Si actualiza el juego y deja de funcionar, ejecuta otra vez `install.sh` con repak. Si sigue sin ir, el mod necesita una actualización.

## Cómo se crea el objeto
`pak/build.py` clona el arco de sensor XL, su ficha y su material, y añade el objeto a cinco listas del juego: MasterItemList, las dos de objetos conocidos, la creativa de la impresora y la propia impresora grande. No redistribuyas el `.pak` resultante: contiene datos del juego.

## Pruebas
Desde esta carpeta: `tests/lint.sh` (sintaxis y variables sin declarar), `lua5.4 tests/run.lua` (geometría) y `lua5.4 tests/smoke.lua` (el mod entero contra un motor simulado).

## Organización del código
Todo en `PortalArch/Scripts/`. El estado común vive en `state.lua` y solo `engine.lua` habla «en bruto» con UE4SS.
- Base: `geom` (geometría pura), `links` (formato de guardado), `state`, `engine` (registro, errores, búsquedas), `census` (anclajes y postes cerca de los portales, leídos una vez por pasada).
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

## Licencia
[MIT](LICENSE): puedes usarlo, modificarlo y compartirlo citando el origen. Cubre el código de este repositorio, no el `.pak` que se genera, que contiene datos del juego y pertenece a sus autores.
