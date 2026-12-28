#!/usr/bin/env bash
# shellcheck disable=SC2034
# La primera instalación de Reimagined desde la versión gratis (vortex-utiles reimagined activar-raiz): si se corta
# a la mitad, pacman se queda como estaba. curl, gpg y pacman falsos, y un /etc propio (unshare): no toca el tuyo.
# Pide root; sin él se salta.
#
#   pruebas/reimagined-activar.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export VORTEX_RUST_BIN="${VORTEX_RUST_BIN:-${CARGO_TARGET_DIR:-$AQUI/rust/target}/debug}"
VU="$VORTEX_RUST_BIN/vortex-utiles"
if [[ $EUID -ne 0 ]] || ! unshare -m --propagation unchanged true 2>/dev/null; then
  echo "  --  sin root: se salta"
  exit 0
fi
[[ -x "$VU" ]] || (cd "$AQUI/rust" && cargo build -q -p vortex-utiles) || exit 1
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-activar.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
probar() { if eval "$2"; then bien "$1"; else mal "$1"; fi; }

mkdir -p "$T/bin" "$T/etc/pacman.d" "$T/var"
echo 0123456789abcdef >"$T/etc/machine-id"
printf '[options]\n[core]\nInclude = /etc/pacman.d/mirrorlist\n' >"$T/etc/pacman.conf"
cp "$T/etc/pacman.conf" "$T/antes"
# El servidor contesta el token y la llave, y la red se cae al bajar la lista de paquetes.
cat >"$T/bin/curl" <<'F'
#!/usr/bin/env bash
if [[ " $* " == *" --config - "* ]]; then
  config="$(cat)"
  while [[ $# -gt 0 ]]; do [[ "$1" == -o ]] && destino="$2"; shift; done
  [[ "$config" == *'.asc"'* ]] || exit 7
  echo llave >"$destino"
else
  cat >/dev/null
  printf '{"token":"%064d"}\n200' 0
fi
F
cat >"$T/bin/gpg" <<'F'
#!/bin/sh
printf 'pub:u:4096:1:X:\nfpr:::::::::B823C5B124416F933AD693BAFEAE0E68D1CF9357:\n'
F
printf '#!/bin/sh\nexit 0\n' >"$T/bin/pacman-key"
chmod +x "$T/bin/"*

# /etc y /var/cache propios: solo dentro de este unshare.
printf 'clave-de-prueba-1234' | unshare -m --propagation unchanged sh -c \
  'mount --bind "$1/var" /var/cache && mount --bind "$1/etc" /etc && PATH="$1/bin:$PATH" exec "$2" reimagined activar-raiz' \
  sh "$T" "$VU" >"$T/log" 2>&1
sale=$?
probar "sin red a la mitad, lo dice" "[[ $sale -eq 6 ]] && grep -q 'lista de paquetes' '$T/log'"
probar "…y pacman.conf queda como estaba (con el repo sin base, «pacman -Sy» falla)" "cmp -s '$T/antes' '$T/etc/pacman.conf'"

((FALLOS == 0)) && echo "Todo bien." || { cat "$T/log"; echo "$FALLOS fallos"; exit 1; }
