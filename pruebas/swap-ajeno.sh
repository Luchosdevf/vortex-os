#!/usr/bin/env bash
# vortex-utiles swap: un /swap/swapfile que no creó Vortex no se borra ni se enciende.
# Corre como root en un espacio de montajes propio (tmpfs encima de /swap, /etc/systemd/system y
# /var/lib/vortex), con systemctl y compañía falsos: no toca el sistema. Si no puede aislarse, se salta.
#
#   pruebas/swap-ajeno.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export VORTEX_RUST_BIN="${VORTEX_RUST_BIN:-${CARGO_TARGET_DIR:-$AQUI/rust/target}/debug}"
[[ -x "$VORTEX_RUST_BIN/vortex-utiles" ]] || (cd "$AQUI/rust" && cargo build -q -p vortex-utiles) || exit 1

if [[ "${1:-}" != dentro ]]; then
  # Solo donde no hay un /swap de verdad que las carpetas vacías puedan confundir.
  if ((EUID != 0)) || [[ -e /swap ]] || ! unshare -m --propagation unchanged true 2>/dev/null; then
    echo "swap-ajeno: hace falta root, unshare y que no exista /swap; se salta"
    exit 0
  fi
  creada=0
  [[ -d /var/lib/vortex ]] || { mkdir -p /var/lib/vortex && creada=1; }
  mkdir /swap
  unshare -m --propagation unchanged bash "${BASH_SOURCE[0]}" dentro
  rc=$?
  rmdir /swap
  ((creada)) && rmdir /var/lib/vortex
  exit "$rc"
fi

mount -t tmpfs tmpfs /swap && mount -t tmpfs tmpfs /etc/systemd/system && mount -t tmpfs tmpfs /var/lib/vortex || exit 1
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
for f in systemctl swapoff swapon mkswap fallocate btrfs; do
  printf '#!/bin/sh\nexit 0\n' >"$T/bin/$f"
  chmod +x "$T/bin/$f"
done
swap() { PATH="$T/bin:$PATH" "$VORTEX_RUST_BIN/vortex-utiles" swap "$@"; }
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
UNIDAD=/etc/systemd/system/swap-swapfile.swap

echo mio >/swap/swapfile
swap apagar >/dev/null
[[ "$(cat /swap/swapfile 2>/dev/null)" == mio ]] && bien "«apagar» no borra un swapfile que puso la persona" || mal "borró el swapfile ajeno"
swap encender >/dev/null
[[ -f /swap/swapfile && ! -e "$UNIDAD" ]] && bien "y «encender» no se lo apropia" || mal "se quedó con el swapfile ajeno"
printf '# mi unidad\n[Swap]\nWhat=/swap/swapfile\n' >"$UNIDAD"
swap apagar >/dev/null
[[ -f /swap/swapfile && -f "$UNIDAD" ]] && bien "ni borra una unidad escrita a mano" || mal "borró la unidad de la persona"

# El de Vortex (las instalaciones anteriores solo tienen la unidad con su encabezado) sí se quita.
printf "# Vortexine's OS: memoria de respaldo en disco.\n" >"$UNIDAD"
swap apagar >/dev/null
[[ ! -e /swap/swapfile && ! -e "$UNIDAD" ]] && bien "el que puso Vortex sí se quita" || mal "no quitó el propio"
echo nuestro >/swap/swapfile
touch /var/lib/vortex/swap-creado
swap apagar >/dev/null
[[ ! -e /swap/swapfile && ! -e /var/lib/vortex/swap-creado ]] && bien "y el que quedó a medias, con su marca" || mal "dejó el propio a medias"

# «estado» con /proc/swaps falso: no presume como suyo (ni con su prioridad) el de la persona.
printf 'Filename Type Size Used Priority\n/swap/swapfile file 4194300 0 -2\n' >"$T/swaps"
rm -f "$UNIDAD"
if mount --bind "$T/swaps" /proc/swaps 2>/dev/null; then
  s="$(swap estado)"
  [[ "$s" == "encendido: 4 GB"*"no lo puso Vortex"* && "$s" != *"prioridad"* ]] &&
    bien "«estado» dice que el swapfile no es de Vortex" || mal "estado: $s"
  touch /var/lib/vortex/swap-creado
  s="$(swap estado)"
  [[ "$s" == *"después de zram (prioridad 10)"* ]] && bien "y el propio como siempre" || mal "estado: $s"
  umount /proc/swaps
else
  echo "  (no pude fingir /proc/swaps; «estado» sin probar)"
fi

((FALLOS)) && { echo "$FALLOS pruebas fallaron."; exit 1; }
echo "Todas las pruebas pasaron."
