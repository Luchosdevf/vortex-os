#!/usr/bin/env bash
# Panel de Wi-Fi con el shell real y un NetworkManager de mentira: contraseña mala, corta, red con nombre raro, red
# que se cae e interruptor apagado. No toca la red del equipo.
# Uso: bash pruebas/wifi.sh   (necesita sway, quickshell, wtype, dbus y python-dbus con gi)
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
cp pruebas/nm-falso.py "$T/nm.py"
# El aviso con botón contesta «abrir», como si se pulsara.
printf '#!/bin/sh\necho "$*" >>"$AVISOS"\ncase "$*" in *abrir=*) echo abrir ;; esac\n' >"$T/bin/notify-send"
printf '#!/bin/sh\necho "xdg-open $*" >>"$AVISOS"\n' >"$T/bin/xdg-open"; chmod +x "$T/bin/notify-send" "$T/bin/xdg-open"

# Puerta solo para la prueba: elige la red y el botón de encender como lo hace el panel; la clave se teclea de verdad.
python3 -I - "$T/src/quickshell/network/NetworkPopup.qml" <<'P'
import sys
p = sys.argv[1]; t = open(p).read()
i = t.index('    property bool showInfoView: false')
t = t[:i] + """    PruebaIo.IpcHandler {
        target: "w"
        function pide(inicio: string) {
            let n = popupWindowRoot.wifiDevice.networks.values.find(x => x.name.indexOf(inicio) === 0).name;
            popupWindowRoot.wifiPassFailed = false; popupWindowRoot.pendingWifiSsid = n; popupWindowRoot.pendingWifiId = n;
        }
        function power() { RedAvisos.encenderWifi(true); }
        function pendiente(): string { return "pendiente=" + popupWindowRoot.pendingWifiId; }
        function oculta() { popupWindowRoot.wifiPassFailed = false; popupWindowRoot.pendingWifiSsid = ""; popupWindowRoot.pendingWifiId = "action_hidden"; }
        function renglon(): string { return popupWindowRoot.wifiList.map(x => x.id).indexOf("action_hidden") >= 0 ? popupWindowRoot.wifiList.find(x => x.id === "action_hidden").name : "no está"; }
        function estado(): string { return "failed=" + popupWindowRoot.failedId + " busy=" + Object.keys(popupWindowRoot.busyTasks).length + " mala=" + popupWindowRoot.wifiPassFailed + " corta=" + (popupWindowRoot.wifiPassShort === true) + " con=" + (popupWindowRoot.wifiConnected ? popupWindowRoot.wifiConnected.ssid : ""); }
    }

""" + t[i:]
t = t.replace('import Quickshell.Bluetooth', 'import Quickshell.Bluetooth\nimport Quickshell.Io as PruebaIo', 1)
open(p, 'w').write(t)
P

cat >"$T/dentro.sh" <<'D'
S=$SERPANTINUM_DIR/quickshell/Shell.qml
python3 -I "$T/nm.py" >"$C/nm.log" 2>&1 &
sleep 1
quickshell -p "$S" >"$C/qs.log" 2>&1 & pid=$!
sleep 6
teclea() { wtype -s 800 -d 30 "$1" -s 500 -k Return; }
teclea_sin() { wtype -s 800 -d 30 "$1"; }
q() { quickshell -p "$S" ipc call "$@"; }
q main handleCommand open network wifi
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

caso mala 'q w pide Casa; sleep 2; teclea malamala1; sleep 4; q w estado; teclea correcta1; sleep 4; q w estado' F_WIFI=badpass
espera mala salida 'mala=true corta=false con=' "una contraseña mala lo dice y vuelve a pedirla"
espera mala salida 'con=Casa "de" Ana' "y con la buena conecta, con un nombre de red raro"
caso corta 'q w pide Casa; sleep 2; teclea abc; sleep 3; q w estado' F_WIFI=ok
espera corta salida 'busy=0 mala=false corta=true' "una contraseña de menos de 8 lo dice en vez de quedarse girando"
if grep -q '^nm add' "$T/corta/nm.log"; then echo "  MAL  y no se le manda a NetworkManager"; mal=1; else echo "  ok   y no se le manda a NetworkManager"; fi
caso cae 'q w pide Vec; sleep 2; teclea secreta123; sleep 2; q w estado; sleep 5; q w estado' F_WIFI=drop
espera cae salida 'con=Vecino' "conecta"
if [[ $(grep "^failed=" "$T/cae/salida" | tail -1) == *"con=" ]]; then echo "  ok   si la red se cae, el panel deja de darla por conectada"; else echo "  MAL  la red caída sigue como conectada"; mal=1; fi
caso apagado 'q w power; sleep 3' F_WIFI=rfkill
espera apagado avisos 'Wi-Fi is turned off by a switch' "encender con el interruptor apagado dice por qué no puede"

