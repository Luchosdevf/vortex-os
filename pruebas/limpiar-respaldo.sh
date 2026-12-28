#!/usr/bin/env bash
# «vortex limpiar» dos veces: el respaldo de /etc/default/grub sigue siendo el de antes de la primera. Solo corre
# la sección de GRUB, sobre un archivo en una carpeta temporal y con grub-mkconfig falso.
#
#   pruebas/limpiar-respaldo.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-limpiar.XXXXXX")"
trap 'rm -rf "$T"' EXIT
printf 'GRUB_TIMEOUT=5\n#GRUB_TIMEOUT_STYLE=menu\nGRUB_DISTRIBUTOR="Arch"\n' >"$T/grub"
cp "$T/grub" "$T/antes"
sed -n '/^# --- 3\. GRUB directo/,/^# --- 4\./p' "$AQUI/bin/vortex-limpiar" |
  sed "s|/etc/default/grub-btrfs/config|$T/grub-btrfs|g; s|/etc/default/grub|$T/grub|g" >"$T/seccion.sh"
for _ in 1 2; do
  PRUEBA=0 bash -c 'paso() { :; }; info() { :; }; seguir() { :; }; grub-mkconfig() { :; }; . "$1"' _ "$T/seccion.sh"
done
FALLOS=0
if grep -qx 'GRUB_TIMEOUT=0' "$T/grub" && cmp -s "$T/grub.antes-vortex" "$T/antes"; then
  echo "  ok  el respaldo de GRUB es el de antes"
else
  echo "  MAL el respaldo quedó así:"
  cat "$T/grub.antes-vortex"
  FALLOS=1
fi
# No se puede guardar la copia (disco lleno): no se edita, y se dice.
cp "$T/antes" "$T/grub"; rm -f "$T/grub.antes-vortex"
salida="$(PRUEBA=0 bash -c 'paso() { :; }; info() { echo "$*"; }; seguir() { :; }; grub-mkconfig() { echo rehecho; }; cp() { return 1; }; . "$1"' _ "$T/seccion.sh")"
if cmp -s "$T/grub" "$T/antes" && [[ "$salida" == *"no toqué el arranque"* && "$salida" != *rehecho* ]]; then
  echo "  ok  sin copia no se edita GRUB, y lo dice"
else
  echo "  MAL sin copia se editó (o no lo dijo): $salida"
  FALLOS=1
fi
((FALLOS == 0)) && echo "Todo bien" || exit 1
