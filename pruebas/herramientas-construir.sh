#!/usr/bin/env bash
# «vortex actualizar» en una PC a la que le quitaron base-devel: lo vuelve a poner antes de construir, y si ya está no
# llama a pacman. Todo falso: no toca tu sistema.
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
FALLOS=0
probar() { if eval "$2"; then printf '  ok  %s\n' "$1"; else printf '  MAL %s\n' "$1"; FALLOS=$((FALLOS + 1)); fi; }
mkdir "$T/bin"
printf '#!/bin/bash\necho "$*" >>"%s/pedido"\nexit "${SALE:-0}"\n' "$T" >"$T/bin/sudo"
chmod +x "$T/bin/sudo"
{ echo 'aviso() { echo "AVISO $*"; }'; sed -n '/^herramientas_de_construir()/,/^}/p' "$AQUI/bin/vortex"; echo 'set -e; herramientas_de_construir; echo SIGUE'; } >"$T/f.sh"
correr() { : >"$T/pedido"; PATH="$T/bin" SALE="${1:-0}" /bin/bash "$T/f.sh" >"$T/sale" 2>&1; }

correr
probar "sin fakeroot pide base-devel" 'grep -qx "pacman -S --needed --noconfirm base-devel" "$T/pedido"'
probar "y sigue" 'grep -qx SIGUE "$T/sale"'
correr 1
probar "si no se puede, lo dice y sigue (la base se queda como estaba)" 'grep -q "^AVISO no pude instalar base-devel" "$T/sale" && grep -qx SIGUE "$T/sale"'
for c in fakeroot gcc make strip; do ln -s /bin/true "$T/bin/$c"; done
correr
probar "con todo puesto no llama a pacman" '[[ ! -s "$T/pedido" ]] && [[ "$(cat "$T/sale")" == SIGUE ]]'
probar "se revisa justo antes de construir la base" 'grep -A1 "^  herramientas_de_construir$" "$AQUI/bin/vortex" | grep -q "aplicar_base"'
((FALLOS == 0)) && echo "Todo bien." || { echo "$FALLOS fallos."; exit 1; }