caso cerrado 'q w pide Casa; sleep 2; teclea malamala1; q main handleCommand close network ""; sleep 4' F_WIFI=badpass
espera cerrado avisos 'The password for Casa "de" Ana 🏠 &lt;b&gt;x&lt;/b&gt; is not correct' "contraseña mala con el panel cerrado: avisa"
if grep -q 'not correct' "$T/mala/avisos"; then echo "  MAL  con el panel abierto no hace falta aviso"; mal=1; else echo "  ok   con el panel abierto se enseña allí, sin aviso"; fi
caso cerradoya 'q w pide Casa; sleep 2; teclea malamala1; q main handleCommand close network ""; sleep 30' F_WIFI=badpass
espera cerradoya avisos 'is not correct' "y con el panel ya destruido sigue habiendo un solo aviso"

if PYTHONPATH="${PYTHONPATH:-}" python3 -c 'import jeepney' 2>/dev/null; then
  caso oculta 'q w renglon; q w oculta; sleep 2; teclea Sotano; teclea correcta1; sleep 5' F_WIFI=ok
  espera oculta salida 'Hidden network…' "el renglón de red oculta está en la lista"
  espera oculta nm.log 'nm oculta Sotano True' "nombre y contraseña llegan a NetworkManager como red oculta"
  if [[ -s $T/oculta/avisos ]]; then echo "  MAL  y si conecta no avisa"; mal=1; else echo "  ok   y si conecta no avisa"; fi
  caso ocultamal 'q w oculta; sleep 2; teclea Sotano; teclea malamala1; sleep 7' F_WIFI=ok
  espera ocultamal avisos 'The password for Sotano is not correct' "red oculta con contraseña mala: avisa"
  espera ocultamal nm.log 'nm delete' "y no deja el perfil roto guardado"
  caso ocultano 'q w oculta; sleep 2; teclea Sotanito; teclea correcta1; sleep 12' F_WIFI=ok
  espera ocultano avisos 'Network Sotanito was not found' "nombre mal escrito: dice que no la encontró"
  # Teclado: Tab y Mayús+Tab entre los dos campos, Enter pasa y envía, Esc cierra. Nada se borra al tabular.
  caso tab 'q w oculta; sleep 2; wtype -s 800 -d 60 Sotan -s 300 -k Tab -s 300 correcta1 -s 300 -M shift -k ISO_Left_Tab -m shift -s 300 o -s 300 -k Return -s 500 -k Return; sleep 6' F_WIFI=ok
  espera tab nm.log 'nm oculta Sotano True' "Tab y Mayús+Tab cambian de campo sin borrar lo escrito"
  espera tab nm.log "'psk'): dbus.String('correcta1'" "y la contraseña llega entera"
  caso esc 'q w oculta; sleep 2; teclea_sin Sotano; wtype -s 500 -k Escape; sleep 2; q w pendiente' F_WIFI=ok
  espera esc salida 'pendiente=' "Esc cierra el formulario"
  if grep -q '^pendiente=action_hidden' "$T/esc/salida" || grep -q '^nm add' "$T/esc/nm.log"; then echo "  MAL  Esc no cerró o conectó"; mal=1; else echo "  ok   y no conecta nada"; fi
  caso wpa3 'q w oculta; sleep 2; teclea Sotano3; teclea correcta1; sleep 12' F_WIFI=ok
  espera wpa3 nm.log "dbus.String('sae'" "red oculta que solo usa WPA3: entra con SAE"
  if [[ -s $T/wpa3/avisos ]]; then echo "  MAL  y no avisa de nada"; sed 's/^/       /' "$T/wpa3/avisos"; mal=1; else echo "  ok   y no avisa de nada"; fi
  espera wpa3 nm.log 'nm delete' "y no queda guardado el perfil del primer intento"
  caso wpa3mala 'q w oculta; sleep 2; teclea Sotano3; teclea malamala1; sleep 12' F_WIFI=ok
  espera wpa3mala avisos 'The password for Sotano3 is not correct' "WPA3 con contraseña mala: avisa"
else
  echo "  --   red oculta: OMITIDA, falta python-jeepney"
fi

pon() { echo "dbus-send --system --dest=org.freedesktop.NetworkManager /org/freedesktop/NetworkManager org.freedesktop.DBus.Properties.Set string:org.freedesktop.NetworkManager string:Connectivity variant:uint32:$1"; }
caso portal "sleep 3; $(pon 4); sleep 3; $(pon 2); sleep 4" F_WIFI=portal
espera portal avisos 'This network asks you to sign in' "portal cautivo: avisa"
espera portal avisos 'xdg-open http://nmcheck.gnome.org/check_network_status.txt' "el botón abre la página de inicio de sesión"
n=$(grep -c 'sign in' "$T/portal/avisos")
if [[ $n == 1 ]]; then echo "  ok   un solo aviso por conexión, aunque el estado vaya y venga"; else echo "  MAL  avisó $n veces"; mal=1; fi

directos=$(grep -nE '(wifiEnabled|defaultAdapter\.enabled) = ' shell/src/quickshell/{Main.qml,syspanel/*.qml,popouts/*.qml,network/*.qml})
if [[ -z $directos ]]; then echo "  ok   ningún botón enciende la radio por su cuenta"; else echo "  MAL  botones sin aviso: $directos"; mal=1; fi

grep -q "encenderWifi(window.expectedWifiPower" shell/src/quickshell/network/NetworkControls.qml && echo "  ok   el botón del panel pasa por ahí" || { echo "  MAL  el botón del panel no avisa"; mal=1; }

if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
