#!/usr/bin/env bash
# Instalar junto a otro CachyOS que usa la misma partición EFI: install.sh no empieza y el paso «kernel» se detiene antes de tocar su
# vmlinuz. Si lo que hay es de una instalación que ya no existe, sigue. findmnt y blkid son de mentira.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
POST="$AQUI/iso/airootfs/usr/local/bin/vortex-post-instalacion"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-dos.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
mkdir -p "$T/bin" "$T/dev"
touch "$T/dev/mio" "$T/dev/otro"
printf '#!/bin/sh\necho "%s/dev/mio"\n' "$T" >"$T/bin/findmnt"
printf '#!/bin/sh\ncase "$3" in UUID=OTRO) echo "%s/dev/otro";; UUID=MIO) echo "%s/dev/mio";; esac\n' "$T" "$T" >"$T/bin/blkid"
printf '#!/bin/sh\nexit 0\n' >"$T/bin/pacman"
chmod +x "$T/bin/"*

caso() { # UUID_DE_LA_ENTRADA (vacío: sin entrada)
  local r="$T/raiz"
  rm -rf "$r"
  mkdir -p "$r/usr/lib/modules/7/" "$r/usr/share/mkinitcpio" "$r/etc/mkinitcpio.d" "$r/boot/loader/entries"
  head -c 2000000 /dev/urandom >"$r/usr/lib/modules/7/vmlinuz"
  echo linux-cachyos >"$r/usr/lib/modules/7/pkgbase"
  echo "PRESETS=('default')" >"$r/usr/share/mkinitcpio/hook.preset"
  echo "kernel de antes" >"$r/boot/vmlinuz-linux-cachyos"
  [[ -z "$1" ]] || printf 'linux /vmlinuz-linux-cachyos\noptions root=UUID=%s rw\n' "$1" >"$r/boot/loader/entries/cachyos.conf"
  PATH="$T/bin:$PATH" VORTEX_RAIZ="$r" bash "$POST" kernel >"$T/salida" 2>&1
  RC=$?
}
intacto() { grep -qx 'kernel de antes' "$T/raiz/boot/vmlinuz-linux-cachyos"; }

caso OTRO
((RC != 0)) && intacto && bien "hay otro CachyOS: se detiene sin tocar su kernel" || mal "rc=$RC $(tail -2 "$T/salida")"
grep -q 'ya la usa otro CachyOS' "$T/salida" && bien "y dice qué hacer" || mal "no avisó"
caso MIO
((RC == 0)) && ! intacto && bien "la entrada es de este sistema: sigue" || mal "rc=$RC $(tail -2 "$T/salida")"
caso BORRADO
((RC == 0)) && ! intacto && bien "quedó de una instalación borrada: sigue" || mal "rc=$RC $(tail -2 "$T/salida")"
caso ""
((RC == 0)) && ! intacto && bien "sin entradas: sigue como antes" || mal "rc=$RC $(tail -2 "$T/salida")"

# install.sh sobre un Arch: un vmlinuz-linux-cachyos sin su paquete instalado es de otro sistema.
# shellcheck source=/dev/null
source <(sed -n '/^cachyos_ajeno()/,/^}/p' "$AQUI/install/lib.sh")
printf '#!/bin/sh\nexit 1\n' >"$T/bin/sudo"
chmod +x "$T/bin/sudo"
mkdir -p "$T/esp"
ajeno() { printf '#!/bin/sh\nexit %s\n' "$1" >"$T/bin/pacman"; PATH="$T/bin:$PATH" VORTEX_BOOT="$T/esp" cachyos_ajeno; }
ajeno 1 && mal "sin vmlinuz no hay nada ajeno" || bien "install.sh: sin ese vmlinuz sigue"
echo k >"$T/esp/vmlinuz-linux-cachyos"
ajeno 1 && bien "install.sh: vmlinuz sin paquete instalado: es de otro" || mal "no detectó el ajeno"
ajeno 0 && mal "con el paquete instalado es el nuestro" || bien "install.sh: con el paquete instalado es el nuestro"
grep -q 'cachyos_ajeno' "$AQUI/install/00-revisar.sh" && bien "install.sh lo revisa antes de instalar nada" || mal "00-revisar no lo llama"

# En el USB, antes de formatear: vortex-instalador lo avisa a la página «Tu disco».
# shellcheck source=/dev/null
source <(sed -n '/^hay_otro_cachyos()/,/^}/p' "$AQUI/iso/airootfs/usr/local/bin/vortex-instalador")
cat >"$T/bin/lsblk" <<'F'
#!/bin/sh
case "$*" in
  *NAME,TRAN*) echo "sda sata"; echo "sdb usb" ;;
  */dev/sda) echo "sda1 c12a7328-f81f-11d2-ba4b-00a0c93ec93b" ;;
  */dev/sdb) echo "sdb1 c12a7328-f81f-11d2-ba4b-00a0c93ec93b" ;;
esac
F
# «mount» de mentira: en el punto de montaje aparece lo que tenga $T/particion.
cat >"$T/bin/sudo" <<F
#!/bin/sh
shift
case "\$1" in
  mount) echo "\$4" >>"$T/montadas"; cp "$T"/particion/* "\$5" 2>/dev/null; exit 0 ;;
  umount) rm -f "\$2"/*; exit 0 ;;
  *) "\$@" ;;
esac
F
chmod +x "$T/bin/lsblk" "$T/bin/sudo"
mkdir -p "$T/particion"
mirar() { : >"$T/montadas"; PATH="$T/bin:$PATH" VORTEX_LSBLK="$T/bin/lsblk" hay_otro_cachyos; }
mirar && mal "sin kernel no avisa" || bien "USB: sin ese kernel no avisa"
echo k >"$T/particion/vmlinuz-linux-cachyos"
mirar && bien "USB: con un linux-cachyos ya puesto, avisa" || mal "no lo vio"
[[ "$(cat "$T/montadas")" == /dev/sda1 ]] && bien "USB: solo monta los discos internos" || mal "montó: $(tr '\n' ' ' <"$T/montadas")"
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS MAL"; exit 1; }
