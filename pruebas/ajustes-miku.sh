#!/usr/bin/env bash
# Ajustes > General sin el paquete vortex-miku: el interruptor de «Miku en 3D» no puede salir encendido ni dejarse
# pulsar. Con un vortex-miku falso, refleja su estado.
# Uso: bash pruebas/ajustes-miku.sh   (necesita sway, quickshell y dbus)
set -u
cd "$(dirname "$0")/.." || exit 1
for p in sway swaymsg quickshell dbus-run-session python3; do
  command -v "$p" >/dev/null || { echo "OMITIDA: falta $p"; exit 0; }
done

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mal=0
mkdir -p "$T/bin"
cp -R "${SRCDIR:-shell/src}" "$T/src"
printf '#!/bin/sh\n' >"$T/bin/notify-send"; chmod +x "$T/bin/notify-send"

# Puerta solo para la prueba: lo que enseña el interruptor.
python3 -I - "$T/src/quickshell/guide/general/GeneralAssistantSection.qml" <<'P'
import sys
p = sys.argv[1]; t = open(p).read()
i = t.index('    function refreshState() {')
t = t[:i] + """    IpcHandler {
        target: "miku"
        function ver(): string { return "encendido=" + avatarToggle.checked + " activo=" + avatarToggle.enabled; }
    }

""" + t[i:]
open(p, 'w').write(t)
P

cat >"$T/dentro.sh" <<'D'
S=$SERPANTINUM_DIR/quickshell/Shell.qml
quickshell -p "$S" >"$C/qs.log" 2>&1 & pid=$!
sleep 6
q() { quickshell -p "$S" ipc call "$@"; }
q main handleCommand open guide ""; sleep 8
printf 'mueve 171 131\nclic\n' | python3 -I "$T/raton.py" 1366 768; sleep 5
q miku ver
kill $pid; swaymsg exit
D
cp pruebas/raton.py "$T/raton.py"

caso() {
  C=$T/$1; mkdir -p "$C/home/.local/state/serpantinum" "$C/rt"; chmod 700 "$C/rt"
  touch "$C/home/.local/state/serpantinum/first_launch.done"
  printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$C" >"$C/sway.conf"
  env -u WAYLAND_DISPLAY -u DISPLAY -u LANGUAGE -u LC_ALL PATH="$2$PATH" T="$T" C="$C" LANG=C.UTF-8 HOME="$C/home" \
    XDG_RUNTIME_DIR="$C/rt" SERPANTINUM_DIR="$T/src" QS_DIR="$T/src/quickshell" WLR_BACKENDS=headless WLR_RENDERER=pixman \
    WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 timeout 90 dbus-run-session -- sway -c "$C/sway.conf" >"$C/sway.log" 2>&1
}
espera() { if grep -qF -- "$2" "$T/$1/salida"; then echo "  ok   $3"; else echo "  MAL  $3"; sed 's/^/       /' "$T/$1/salida"; mal=1; fi; }

if command -v vortex-miku >/dev/null; then echo "  --   este equipo tiene vortex-miku: no se prueba el caso sin él"
else
  caso sin ""
  espera sin 'encendido=false activo=false' "sin el paquete, el interruptor sale apagado y no se deja pulsar"
fi
mkdir -p "$T/miku"; printf '#!/bin/sh\n[ "$1" = estado ] && printf "avatar=on\\nabierta=no\\n"\nexit 0\n' >"$T/miku/vortex-miku"; chmod +x "$T/miku/vortex-miku"
caso con "$T/miku:"
espera con 'encendido=true activo=true' "con el paquete, refleja su estado y se puede pulsar"

if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
