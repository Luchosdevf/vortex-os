#!/usr/bin/env bash
# shellcheck disable=SC2016
# Que un corte nunca deje la PC sin con qué arrancar. Se mata al programa antes de CADA una de sus órdenes (y
# aparte se le llena el disco), y después de cada vez tiene que quedar algo completo: una entrada cuyo kernel e
# initramfs están, o (Secure Boot) un BOOTX64.EFI que puede abrir algo. Todo en carpetas temporales.
#
#   pruebas/arranque-cortes.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-cortes.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }

mkdir -p "$T/shim"
falso() { printf '#!/bin/sh\n%s\n' "$2" >"$T/shim/$1"; chmod +x "$T/shim/$1"; }
falso lsinitcpio '! grep -q cortado "$1"'
falso mkinitcpio '[ -n "$FAKE_MKINITCPIO_FALLA" ] || echo bien >"$R/boot/initramfs-$2.img"'
falso lspci 'true'
falso sbsign 'while [ $# -gt 1 ]; do [ "$1" = --output ] && s="$2"; shift; done
{ echo firmado; cat "$1"; } >"$s"'
falso sbverify 'exit 1'
falso mokutil 'exit 1'
falso sudo 'exec "$@"'
falso bootctl 'case "$1" in -x) exit 1 ;; -p) echo "$R/boot" ;; esac'
# BASH_ENV: mata al programa (como un corte) antes de la orden número $CORTE.
printf 'if [[ -n "${CORTE:-}" ]]; then set -T; _n=0; trap %s DEBUG; fi\n' "'((++_n != CORTE)) || kill -9 \$\$'" >"$T/corte.sh"

# cortar NOMBRE PREPARAR CORRER SIRVE
cortar() {
  local n rc primero=""
  for ((n = 1; n < 2000; n++)); do
    "$2"
    CORTE=$n "$3" >/dev/null 2>&1
    rc=$?
    "$4" || { primero="$n"; break; }
    ((rc == 137)) || break
  done
  if [[ -z "$primero" ]] && ((n < 2000)); then
    bien "$1: cortando en cualquiera de sus $((n - 1)) pasos queda con qué arrancar"
  else
    mal "$1: cortando antes del paso ${primero:-?} no queda con qué arrancar: $(cd "$R/boot" 2>/dev/null && find . -type f -size +0 | sort | tr '\n' ' ')"
  fi
  # Sin un corte, pero sin que se pueda escribir nada (disco lleno).
  "$2"
  (trap '' XFSZ; ulimit -f 0; "$3") 2>/dev/null | cat >/dev/null
  "$4" && bien "$1: con el disco lleno queda con qué arrancar" || mal "$1: con el disco lleno no queda con qué arrancar"
}

