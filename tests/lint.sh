#!/usr/bin/env bash
# Errores de sintaxis y variables globales sin declarar (un módulo que olvida un «local» o un require).
# Uso: tests/lint.sh [luac]
set -uo pipefail
cd "$(dirname "$0")/.."
LUAC="${1:-luac5.4}"
KNOWN=' require print pairs next ipairs pcall xpcall error type tostring tonumber string table math os io debug load dofile setmetatable
 StaticFindObject FindAllOf LoadAsset FName FText RegisterHook RegisterKeyBind Key ExecuteInGameThread LoopInGameThreadAfterFrames ModRef '
bad=0
for f in PortalArch/Scripts/*.lua; do
  "$LUAC" -p "$f" || { bad=1; continue; }
  for g in $("$LUAC" -l -p "$f" | grep -E '[GS]ETTABUP.*_ENV' | sed -E 's/.*_ENV "([^"]+)".*/\1/' | sort -u); do
    [[ "$KNOWN" =~ [[:space:]]"$g"[[:space:]] ]] || { echo "$f: global sin declarar: $g"; bad=1; }
  done
done
[ $bad = 0 ] && echo "lint OK"
exit $bad
