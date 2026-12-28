#!/usr/bin/env bash
# Un corte entre actualizar el kernel y firmarlo no deja en /boot uno sin firmar. Firma de verdad (sbsign y
# openssl) en una carpeta de prueba; el «kernel» es un programa EFI cualquiera. La copia a /boot la hace aquí la
# prueba como la hace mkinitcpio, y se «corta la luz» justo después.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
PE=/usr/lib/systemd/boot/efi/systemd-bootx64.efi
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-firma.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
mkdir -p "$T/llave" "$T/raiz/boot" "$T/raiz/usr/lib/modules/7-cachyos" "$T/raiz/usr/lib/modules/7-eac"
openssl req -newkey rsa:2048 -nodes -keyout "$T/llave/MOK.key" -new -x509 -sha256 -days 2 -subj /CN=prueba \
  -out "$T/llave/MOK.crt" >/dev/null 2>&1
cp "$PE" "$T/raiz/usr/lib/modules/7-cachyos/vmlinuz"; echo linux-cachyos >"$T/raiz/usr/lib/modules/7-cachyos/pkgbase"
cp "$PE" "$T/raiz/usr/lib/modules/7-eac/vmlinuz"; echo linux-cachyos-eac >"$T/raiz/usr/lib/modules/7-eac/pkgbase"
export VORTEX_SB_LLAVE_DIR="$T/llave" VORTEX_RAIZ="$T/raiz"
firmado() { sbverify --cert "$T/llave/MOK.crt" "$1" >/dev/null 2>&1; }
# Los hooks de después de la transacción, en el orden en que los corre pacman, hasta la copia a /boot.
hooks="$AQUI/iso/airootfs/etc/pacman.d/hooks"
for h in $(cd "$hooks" 2>/dev/null && printf '%s\n' *vortex-firmar* 90-mkinitcpio-install.hook | LC_ALL=C sort); do
  [[ "$h" == 90-* ]] && break
  read -ra args <<<"$(sed -n 's/^Exec = [^ ]*//p' "$hooks/$h")"
  bash "$AQUI/bin/vortex-firmar" "${args[@]}" || mal "$h falló"
done
cp "$T/raiz/usr/lib/modules/7-cachyos/vmlinuz" "$T/raiz/boot/vmlinuz-linux-cachyos" # mkinitcpio; aquí se corta
firmado "$T/raiz/boot/vmlinuz-linux-cachyos" && bien "el kernel llega firmado a /boot" || mal "en /boot quedó sin firmar"
cmp -s "$PE" "$T/raiz/usr/lib/modules/7-eac/vmlinuz" && bien "el de anti-trampas no se toca" || mal "tocó el de eac"
# Volver a firmar no agrega otra firma.
antes="$(sha256sum "$T/raiz/usr/lib/modules/7-cachyos/vmlinuz")"
bash "$AQUI/bin/vortex-firmar" antes
[[ "$antes" == "$(sha256sum "$T/raiz/usr/lib/modules/7-cachyos/vmlinuz")" ]] && bien "no se firma dos veces" || mal "firmó de nuevo"
VORTEX_SB_LLAVE_DIR="$T/no-hay" bash "$AQUI/bin/vortex-firmar" antes && bien "sin llave no hace nada" || mal "sin llave falló"
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS MAL"; exit 1; }