# --- Las entradas de systemd-boot -----------------------------------------------------------------------------
R="$T/raiz"
export R
# ¿La entrada tiene todo lo que nombra, completo?
entrada_completa() {
  local clave ruta n=0
  [[ -e "$1" ]] || return 1
  while read -r clave ruta _; do
    case "$clave" in
      linux) [[ -s "$R/boot$ruta" ]] || return 1; n=$((n + 1)) ;;
      initrd) [[ -s "$R/boot$ruta" ]] && ! grep -q cortado "$R/boot$ruta" || return 1; n=$((n + 1)) ;;
    esac
  done <"$1"
  ((n >= 2))
}
hay_entrada() {
  local e
  for e in "$R"/boot/loader/entries/*.conf; do
    entrada_completa "$e" && return 0
  done
  return 1
}
# Como deja Calamares el disco: sus entradas con copias propias, y los kernels en /boot.
calamares() {
  rm -rf "$R"
  mkdir -p "$R/boot/loader/entries" "$R/etc/kernel" "$R/sys/firmware/efi" "$R/boot/abc123/7.3-cachyos"
  local k v
  for k in linux-cachyos:7.3-cachyos linux:7.3-arch; do
    v="${k#*:}"; k="${k%:*}"
    mkdir -p "$R/usr/lib/modules/$v"
    echo "$k" >"$R/usr/lib/modules/$v/pkgbase"
    echo "kernel $k" >"$R/usr/lib/modules/$v/vmlinuz"
    cp "$R/usr/lib/modules/$v/vmlinuz" "$R/boot/vmlinuz-$k"
    echo bien >"$R/boot/initramfs-$k.img"
  done
  echo abc123 >"$R/etc/machine-id"
  echo kernel >"$R/boot/abc123/7.3-cachyos/linux"
  echo bien >"$R/boot/abc123/7.3-cachyos/initrd"
  printf 'title Arch Linux\nlinux /abc123/7.3-cachyos/linux\ninitrd /abc123/7.3-cachyos/initrd\noptions root=UUID=1234 rw\n' \
    >"$R/boot/loader/entries/abc123-7.3-cachyos.conf"
}
reinstalar() {
  calamares
  printf 'title Vortexine\nlinux /vmlinuz-linux-cachyos\ninitrd /initramfs-linux-cachyos.img\noptions root=UUID=1234 rw\n' \
    >"$R/boot/loader/entries/vortex-os.conf"
}
rehacer() { calamares; echo cortado >"$R/boot/initramfs-linux-cachyos.img"; echo cortado >"$R/boot/initramfs-linux.img"; }
arranque() { PATH="$T/shim:$PATH" VORTEX_RAIZ="$R" BASH_ENV="$T/corte.sh" bash "$AQUI/iso/airootfs/usr/local/bin/vortex-post-instalacion" arranque; }

echo "== vortex-post-instalacion arranque"
cortar "instalación" calamares arranque hay_entrada
cortar "reinstalación" reinstalar arranque hay_entrada
cortar "rehaciendo los initramfs" rehacer arranque hay_entrada
calamares; arranque >/dev/null 2>&1
if entrada_completa "$R/boot/loader/entries/vortex-os.conf" && entrada_completa "$R/boot/loader/entries/vortex-os-arch.conf" &&
  [[ "$(ls "$R/boot/loader/entries" | tr '\n' ' ')" == "vortex-os-arch.conf vortex-os.conf " && ! -e "$R/boot/abc123" ]]; then
  bien "sin cortes: quedan las dos de Vortexine's y nada de sobra"
else
  mal "sin cortes: $(find "$R/boot" | tr '\n' ' ')"
fi
calamares; echo ker >"$R/boot/vmlinuz-linux-cachyos"; arranque >/dev/null 2>&1
if [[ "$(cat "$R/boot/vmlinuz-linux-cachyos")" == "kernel linux-cachyos" ]] && entrada_completa "$R/boot/loader/entries/vortex-os.conf"; then
  bien "un kernel cortado se vuelve a copiar antes de ponerlo en el menú"
else
  mal "puso en el menú un kernel cortado: $(cat "$R/boot/vmlinuz-linux-cachyos")"
fi

# --- Secure Boot ------------------------------------------------------------------------------------------------
echo "== vortex-firmar preparar"
if [[ -d /sys/firmware/efi ]]; then
  # La llave se hace una vez (openssl tarda) y se copia en cada intento.
  mkdir -p "$T/llave"
  openssl req -newkey rsa:2048 -nodes -keyout "$T/llave/MOK.key" -new -x509 -sha256 -days 30 -subj /CN=prueba \
    -out "$T/llave/MOK.crt" >/dev/null 2>&1
  sb() {
    rm -rf "$R"
    mkdir -p "$R/boot/EFI/BOOT" "$R/usr/share/shim-signed" "$R/usr/lib/systemd/boot/efi"
    cp -R "$T/llave" "$R/llave"
    echo shim >"$R/usr/share/shim-signed/shimx64.efi"
    echo mm >"$R/usr/share/shim-signed/mmx64.efi"
    echo sdboot | tee "$R/usr/lib/systemd/boot/efi/systemd-bootx64.efi" >"$R/boot/EFI/BOOT/BOOTX64.EFI"
    echo kernel >"$R/boot/vmlinuz-linux-cachyos"
  }
  preparar() { PATH="$T/shim:$PATH" VORTEX_RAIZ="$R" VORTEX_SB_LLAVE_DIR="$R/llave" BASH_ENV="$T/corte.sh" bash "$AQUI/bin/vortex-firmar" preparar; }
  sb_arranca() {
    local d="$R/boot/EFI/BOOT"
    grep -q kernel "$R/boot/vmlinuz-linux-cachyos" || return 1
    [[ "$(cat "$d/BOOTX64.EFI")" == sdboot ]] && return 0
    [[ "$(cat "$d/BOOTX64.EFI")" == shim && -s "$d/mmx64.efi" && "$(head -1 "$d/grubx64.efi" 2>/dev/null)" == firmado ]]
  }
  cortar "Secure Boot" sb preparar sb_arranca
else
  echo "  --  sin UEFI: se salta vortex-firmar"
fi

# --- La entrada que pone install.sh ----------------------------------------------------------------------------
echo "== install.sh: la entrada de linux-cachyos"
sin_entrada() {
  calamares
  rm -rf "$R/boot/abc123" "$R/boot/loader/entries"/*
  printf 'title Arch Linux\nlinux /vmlinuz-linux\ninitrd /initramfs-linux.img\noptions root=UUID=1234 rw\n' >"$R/boot/loader/entries/arch.conf"
}
# Una vortex-os.conf que ya sirve con otro kernel: se reemplaza sin dejarla a medias.
con_vieja() {
  sin_entrada
  printf 'title Vortexine\nlinux /vmlinuz-linux\ninitrd /initramfs-linux.img\noptions root=UUID=1234 rw\n' >"$R/boot/loader/entries/vortex-os.conf"
}
cachyos() {
  PATH="$T/shim:$PATH" BASH_ENV="$T/corte.sh" bash -c '
    set -uo pipefail
    VORTEX_DRY_RUN=0
    . "$1/install/lib.sh"
    entrada_cachyos' _ "$AQUI"
}
vieja_entera() {
  local e="$R/boot/loader/entries/vortex-os.conf"
  [[ -e "$R/boot/loader/entries/arch.conf" ]] && entrada_completa "$e"
}
cortar "install.sh" sin_entrada cachyos hay_entrada
cortar "install.sh con una vortex-os.conf de antes (la de por defecto)" con_vieja cachyos vieja_entera

echo
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS fallos"; exit 1; }
