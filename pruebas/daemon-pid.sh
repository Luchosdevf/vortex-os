#!/usr/bin/env bash
# shellcheck disable=SC2015
# Prueba: el pid y el candado de serpantinumd viven en XDG_RUNTIME_DIR y no en /tmp (compartido entre
# cuentas). Arranca el daemon de verdad con quickshell y demás falsos. Se aísla con unshare (su propio
# /tmp y sus propios procesos), así que necesita root; sin root se salta.
#
#   pruebas/daemon-pid.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "${1:-}" != dentro ]]; then
  ((EUID == 0)) || { echo "se salta: necesita root (unshare)"; exit 0; }
  # Los montajes de aquí dentro no deben verse fuera. En un chroot «unshare -m» falla al hacerlos
  # privados; ahí solo se sigue si ya no se comparten con nadie.
  modo=()
  if ! unshare -m true 2>/dev/null; then
    grep -q ' shared:' /proc/self/mountinfo && { echo "se salta: no puedo aislar los montajes"; exit 0; }
    modo=(--propagation unchanged)
  fi
  exec unshare -m -p -f --mount-proc "${modo[@]}" bash "$AQUI/pruebas/daemon-pid.sh" dentro "$AQUI"
fi
AQUI="$2"
# La copia del repo puede estar bajo /tmp: se aparta antes de taparlo.
COPIA="$(mktemp -d /dev/shm/vortex-daemon.XXXXXX)"
trap 'rm -rf "$COPIA"' EXIT
cp -a "$AQUI/shell" "$COPIA/shell"
mount -t tmpfs tmpfs /tmp
T=/tmp/p
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }

mkdir -p "$T/bin" "$T/home" "$T/run"
printf '#!/bin/sh\nexec sleep 30\n' >"$T/bin/quickshell"
for f in serpantinum-core serpantinum-audio hyprctl systemctl; do printf '#!/bin/sh\nexit 0\n' >"$T/bin/$f"; done
chmod +x "$T/bin/"*
export HOME="$T/home" XDG_RUNTIME_DIR="$T/run" PATH="$T/bin:$PATH" SERPANTINUM_DIR="$COPIA/shell/src"
unset MAIN_QML
daemon() { bash "$COPIA/shell/bin/serpantinumd" "$@"; }

echo "== otra cuenta dejó sus archivos en /tmp"
echo 1 >/tmp/serpantinumd.pid
: >/tmp/serpantinumd.lock
chown 1234:1234 /tmp/serpantinumd.pid /tmp/serpantinumd.lock
daemon status >/dev/null && mal "status da por tuyo el pid de otra cuenta" || bien "status no toma el pid de otra cuenta"
# En un /tmp de verdad (sticky) no se puede escribir el candado ajeno
chmod 1777 /tmp
daemon start >"$T/log" 2>&1 &
sleep 2
[[ -s "$T/run/serpantinumd.pid" ]] && bien "anota su pid en XDG_RUNTIME_DIR" || mal "no hay pid en XDG_RUNTIME_DIR: $(tail -3 "$T/log")"
[[ "$(cat /tmp/serpantinumd.pid)" == 1 ]] && bien "no pisa el de la otra cuenta" || mal "escribió en /tmp/serpantinumd.pid"
daemon status >/dev/null && bien "status: corriendo" || mal "status no lo ve"
daemon stop >/dev/null 2>&1
daemon status >/dev/null && mal "sigue corriendo" || bien "stop lo detiene"

echo "== un daemon de antes de actualizar (pid en /tmp)"
rm -f /tmp/serpantinumd.*
printf '#!/bin/sh\nsleep 30\n' >"$T/bin/serpantinumd-viejo"
sh "$T/bin/serpantinumd-viejo" &
viejo=$!
echo "$viejo" >/tmp/serpantinumd.pid
sleep 0.2
daemon status >/dev/null && bien "status lo reconoce" || mal "status no lo ve"
timeout 5 bash "$COPIA/shell/bin/serpantinumd" start >"$T/log2" 2>&1
[[ $? == 1 && ! -e "$T/run/serpantinumd.pid" ]] && bien "start no abre un segundo escritorio" || mal "abrió otro: $(cat "$T/log2")"
daemon stop >/dev/null 2>&1
kill -0 "$viejo" 2>/dev/null && [[ "$(cut -d' ' -f3 "/proc/$viejo/stat")" != Z ]] && mal "stop no lo detuvo" || bien "stop lo detiene"

echo
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS fallos"; exit 1; }
