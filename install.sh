#!/usr/bin/env bash
# Instala UE4SS v4.0.0 + PortalArch en ASTRONEER (Steam/Proton). Con --uninstall lo quita.
# También sirve para actualizar. ASTRO_DIR y ASTRO_SAVED permiten indicar otras rutas, y REPAK, dónde está repak.
set -euo pipefail
export LC_ALL=C
HERE="$(cd "$(dirname "$0")" && pwd)"
if [ -z "${STEAMAPPS:-}" ]; then
  for d in "$HOME/.steam/debian-installation" "$HOME/.steam/steam" "$HOME/.local/share/Steam" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
    STEAMAPPS="$d/steamapps"
    [ -d "$STEAMAPPS/common/ASTRONEER" ] && break
  done
fi
GAME="${ASTRO_DIR:-$STEAMAPPS/common/ASTRONEER}"
SAVED="${ASTRO_SAVED:-$STEAMAPPS/compatdata/361420/pfx/drive_c/users/steamuser/AppData/Local/Astro/Saved}"
BIN="$GAME/Astro/Binaries/Win64"
URL=https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v4.0.0/UE4SS_v4.0.0.zip
SHA=251ad0d1381a241750e036f5918cbf2b5d7ec58ebc608cb2dd09d459d0c81e45
MARK="$BIN/ue4ss/.instalado-por-PortalArch"

[ -f "$BIN/Astro-Win64-Shipping.exe" ] || { echo "No encuentro el juego en $GAME. Indica su carpeta con ASTRO_DIR=... (y las partidas con ASTRO_SAVED=...)" >&2; exit 1; }
# Linux recorta el nombre del proceso a 15 caracteres.
if pgrep -x 'Astro-Win64-Shi|Astro[.]exe' >/dev/null; then echo "Cierra ASTRONEER antes de continuar" >&2; exit 1; fi

if [ "${1:-}" = --uninstall ]; then
  rm -f "$GAME/Astro/Content/Paks/PortalArch_P.pak"
  if [ -d "$BIN/ue4ss/Mods/PortalArch" ]; then
    [ -f "$BIN/ue4ss/Mods/PortalArch/links.lua" ] && cp "$BIN/ue4ss/Mods/PortalArch/links.lua" "$HERE/links.lua.bak"
    rm -r "$BIN/ue4ss/Mods/PortalArch"
  fi
  # UE4SS solo se borra si lo puso este script y no hay mods ajenos.
  if [ -f "$MARK" ]; then
    extra="$(comm -13 <(sort "$MARK") <(ls "$BIN/ue4ss/Mods" | sort))"
    if [ -z "$extra" ]; then rm -r "$BIN/ue4ss" "$BIN/dwmapi.dll"; else echo "Dejo UE4SS: hay otros mods: $extra"; fi
  fi
  echo "Desinstalado."; exit 0
fi

[ -d "$SAVED/SaveGames" ] || { echo "No encuentro las partidas en $SAVED. Indica su carpeta con ASTRO_SAVED=..." >&2; exit 1; }

# El objeto del catálogo se genera con los datos de esta copia del juego. Lleva copias de sus listas, así que se
# rehace cuando cambia el juego o el generador.
PAKS="$GAME/Astro/Content/Paks"
ORIG="$PAKS/pakchunk0-WindowsNoEditor.pak"
STAMP="$(stat -L -c %s "$ORIG") $(cat "$HERE/pak/build.py" "$HERE/pak/uasset.py" | sha256sum | cut -c1-16)"
if [ ! -f "$HERE/dist/PortalArch_P.pak" ] || [ "$(cat "$HERE/dist/version.txt" 2>/dev/null)" != "$STAMP" ]; then
  REPAK="${REPAK:-$(command -v repak || true)}"
  [ -n "$REPAK" ] && [ -x "$REPAK" ] || {
    echo "Hace falta repak (https://github.com/trumank/repak/releases). Si no está en el PATH: REPAK=/ruta/a/repak ./install.sh" >&2; exit 1; }
  echo "Generando el objeto Portal XL desde tu copia del juego..."
  mkdir -p "$HERE/dist"
  python3 "$HERE/pak/build.py" "$REPAK" "$ORIG" "$HERE/dist/PortalArch_P.pak.tmp" || { echo "No se ha podido generar: puede que esta versión del juego no sea compatible" >&2; exit 1; }
  mv "$HERE/dist/PortalArch_P.pak.tmp" "$HERE/dist/PortalArch_P.pak"
  echo "$STAMP" > "$HERE/dist/version.txt"
fi

BACK="$HERE/backups/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACK"
cp -a "$SAVED/SaveGames" "$BACK/"
echo "Copia de las partidas: $BACK"

if [ ! -e "$BIN/ue4ss" ] && [ ! -e "$BIN/dwmapi.dll" ]; then
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  if [ -n "${UE4SS_ZIP:-}" ]; then cp "$UE4SS_ZIP" "$TMP/u.zip"; else curl -fsSL -o "$TMP/u.zip" "$URL"; fi
  echo "$SHA  $TMP/u.zip" | sha256sum -c --quiet
  unzip -q "$TMP/u.zip" -d "$BIN"
  ls "$BIN/ue4ss/Mods" > "$MARK"
  sed -i -E 's/^MajorVersion =.*/MajorVersion = 4/; s/^MinorVersion =.*/MinorVersion = 27/; s/^EnableHotReloadSystem =.*/EnableHotReloadSystem = 1/' "$BIN/ue4ss/UE4SS-settings.ini"
  sed -i -E 's/^(CheatManagerEnablerMod|ConsoleCommandsMod|ConsoleEnablerMod|BPML_GenericFunctions|BPModLoaderMod) : 1/\1 : 0/' "$BIN/ue4ss/Mods/mods.txt"
else
  echo "UE4SS ya estaba instalado: no lo toco."
fi

DEST="$BIN/ue4ss/Mods/PortalArch"
mkdir -p "$DEST/Scripts"
cp "$HERE"/PortalArch/Scripts/*.lua "$DEST/Scripts/"
cp "$HERE/PortalArch/enabled.txt" "$DEST/"
cp "$HERE/dist/PortalArch_P.pak" "$PAKS/"
[ -f "$DEST/config.lua" ] || cp "$HERE/PortalArch/config.lua" "$DEST/"
echo 'Instalado. En Steam > ASTRONEER > Propiedades > Parámetros de lanzamiento pon:'
echo '  WINEDLLOVERRIDES="dwmapi=n,b" %command%'
