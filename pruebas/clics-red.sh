#!/usr/bin/env bash
# Clics de verdad (ratón virtual, pruebas/raton.py) sobre el shell real con NetworkManager y BlueZ de mentira: la
# tarjeta de red oculta, los botones de Wi-Fi, Bluetooth y modo avión del panel del sistema y el del modo avión en
# la pantalla. No toca la red ni el Bluetooth del equipo. Los sitios son los de una pantalla de 1366x768.
# Uso: bash pruebas/clics-red.sh   (necesita sway, quickshell, wtype, dbus, python-dbus con gi y python-jeepney)
set -u
cd "$(dirname "$0")/.." || exit 1
for p in sway swaymsg quickshell wtype dbus-run-session python3; do
  command -v "$p" >/dev/null || { echo "OMITIDA: falta $p"; exit 0; }
done
python3 -I -c 'import dbus, gi' 2>/dev/null || { echo "OMITIDA: falta python-dbus o python-gobject"; exit 0; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mal=0
mkdir -p "$T/bin"
cp -R "${SRCDIR:-shell/src}" "$T/src"
cp pruebas/nm-falso.py "$T/nm.py"; cp pruebas/bluez-falso.py "$T/bluez.py"; cp pruebas/raton.py "$T/raton.py"
# El aviso con botón contesta «abrir», como si se pulsara.
printf '#!/bin/sh\necho "$*" >>"$AVISOS"\ncase "$*" in *abrir=*) echo abrir ;; esac\n' >"$T/bin/notify-send"
printf '#!/bin/sh\necho "xdg-open $*" >>"$AVISOS"\n' >"$T/bin/xdg-open"; chmod +x "$T/bin/notify-send" "$T/bin/xdg-open"

cat >"$T/dentro.sh" <<'D'
S=$SERPANTINUM_DIR/quickshell/Shell.qml
python3 -I "$T/nm.py" >"$C/nm.log" 2>&1 &
python3 -I "$T/bluez.py" >"$C/bluez.log" 2>&1 &
sleep 1
quickshell -p "$S" >"$C/qs.log" 2>&1 & pid=$!
sleep 6
teclea() { wtype -s 800 -d 30 "$1" -s 500 -k Return; }
raton() { printf '%b' "$1" | python3 -I "$T/raton.py" 1366 768; }
clic() { raton "mueve $1 $2\nclic\n"; sleep 2; }
q() { quickshell -p "$S" ipc call "$@"; }
. "$C/pasos"
kill $pid; swaymsg exit
D

# caso <nombre> <pasos> [VAR=valor...]
caso() {
  local n=$1 pasos=$2; shift 2
  C=$T/$n; mkdir -p "$C/home/.local/state/serpantinum" "$C/rt"; chmod 700 "$C/rt"
  touch "$C/home/.local/state/serpantinum/first_launch.done" "$C/avisos"
  printf '%s\n' "$pasos" >"$C/pasos"
  printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$C" >"$C/sway.conf"
  env -u WAYLAND_DISPLAY -u DISPLAY -u LANGUAGE -u LC_ALL "$@" PATH="$T/bin:$PATH" T="$T" C="$C" AVISOS="$C/avisos" LANG=C.UTF-8 HOME="$C/home" \
    XDG_RUNTIME_DIR="$C/rt" SERPANTINUM_DIR="$T/src" QS_DIR="$T/src/quickshell" WLR_BACKENDS=headless WLR_RENDERER=pixman \
    WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 timeout 90 dbus-run-session -- \
    sh -c 'DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS exec sway -c "$C/sway.conf" >"$C/sway.log" 2>&1'
}
espera() { # espera <nombre> <archivo> <texto> <descripción>
  if grep -qF -- "$3" "$T/$1/$2"; then echo "  ok   $4"; else echo "  MAL  $4"; sed 's/^/       /' "$T/$1/$2"; mal=1; fi
}

sistema='q main handleCommand open system ""; sleep 5'
caso wifi "$sistema; clic 993 231; clic 993 231" F_WIFI=rfkill
n=$(grep -c 'Wi-Fi is turned off by a switch' "$T/wifi/avisos")
if [[ $n == 2 ]]; then echo "  ok   panel del sistema: con el interruptor apagado avisa, y la ficha sigue en apagado"; else echo "  MAL  avisó $n veces en dos clics (la ficha se quedó como encendida)"; mal=1; fi
caso bt "$sistema; clic 1237 231" F_ADAPTER=blocked
espera bt avisos 'Bluetooth is blocked' "panel del sistema: el botón de Bluetooth bloqueado lo dice"
caso avion "$sistema; clic 1115 287" F_WIFI=rfkill F_ADAPTER=blocked
espera avion avisos 'Wi-Fi is turned off by a switch' "panel del sistema: salir del modo avión con el interruptor apagado lo dice"
caso osd 'q main handleCommand network airplane ""; sleep 1; clic 564 668' F_ADAPTER=blocked
espera osd nm.log 'nm set WirelessEnabled 1' "aviso en pantalla del modo avión: su botón vuelve a encender el Wi-Fi"
espera osd avisos 'Bluetooth is blocked' "y dice que el Bluetooth está bloqueado"

if PYTHONPATH="${PYTHONPATH:-}" python3 -c 'import jeepney' 2>/dev/null; then
  # La tarjeta, como las demás redes, se mantiene pulsada.
  caso oculta 'q main handleCommand open network wifi; sleep 5; raton "mueve 1023 130\nespera 0.5\nbaja\nespera 1.2\nsube\n"; sleep 2; teclea Sotano; teclea correcta1; sleep 5' F_WIFI=ok
  espera oculta nm.log 'nm oculta Sotano True' "la tarjeta de red oculta abre los dos campos y conecta"
else
  echo "  --   red oculta: OMITIDA, falta python-jeepney"
fi

if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
