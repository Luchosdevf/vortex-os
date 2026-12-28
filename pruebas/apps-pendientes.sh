#!/usr/bin/env bash
# Prueba de las apps elegidas en el instalador que no se pudieron bajar: vortex-post-instalacion las anota en el
# disco nuevo y «vortex actualizar» (paquetes_nuevos) las instala. Todo falso: no instala nada.
#
#   pruebas/apps-pendientes.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "${T:?}"' EXIT
FALLOS=0
probar() { # probar DESCRIPCIÓN comando...
  if "${@:2}"; then echo "  ok  $1"; else echo "  MAL $1"; FALLOS=$((FALLOS + 1)); fi
}
POST="$AQUI/iso/airootfs/usr/local/bin/vortex-post-instalacion"
anotar() { rm -rf "${T:?}/raiz"; mkdir -p "$T/raiz" "$T/live"; VORTEX_EDICION_LIVE="$T/live" VORTEX_CALAMARES_LOG="$1" bash "$POST" edicion "$T/raiz" >/dev/null 2>&1; }
LISTA="$T/raiz/var/lib/vortex/apps-pendientes"

echo "== Lo que anota el instalador"
cat >"$T/log" <<'L'
=== START CALAMARES 3.4.2
2026-12-28 - 02:34:32 [2]: WARNING: [PYTHON JOB]: "Could not install package del-intento-anterior"
=== START CALAMARES 3.4.2
2026-12-28 - 03:34:32 [2]: WARNING: [PYTHON JOB]: "Could not install package jdk-openjdk"
2026-12-28 - 03:35:32 [2]: WARNING: [PYTHON JOB]: "Could not install package gtk3+x"
2026-12-28 - 03:36:32 [2]: WARNING: [PYTHON JOB]: "Could not install package jdk-openjdk"
L
anotar "$T/log"; probar "la edición termina bien" test $? = 0
probar "solo las del último intento, una vez cada una" test "$(paste -sd' ' "$LISTA" 2>/dev/null)" = "gtk3+x jdk-openjdk"
echo "=== START CALAMARES 3.4.2" >"$T/limpio"
anotar "$T/limpio"; probar "si todo se bajó, no anota nada" test ! -e "$LISTA"
anotar "$T/no-existe"; probar "sin registro, la edición sigue bien" test $? = 0 -a ! -e "$LISTA"

echo "== Lo que hace «vortex actualizar»"
# shellcheck source=/dev/null
source <(sed -n '/^paquetes_nuevos()/,/^}/p' "$AQUI/bin/vortex")
declare -F paquetes_nuevos >/dev/null || { echo "  MAL no encontré paquetes_nuevos en bin/vortex"; exit 1; }
# Los usa la función de bin/vortex.
# shellcheck disable=SC2034
PAQUETES_NUEVOS=()
export VORTEX_APPS_PENDIENTES="$T/anotadas"
aviso() { :; }
hay_intel() { return 1; }
firefox_idioma() { :; }
sudo() { "$@"; }
pacman() {
  local p
  case "$1" in
    -Q) for p in "${@:2}"; do [[ " $PUESTOS " == *" $p "* ]] || return 1; done ;;
    -S) shift 3; for p in "$@"; do [[ "$p" != "$ROTO" ]] || return 1; done; PUESTOS+=" $*"; PEDIDOS+=" $*" ;;
  esac
}
caso() { PUESTOS="$1" ROTO="$2" PEDIDOS=""; printf '%s\n' "${@:3}" >"$T/anotadas"; paquetes_nuevos >"$T/sale" 2>&1; }
caso "steam" "" jdk-openjdk steam
probar "instala la que falta y solo esa" test "$PEDIDOS" = " jdk-openjdk"
probar "y lo dice" grep -q "jdk-openjdk" "$T/sale"
probar "al quedar todas, borra la lista" test ! -e "$T/anotadas"
caso "steam jdk-openjdk" "" jdk-openjdk steam
probar "si ya estaban, no pide nada y borra la lista" test -z "$PEDIDOS" -a ! -e "$T/anotadas"
caso "" "jdk-openjdk" jdk-openjdk steam
probar "si una falla, pone las demás" test "$PEDIDOS" = " steam"
probar "y la lista se queda para la próxima" test -s "$T/anotadas"
caso "" "" "-Rns" "a;b" '$(x)' ""
probar "un nombre raro no llega a pacman" test -z "$PEDIDOS"

((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS fallos"; exit 1; }
