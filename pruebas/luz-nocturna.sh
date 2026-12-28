#!/usr/bin/env bash
# Ajustes > Pantalla: si el filtro de luz azul no se puede poner (no hay control de gamma, como en una máquina
# virtual), se dice; antes el interruptor se quedaba encendido sin hacer nada y sin avisar.
# Uso: bash pruebas/luz-nocturna.sh   (necesita sway, quickshell y dbus)
set -u
cd "$(dirname "$0")/.." || exit 1
for p in sway swaymsg quickshell dbus-run-session python3; do
  command -v "$p" >/dev/null || { echo "OMITIDA: falta $p"; exit 0; }
done

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mal=0
mkdir -p "$T/bin"
cp -R "${SRCDIR:-shell/src}" "$T/src"

printf '#!/bin/sh\necho "$*" >>"$AVISOS"\n' >"$T/bin/notify-send"
printf '#!/bin/sh\necho "$*" >>"$GAMMA"\n[ -e "$FALLA" ] && exit 1\nexit 0\n' >"$T/bin/serpantinum-gamma"
chmod +x "$T/bin/notify-send" "$T/bin/serpantinum-gamma"
cp pruebas/raton.py "$T/raton.py"

cat >"$T/dentro.sh" <<'D'
S=$SERPANTINUM_DIR/quickshell/Shell.qml
quickshell -p "$S" >"$C/qs.log" 2>&1 & pid=$!
sleep 6
raton() { printf '%b' "$1" | python3 -I "$T/raton.py" 1366 768; }
quickshell -p "$S" ipc call main handleCommand open guide ""; sleep 8
raton 'mueve 171 173\nclic\n'; sleep 4
raton 'mueve 1203 90\nclic\n'; sleep 4
kill $pid; swaymsg exit
D

caso() {
  C=$T/$1; mkdir -p "$C/home/.local/state/serpantinum" "$C/rt"; chmod 700 "$C/rt"
  touch "$C/home/.local/state/serpantinum/first_launch.done" "$C/avisos" "$C/gamma"
  [[ $1 == falla ]] && touch "$C/no"
  printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$C" >"$C/sway.conf"
  env -u WAYLAND_DISPLAY -u DISPLAY -u LANGUAGE -u LC_ALL PATH="$T/bin:$PATH" T="$T" C="$C" AVISOS="$C/avisos" GAMMA="$C/gamma" FALLA="$C/no" LANG=C.UTF-8 HOME="$C/home" \
    XDG_RUNTIME_DIR="$C/rt" SERPANTINUM_DIR="$T/src" QS_DIR="$T/src/quickshell" WLR_BACKENDS=headless WLR_RENDERER=pixman \
    WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 timeout 90 dbus-run-session -- sway -c "$C/sway.conf" >"$C/sway.log" 2>&1
}

caso bien
if grep -q '^set' "$T/bien/gamma"; then echo "  ok   el interruptor pone el filtro"; else echo "  MAL  no llamó a serpantinum-gamma"; cat "$T/bien/gamma"; mal=1; fi
if [[ -s $T/bien/avisos ]]; then echo "  MAL  y si funciona no avisa"; cat "$T/bien/avisos"; mal=1; else echo "  ok   y si funciona no avisa"; fi
caso falla
n=$(grep -c 'Blue light filter' "$T/falla/avisos")
if [[ $n == 1 ]]; then echo "  ok   si no se puede, avisa una vez"; else echo "  MAL  avisó $n veces"; cat "$T/falla/avisos"; mal=1; fi

if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
