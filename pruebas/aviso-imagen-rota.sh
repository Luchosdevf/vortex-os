#!/usr/bin/env bash
# Un aviso cuya imagen no existe no pide el icono «textura rota» (cuadro magenta): se queda sin imagen. La que
# sí existe se sigue cargando. Shell de verdad, en un sway sin pantalla, sobre una copia.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")/.." && pwd)
for c in quickshell sway notify-send dbus-run-session python3; do
    command -v "$c" >/dev/null || { echo "  (sin $c: no se prueba)"; exit 0; }
done
mal=0
T=$(mktemp -d "${TMPDIR:-/tmp}/vortex-aviso.XXXXXX"); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home/.local/state/serpantinum" "$T/rt"; chmod 700 "$T/rt"
touch "$T/home/.local/state/serpantinum/first_launch.done"
cp -R "$AQUI/shell/src" "$T/src"
# La copia apunta qué imagen de fondo cargó cada tarjeta y con qué resultado (1 = lista, 3 = error).
sed -i 's|^\( *\)id: rawBgImg$|&\n\1onStatusChanged: console.log("FONDO", status, source)|' "$T/src/quickshell/notifications/types/Screenshot.qml"
python3 -I -c 'import struct,sys,zlib
def c(t,d): return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d))
open(sys.argv[1],"wb").write(b"\x89PNG\r\n\x1a\n"+c(b"IHDR",struct.pack(">IIBBBBB",8,8,8,2,0,0,0))+c(b"IDAT",zlib.compress((b"\0"+b"\x80"*24)*8))+c(b"IEND",b""))' "$T/foto.png"
cat >"$T/dentro.sh" <<'D'
quickshell -p "$T/src/quickshell/Shell.qml" >"$T/qs.log" 2>&1 &
pid=$!
sleep 6
n() { notify-send -t 60000 -a Screenshot "$@" "caso" "cuerpo"; sleep 1.5; }
n -i /no/hay/foto.png
n -h string:image-path:/no/hay/hint.png
n -h string:image-path:nombre-que-no-existe
n -i image://icon/nada-de-nada
n -i otro-que-no-existe
n -i http://127.0.0.1:9/x.png
cp "$T/qs.log" "$T/rotas.log"
n -h "string:image-path:$T/foto.png"
quickshell -p "$T/src/quickshell/Shell.qml" ipc call main handleCommand open system "" >/dev/null 2>&1
sleep 4
kill $pid
swaymsg exit
D
printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$T" >"$T/sway.conf"
env -u WAYLAND_DISPLAY -u DISPLAY T="$T" SERPANTINUM_DIR="$T/src" HOME="$T/home" XDG_RUNTIME_DIR="$T/rt" \
    WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
    timeout 120 dbus-run-session sway -c "$T/sway.conf" >"$T/sway.log" 2>&1
comprueba() { if eval "$2"; then echo "  ok  $1"; else echo "  MAL $1"; mal=1; fi; }
comprueba "el shell llegó a recibir los avisos" 'grep -q FONDO "$T/qs.log"'
comprueba "ninguna imagen que falta pide el cuadro de textura rota" '! grep -q "Could not load icon" "$T/qs.log"'
comprueba "ningún fondo roto queda como imagen lista" '! grep -q "FONDO 1 " "$T/rotas.log"'
comprueba "la imagen que sí existe se carga" 'grep -q "FONDO 1 file://$T/foto.png" "$T/qs.log"'
[[ $mal == 0 ]] && echo "Todo bien" || { grep -E "FONDO|Could not" "$T/qs.log" | head -20; exit 1; }
