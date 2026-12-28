#!/usr/bin/env bash
# Con la pantalla bloqueada, picar un aviso o su botón no le manda nada a la app. Abre el shell real en un sway
# sin pantalla, con su propia carpeta y su propio D-Bus, manda un aviso crítico con el botón «Permitir», bloquea
# («ipc call lock activate»), pica donde quedan el botón y la tarjeta, y el D-Bus no debe ver ActionInvoked.
#   pruebas/aviso-bloqueado.sh [carpeta de shell/src]   (pide quickshell sway gdbus dbus-monitor python3)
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
# Dónde pica: el botón y el cuerpo de la primera tarjeta del cuadro de avisos (diseño de fábrica, 1920x1080).
# Primero abre el panel; después, el botón «Permitir» y el cuerpo de la tarjeta (diseño de fábrica, 1920x1080).
# Todo con el mismo ratón: uno nuevo tarda en llegarle al shell y se pierde el primer clic.
cat >"$t/clics" <<'C'
mueve 300 900
clic
espera 3
mueve 1500 428
mueve 1506 428
espera 1
clic
espera 2
mueve 1345 365
mueve 1350 365
espera 1
clic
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
gdbus call --session "${N[@]}" -m org.freedesktop.Notifications.Notify Prueba 0 "" "¿Permitir?" \
  "Un programa pide permiso para seguir. Tienes un momento para contestar antes de que se cancele." \
  "['ok','Permitir','default','Abrir']" "{'urgency': <byte 2>}" 0 >"$t/enviado"
sleep 3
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
grep -q uint32 "$t/enviado" 2>/dev/null || { echo "  MAL no se pudo mandar el aviso"; tail -5 "$t/log.txt"; exit 1; }
if grep -q ActionInvoked "$t/bus"; then echo "  MAL con la pantalla bloqueada la app recibió la respuesta"; exit 1; fi
echo "  ok  con la pantalla bloqueada el aviso no acepta nada"
