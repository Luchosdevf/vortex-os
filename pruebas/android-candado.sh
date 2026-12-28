#!/usr/bin/env bash
# «Preparar Android» (desde la tienda) mientras «vortex actualizar» tiene ocupado pacman: tiene que decir que hay
# otra instalación en marcha, no solo que no pudo. Con un pacman falso: no instala nada.
#
#   pruebas/android-candado.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-android-candado.XXXXXX")"
trap 'rm -rf "$T"' EXIT
fallos=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; fallos=$((fallos + 1)); }

mkdir -p "$T/bin" "$T/raiz/var/lib/pacman"
printf '#!/bin/sh\necho "error: no se pudo bloquear la base" >&2\nexit 1\n' >"$T/bin/pacman"
chmod +x "$T/bin/pacman"
if ((EUID != 0)) && ! unshare -r true 2>/dev/null; then echo "OMITIDA: hace falta root de mentira (unshare -r)"; exit 0; fi
como_root() { if ((EUID == 0)); then "$@"; else unshare -r "$@"; fi; }
preparar() {
  PATH="$T/bin:$PATH" VORTEX_RAIZ="$T/raiz" VORTEX_LITE_MARCA="$T/no" como_root bash "$AQUI/bin/vortex-android" preparar-root alguien 2>&1
}

: >"$T/raiz/var/lib/pacman/db.lck"
salida="$(preparar)"
[[ $? -ne 0 && $(tail -n 1 <<<"$salida") == *"otra instalación"* ]] && bien "con pacman ocupado lo dice" || mal "salió: $salida"
rm "$T/raiz/var/lib/pacman/db.lck"
salida="$(preparar)"
[[ $? -ne 0 && $(tail -n 1 <<<"$salida") == *"no pude instalar Waydroid"* ]] && bien "si falla por otra cosa, como antes" || mal "salió: $salida"

((fallos)) && { echo "FALLARON $fallos"; exit 1; }
echo "Todo bien"
