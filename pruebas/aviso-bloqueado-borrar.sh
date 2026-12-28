#!/usr/bin/env bash
# Con la pantalla bloqueada no se borran avisos: ni arrastrando un grupo o una tarjeta, ni con clic derecho, ni
# con «Limpiar». «Silenciar» sigue funcionando. Abre el shell real en un sway sin pantalla (como
# aviso-bloqueado.sh), manda cinco avisos (dos de la misma app, que salen agrupados), bloquea, lo intenta todo, y
# el D-Bus no debe ver ningún NotificationClosed.
#   pruebas/aviso-bloqueado-borrar.sh [carpeta de shell/src]   (pide quickshell sway gdbus dbus-monitor python3)
#   VORTEX_CAPTURA=archivo.png deja una foto de cómo quedó la pantalla (con grim).
set -uo pipefail
aqui="$(cd "$(dirname "$0")" && pwd)"; repo="$(cd "$aqui/.." && pwd)"
src="${1:-$repo/shell/src}"
for p in quickshell sway gdbus dbus-monitor jq python3; do command -v "$p" >/dev/null || { echo "  --  falta $p: se salta"; exit 0; }; done
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
mkdir -p "$t"/{home/.config/serpantinum,home/.local/state/serpantinum,run}; chmod 700 "$t/run"; touch "$t/home/.local/state/serpantinum/first_launch.done"
jq -s '(.[0]*.[1])|.idle.enabled=false|.weatherAlerts.enabled=false|.notifications.sound=false' "$repo/shell/config/serpantinum/settings.json" \
  "$repo/config/serpantinum/semilla.json" >"$t/home/.config/serpantinum/settings.json"
printf 'output HEADLESS-1 resolution 1920x1080\n' >"$t/sway"
# Primero abre el panel. Se va de abajo hacia arriba para que lo de arriba no se mueva si algo sí se borrara:
# arrastra «primero», clic derecho en «segundo», arrastra el grupo de su encabezado, «Limpiar» (quedaría «cero»,
# que no se ha tocado) y «Silenciar» (diseño de fábrica, 1920x1080).
cat >"$t/clics" <<'C'
mueve 300 900
clic
espera 3
mueve 1300 503
espera 1
baja
mueve 1400 503
mueve 1500 503
sube
espera 2
mueve 1300 430
mueve 1305 430
clic der
espera 2
mueve 1300 360
espera 1
baja
mueve 1400 360
mueve 1500 360
sube
espera 2
mueve 1425 305
mueve 1427 305
espera 1
clic
espera 2
mueve 700 900
clic
espera 3
mueve 1520 305
mueve 1522 305
espera 1
clic
espera 2
C
cat >"$t/dentro" <<'D'
t="$1"; aqui="$2"
sway -c "$t/sway" >/dev/null 2>&1 & w=$!
for _ in $(seq 100); do s="$(ls "$XDG_RUNTIME_DIR" | grep -m1 '^wayland-[0-9]*$')" && break; sleep .1; done
export WAYLAND_DISPLAY="$s"
quickshell -p "$MAIN_QML" >"$t/log.txt" 2>&1 & q=$!
N=(-d org.freedesktop.Notifications -o /org/freedesktop/Notifications)
for _ in $(seq 40); do gdbus call --session "${N[@]}" -m org.freedesktop.Notifications.GetCapabilities >/dev/null 2>&1 && break; sleep 1; done
sleep 5; dbus-monitor --session "type='signal',interface='org.freedesktop.Notifications'" >"$t/bus" 2>&1 & m=$!
avisa() { gdbus call --session "${N[@]}" -m org.freedesktop.Notifications.Notify "$1" 0 "" "$2" "Cuerpo del aviso" "[]" "{}" 0 >>"$t/enviado"; sleep 1; }
avisa Cero "cero"; avisa Uno "primero"; avisa Dos "segundo"; avisa Grupo "uno del grupo"; avisa Grupo "otro del grupo"
sleep 7
quickshell ipc -p "$MAIN_QML" call lock activate >"$t/ipc" 2>&1
sleep 4
python3 -I "$aqui/raton.py" 1920 1080 <"$t/clics"
sleep 2
[[ -n "${VORTEX_CAPTURA:-}" ]] && grim "$VORTEX_CAPTURA"
kill $m $q $w
D
env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE HOME="$t/home" XDG_CONFIG_HOME="$t/home/.config" XDG_CACHE_HOME="$t/home/.cache" \
  XDG_STATE_HOME="$t/home/.local/state" XDG_DATA_HOME="$t/home/.local/share" XDG_RUNTIME_DIR="$t/run" WLR_BACKENDS=headless WLR_RENDERER=pixman \
  WLR_LIBINPUT_NO_DEVICES=1 QT_QPA_PLATFORM=wayland SERPANTINUM_DIR="$src" MAIN_QML="$src/quickshell/Shell.qml" \
  timeout 100 dbus-run-session -- bash "$t/dentro" "$t" "$aqui" >/dev/null 2>&1
[[ "$(grep -c uint32 "$t/enviado" 2>/dev/null)" == 5 ]] || { echo "  MAL no se pudieron mandar los avisos"; tail -5 "$t/log.txt"; exit 1; }
fallos=0
n="$(grep -c 'member=NotificationClosed' "$t/bus")"
if ((n)); then echo "  MAL con la pantalla bloqueada se borraron $n avisos"; fallos=1; else echo "  ok  con la pantalla bloqueada no se borra ningún aviso"; fi
if [[ "$(jq -r '.notifications.dnd' "$t/home/.config/serpantinum/settings.json")" == true ]]; then echo "  ok  «Silenciar» sigue funcionando"; else echo "  MAL «Silenciar» no hizo nada"; fallos=1; fi
exit "$fallos"
