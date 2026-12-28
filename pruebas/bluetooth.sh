#!/usr/bin/env bash
# Panel de Bluetooth con el shell real y un BlueZ de mentira: emparejar, conectar, encender o desconectar que
# falla tiene que decirlo con un aviso; si sale bien, no avisa nada. No toca el Bluetooth del equipo.
# Uso: bash pruebas/bluetooth.sh   (necesita sway, quickshell, dbus y python-dbus con gi)
set -u
cd "$(dirname "$0")/.." || exit 1
for p in sway swaymsg quickshell dbus-run-session python3; do
  command -v "$p" >/dev/null || { echo "OMITIDA: falta $p"; exit 0; }
done
python3 -I -c 'import dbus, gi' 2>/dev/null || { echo "OMITIDA: falta python-dbus o python-gobject"; exit 0; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mal=0
mkdir -p "$T/bin"
cp -R "${SRCDIR:-shell/src}" "$T/src"
cp pruebas/bluez-falso.py "$T/bluez.py"
printf '#!/bin/sh\necho "$*" >>"$AVISOS"\n' >"$T/bin/notify-send"; chmod +x "$T/bin/notify-send"

# Puerta solo para la prueba: hace lo mismo que los botones del panel.
python3 -I - "$T/src/quickshell/network/NetworkPopup.qml" <<'P'
import sys
p = sys.argv[1]; t = open(p).read()
i = t.index('    property bool showInfoView: false')
t = t[:i] + '''    PruebaIo.IpcHandler {
        target: "bt"
        function conecta(mac: string) { popupWindowRoot.connectDevice("bt", mac, mac, ""); }
        function power() {
            RedAvisos.encenderBt(popupWindowRoot.btPower !== "on");
        }
        function desc(mac: string) {
            let dd = popupWindowRoot.disconnectingDevices; dd[mac] = true;
            popupWindowRoot.disconnectingDevices = Object.assign({}, dd); busyTimeout.restart();
            popupWindowRoot.getBtDevicesList().find(x => x.address === mac).disconnect();
        }
        function estado(): string { return "power=" + popupWindowRoot.btPower + " failed=" + popupWindowRoot.failedId + " busy=" + Object.keys(popupWindowRoot.busyTasks).length + " con=" + popupWindowRoot.btConnected.length; }
    }

''' + t[i:]
t = t.replace('import Quickshell.Bluetooth', 'import Quickshell.Bluetooth\nimport Quickshell.Io as PruebaIo', 1)
open(p, 'w').write(t)
P

cat >"$T/dentro.sh" <<'D'
S=$SERPANTINUM_DIR/quickshell/Shell.qml
python3 -I "$T/bluez.py" >"$C/bluez.log" 2>&1 &
sleep 1
quickshell -p "$S" >"$C/qs.log" 2>&1 & pid=$!
sleep 6
q() { quickshell -p "$S" ipc call "$@"; }
q main handleCommand open network bt
sleep 4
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
    WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 timeout 150 dbus-run-session -- \
    sh -c 'DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS exec sway -c "$C/sway.conf" >"$C/sway.log" 2>&1'
}
espera() { # espera <nombre> <archivo> <texto> <descripción>
  if grep -qF -- "$3" "$T/$1/$2"; then echo "  ok   $4"; else echo "  MAL  $4"; sed 's/^/       /' "$T/$1/$2"; mal=1; fi
}

caso par-mal 'q bt conecta AA:BB:CC:00:00:01; sleep 4; q bt estado' F_PAIR=fail
espera par-mal avisos 'Could not pair with Buds &lt;b&gt;' "emparejar que falla avisa, con el nombre sin formato"
espera par-mal salida 'failed=AA:BB:CC:00:00:01 busy=0' "y deja de girar enseguida"
caso par-bien 'q bt conecta AA:BB:CC:00:00:01; sleep 14; q bt estado' F_PAIR=ok
espera par-bien salida 'failed= busy=0 con=1' "emparejar que sale bien queda conectado"
if [[ -s $T/par-bien/avisos ]]; then echo "  MAL  y no avisa de nada"; mal=1; else echo "  ok   y no avisa de nada"; fi
caso con-mal 'q bt conecta AA:BB:CC:00:00:02; sleep 13' F_CONN=fail
espera con-mal avisos 'Could not connect to Bocina vieja' "conectar que falla avisa"
caso bloqueado 'q bt power; sleep 10' F_ADAPTER=blocked
espera bloqueado avisos 'Bluetooth is blocked' "encender con rfkill dice que está bloqueado"
caso avion 'q main handleCommand network airplane ""; sleep 3' F_ADAPTER=blocked
espera avion avisos 'Bluetooth is blocked' "el modo avión también dice que está bloqueado"
caso enciende 'q bt power; sleep 10; q bt estado' F_ADAPTER=off
espera enciende salida 'power=on' "apagado se puede encender"
if [[ -s $T/enciende/avisos ]]; then echo "  MAL  y no avisa de nada"; mal=1; else echo "  ok   y no avisa de nada"; fi
caso desc-mal 'q bt desc AA:BB:CC:00:00:03; sleep 17' F_PUESTO=1 F_DISC=fail
espera desc-mal avisos 'Could not disconnect Puesto' "desconectar que se queda a medias avisa"

if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
