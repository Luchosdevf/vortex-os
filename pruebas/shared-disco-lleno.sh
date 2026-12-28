#!/usr/bin/env bash
# Vortexine Shared, «Recibir con código» con el disco lleno: debe decirlo (no culpar al código) y no dejar restos.
#   VORTEX_SHARED_BIN=…/vortex-shared-rs pruebas/shared-disco-lleno.sh   (root: monta un tmpfs de 2 MB)
set -uo pipefail
BIN="${VORTEX_SHARED_BIN:-/usr/lib/vortex/vortex-shared-rs}"
[[ -x "$BIN" ]] || { echo "  --  sin vortex-shared-rs: se salta"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-lleno.XXXXXX")"
trap 'umount "$T/disco" 2>/dev/null; rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/disco"
mount -t tmpfs -o size=2m vortex-lleno "$T/disco" 2>/dev/null || { echo "  --  no se puede montar un tmpfs: se salta"; exit 0; }
# sendme de mentira: llena el disco y falla
printf '#!/bin/sh\ndd if=/dev/zero of=grande bs=64k 2>/dev/null\nexit 1\n' >"$T/bin/sendme"
chmod +x "$T/bin/sendme"
salida="$(HOME="$T" XDG_CACHE_HOME="$T/c" PATH="$T/bin:/usr/bin:/bin" VORTEX_SHARED_CARPETA="$T/disco/rec" \
  timeout 30 "$BIN" recibir blobaaaaaaaaaaaaaaaa 2>&1)"
FALLOS=0
[[ "$salida" == *"disco está lleno"* ]] && echo "bien: $salida" || { echo "MAL: $salida"; FALLOS=1; }
restos="$(ls -A "$T/disco/rec")"
[[ -z "$restos" ]] && echo "bien: sin restos" || { echo "MAL: quedó $restos"; FALLOS=1; }
((FALLOS)) || echo "Todo bien"
exit "$FALLOS"
