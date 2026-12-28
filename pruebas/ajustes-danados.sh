#!/usr/bin/env bash
# Con settings.json cortado a la mitad y una copia sana en español, el shell recupera la copia y avisa EN
# ESPAÑOL (antes el aviso salía antes de leer el idioma). Abre el shell de verdad en un sway sin pantalla.
# Necesita sway, quickshell y dbus-run-session.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-ajustes.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/run" "$T/home/.config/serpantinum" "$T/bin"
chmod 700 "$T/run"
C="$T/home/.config/serpantinum"
printf '{"general":{"language":"es' >"$C/settings.json"
printf '{"general":{"language":"es"}}\n' >"$C/settings.json.respaldo"
printf '#!/bin/sh\necho "$*" >>"%s/avisos"\n' "$T" >"$T/bin/notify-send"
chmod +x "$T/bin/notify-send"
printf 'output * mode 1280x720\n' >"$T/sway.conf"
env -u DISPLAY -u WAYLAND_DISPLAY -u QS_SETTINGS -u LANG HOME="$T/home" XDG_RUNTIME_DIR="$T/run" \
  XDG_CONFIG_HOME="$T/home/.config" WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
  QT_QUICK_BACKEND=software SERPANTINUM_DIR="$AQUI/shell/src" PATH="$T/bin:$PATH" LANG=en_US.UTF-8 T="$T" AQUI="$AQUI" \
  dbus-run-session -- bash -c '
    sway -c "$T/sway.conf" >"$T/sway.log" 2>&1 & S=$!
    for _ in $(seq 50); do W=$(ls "$XDG_RUNTIME_DIR" | grep -m1 "^wayland-[0-9]$") && break; sleep 0.1; done
    WAYLAND_DISPLAY=$W timeout 12 quickshell -p "$AQUI/shell/src/quickshell/Shell.qml" >"$T/qs.log" 2>&1
    kill $S; wait $S' >/dev/null 2>&1
if grep -q 'Tus ajustes estaban dañados' "$T/avisos" 2>/dev/null && grep -q 'Recuperé los de la última vez' "$T/avisos"; then
  echo "  ok  avisa en español"; echo "Todo bien"
else
  echo "  MAL aviso: $(cat "$T/avisos" 2>/dev/null || echo ninguno)"; grep -i 'error' "$T/qs.log" | head -5; exit 1
fi
