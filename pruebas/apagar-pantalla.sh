#!/usr/bin/env bash
# Apagar una pantalla pregunta «¿Conservar?»: si nadie contesta vuelve sola a su sitio, también si el shell se
# cierra; si dices que sí, se queda apagada. Usa el DisplayCache de verdad en un sway sin pantalla, con un
# hyprctl de mentira que anota lo que le piden. Necesita sway, quickshell y dbus-run-session.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-pantalla.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
cp -R "$AQUI/shell/src" "$T/src"
mkdir -p "$T/bin" && printf 'output * mode 1280x720\n' >"$T/sway.conf"
cat >"$T/bin/hyprctl" <<'FALSO'
#!/bin/sh
if [ "$1" = monitors ]; then
  echo '[{"name":"DP-1","width":1920,"height":1080,"refreshRate":60,"x":0,"y":0,"scale":1,"transform":0},
         {"name":"HDMI-A-1","width":1920,"height":1080,"refreshRate":60,"x":1920,"y":0,"scale":1,"transform":0}]'
else
  echo "$*" >>"$CASO/pedidos"
fi
FALSO
chmod +x "$T/bin/hyprctl"

correr() { # CASO  QUE_HACER_A_LOS_3_S  SEGUNDOS_DEL_SHELL
  mkdir -p "$T/$1/run" "$T/$1/home/.config" && chmod 700 "$T/$1/run"
  cat >"$T/src/quickshell/Prueba.qml" <<QML
import QtQuick
import Quickshell
import Quickshell.Io
import "guide/display"
ShellRoot {
    Timer { id: copia; interval: 4000; onTriggered: Quickshell.execDetached(["sh", "-c", "grep -c 'position = \\"1920x0\\"' $T/$1/pedidos >$T/$1/pronto"]) }
    Timer { running: true; interval: 800; onTriggered: { DisplayCache.encender("HDMI-A-1", false); if ("$1" === "fila") DisplayCache.escalar("DP-1", 1.25); } }
    Timer { running: true; interval: 3000; onTriggered: { console.warn("preguntando=" + DisplayCache.porConfirmar); $2 } }
}
QML
  env -u DISPLAY -u WAYLAND_DISPLAY -u QS_SETTINGS HOME="$T/$1/home" XDG_CONFIG_HOME="$T/$1/home/.config" \
    XDG_RUNTIME_DIR="$T/$1/run" CASO="$T/$1" PATH="$T/bin:$PATH" SERPANTINUM_DIR="$T/src" WLR_BACKENDS=headless \
    WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 QT_QUICK_BACKEND=software T="$T" dbus-run-session -- bash -c '
      sway -c "$T/sway.conf" >/dev/null 2>&1 & S=$!
      for _ in $(seq 50); do W=$(ls "$XDG_RUNTIME_DIR" | grep -m1 "^wayland-[0-9]$") && break; sleep 0.1; done
      WAYLAND_DISPLAY=$W timeout '"$3"' quickshell -p "$T/src/quickshell/Prueba.qml" >"$CASO/qs.log" 2>&1
      sleep '"$((24 - $3))"'; kill $S; wait $S' >/dev/null 2>&1
}
apagada() { grep -q 'HDMI-A-1", disabled = true' "$T/$1/pedidos" 2>/dev/null; }
vuelta() { grep -c 'output = "HDMI-A-1", mode = .*position = "1920x0"' "$T/$1/pedidos" 2>/dev/null; }
revisar() { # CASO  VUELTAS_ESPERADAS  DESCRIPCIÓN
  if apagada "$1" && [[ "$(vuelta "$1")" == "$2" ]]; then bien "$3"
  else mal "$3: $(cat "$T/$1/pedidos" 2>/dev/null); $(grep -i 'error\|preguntando' "$T/$1/qs.log" | head -4)"; fi
}

correr nadie "" 21
grep -q 'preguntando=HDMI-A-1' "$T/nadie/qs.log" && ! grep -q 'DisplayConfirm.*\(Error\|rror:\)' "$T/nadie/qs.log" &&
  bien "pregunta después de apagarla" || mal "no preguntó: $(grep -i error "$T/nadie/qs.log" | head -3)"
revisar nadie 1 "sin contestar vuelve a su sitio, una sola vez"
correr si 'DisplayCache.contestar(true)' 21
revisar si 0 "«Conservar» la deja apagada"
correr no 'DisplayCache.contestar(false)' 21
revisar no 1 "«Regresar» la vuelve a prender, una sola vez"
correr fila 'DisplayCache.contestar(false)' 21
revisar fila 1 "con otro cambio en la fila también vuelve"
if command -v wtype >/dev/null; then
  correr enter 'Quickshell.execDetached(["wtype", "-s", "500", "-k", "Return"])' 21
  revisar enter 0 "Enter la conserva"
  # El shell se corta a los 8 s: si ya regresó (antes de la cuenta de 15), fue por Esc.
  correr esc 'Quickshell.execDetached(["wtype", "-s", "500", "-k", "Escape"]); copia.start()' 21
  [[ "$(cat "$T/esc/pronto" 2>/dev/null)" == 1 ]] && bien "Esc la regresa enseguida" || mal "Esc: $(cat "$T/esc/pedidos")"
fi
correr cerrado '' 5
revisar cerrado 1 "aunque el shell se cierre, vuelve"
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS MAL"; exit 1; }
