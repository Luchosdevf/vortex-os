#!/usr/bin/env bash
# Sin internet y con «general» sin sentido en los ajustes, el clima y la ubicación se llamaban entre sí sin fin
# (cientos de procesos, aun con el shell cerrado).
# Uso: bash pruebas/clima-bucle.sh
set -u
cd "$(dirname "$0")/.." || exit 1
command -v jq >/dev/null || { echo "OMITIDA: falta jq"; exit 0; }
T=$(mktemp -d)
trap 'pkill -f "$T/src/scripts" 2>/dev/null; sleep 0.3; rm -rf "$T"' EXIT
mal=0
cp -R "${SRCDIR:-shell/src}" "$T/src"
mkdir -p "$T/bin"
# curl falso: sin internet, y cuenta las veces.
printf '#!/bin/sh\necho x >>"%s/veces"\nexit 7\n' "$T" >"$T/bin/curl"; chmod +x "$T/bin/curl"

caso() { # nombre ajustes
  local c=$T/$1; mkdir -p "$c/.config/serpantinum"; : >"$T/veces"
  printf '%s' "$2" >"$c/.config/serpantinum/settings.json"
  env -u QS_SETTINGS PATH="$T/bin:$PATH" HOME="$c" XDG_RUNTIME_DIR="$c" XDG_CACHE_HOME="$c/.cache" XDG_STATE_HOME="$c/.state" \
    timeout 20 bash "$T/src/scripts/weather.sh" --getdata >/dev/null 2>&1
  sleep 6
  local a b; a=$(wc -l <"$T/veces"); sleep 3; b=$(wc -l <"$T/veces")
  if [[ $a == "$b" && $a -le 12 ]]; then echo "  ok   «general» $1: se rinde ($a intentos)"
  else echo "  MAL  «general» $1: $a intentos y a los 3 s ya $b"; mal=1; pkill -f "$T/src/scripts"; sleep 0.5; fi
  if jq -e '.general | type == "object"' "$c/.config/serpantinum/settings.json" >/dev/null 2>&1; then echo "  ok   y los ajustes quedan bien"
  else echo "  MAL  general quedó $(jq -c .general "$c/.config/serpantinum/settings.json")"; mal=1; fi
}
caso texto '{"general":"x"}'
caso vacio '{"general":""}'
caso sano '{}'
if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
