#!/usr/bin/env bash
# Un corte a mitad de la copia del kernel a /boot lo deja más chico, no vacío: «vortex actualizar» lo nota (y
# reinstala ese kernel). Funciones de bin/vortex en una raíz de prueba.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-cortado.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
# shellcheck source=/dev/null
source <(sed -n '/^arranque_incompleto()/,/^}/p' "$AQUI/bin/vortex")
sudo() { "$@"; }
# lsinitcpio de mentira: entero si termina en «fin» (así la prueba no depende de que la máquina lo tenga).
lsinitcpio() { [[ "$(tail -c 3 "$1")" == fin ]]; }
export RAIZ="$T"
# shellcheck disable=SC2034 # las lee la función de bin/vortex
CORTE=0
# shellcheck disable=SC2034
ARRANQUE_BIEN=" "
mkdir -p "$T/boot" "$T/etc/mkinitcpio.d" "$T/usr/lib/modules/7-c"
echo linux-cachyos >"$T/usr/lib/modules/7-c/pkgbase"
head -c 5000 /dev/urandom >"$T/usr/lib/modules/7-c/vmlinuz"
printf 'ALL_kver="/boot/vmlinuz-linux-cachyos"\ndefault_image="/boot/initramfs-linux-cachyos.img"\n' >"$T/etc/mkinitcpio.d/linux-cachyos.preset"
echo -n "i fin" >"$T/boot/initramfs-linux-cachyos.img"
caso() { head -c "$1" "$T/usr/lib/modules/7-c/vmlinuz" >"$T/boot/vmlinuz-linux-cachyos"; arranque_incompleto linux-cachyos; }
caso 5000 && mal "uno entero se da por malo" || bien "el kernel entero está bien"
caso 1200 && bien "uno cortado se reinstala" || mal "uno cortado pasa por bueno"
# Con Secure Boot la copia firmada es más grande que la del paquete: está bien.
{ cat "$T/usr/lib/modules/7-c/vmlinuz"; echo firma; } >"$T/boot/vmlinuz-linux-cachyos"
arranque_incompleto linux-cachyos && mal "el firmado se da por malo" || bien "el firmado (más grande) está bien"

# El initramfs cortado a la mitad. Con un lsinitcpio de mentira (el de verdad falla igual con uno cortado) y,
# si esta máquina lo tiene, también con el de verdad sobre una imagen como las de mkinitcpio.
I="$T/boot/initramfs-linux-cachyos.img"
caso 5000
printf 'imagen fin' >"$I"
arranque_incompleto linux-cachyos && mal "el initramfs entero se da por malo" || bien "el initramfs entero está bien"
printf 'imagen' >"$I"
arranque_incompleto linux-cachyos && bien "el initramfs cortado se reinstala" || mal "el initramfs cortado pasa por bueno"
unset -f lsinitcpio
if command -v lsinitcpio >/dev/null && command -v bsdcpio >/dev/null && command -v zstd >/dev/null; then
  mkdir -p "$T/m/usr/bin"
  head -c 2000000 /dev/urandom >"$T/m/usr/bin/a"
  (cd "$T/m" && find . -mindepth 1 | bsdcpio -o -H newc --quiet) | zstd -q >"$T/entero"
  cp "$T/entero" "$I"
  arranque_incompleto linux-cachyos && mal "lsinitcpio de verdad: el entero se da por malo" || bien "lsinitcpio de verdad: entero"
  head -c 1000000 "$T/entero" >"$I"
  arranque_incompleto linux-cachyos && bien "lsinitcpio de verdad: cortado" || mal "lsinitcpio de verdad: el cortado pasa"
fi
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS MAL"; exit 1; }
