#!/usr/bin/env bash
# Al desconectar una pantalla, la barra y el dock se dan de baja sin errores (modelData ya es null al
# destruirse). Abre el shell en un sway sin pantalla, agrega una y la quita.
# Necesita sway, quickshell y dbus-run-session.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-pantalla.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/run" "$T/home/.config"
chmod 700 "$T/run"
printf 'output * mode 1280x720\n' >"$T/sway.conf"
env -u DISPLAY -u WAYLAND_DISPLAY -u QS_SETTINGS HOME="$T/home" XDG_RUNTIME_DIR="$T/run" XDG_CONFIG_HOME="$T/home/.config" \
  WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 QT_QUICK_BACKEND=software \
  SERPANTINUM_DIR="$AQUI/shell/src" T="$T" AQUI="$AQUI" dbus-run-session -- bash -c '
    sway -c "$T/sway.conf" >"$T/sway.log" 2>&1 & S=$!
    for _ in $(seq 50); do W=$(ls "$XDG_RUNTIME_DIR" | grep -m1 "^wayland-[0-9]$") && break; sleep 0.1; done
    export WAYLAND_DISPLAY=$W SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock | head -1)
    quickshell -p "$AQUI/shell/src/quickshell/Shell.qml" >"$T/qs.log" 2>&1 & Q=$!
    sleep 6; swaymsg create_output; sleep 4; swaymsg output HEADLESS-2 unplug >"$T/quitada"; sleep 4
    kill $Q $S; wait' >/dev/null 2>&1
if grep -q '"success": true\|"success":true' "$T/quitada" 2>/dev/null && grep -q 'Configuration Loaded' "$T/qs.log" &&
  ! grep -q "of null" "$T/qs.log"; then
  echo "  ok  quitar una pantalla no da errores"; echo "Todo bien"
else
  echo "  MAL:"; grep -i 'null\|error' "$T/qs.log" | head -5; exit 1
fi
