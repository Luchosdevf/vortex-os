#!/usr/bin/env bash
# Los paneles de la edición gratis sin ratón: se abren en el shell de verdad (sway sin pantalla) y con Tab, Enter
# y flechas (wtype) se llega a los botones. Los comandos vortex-* son de mentira y apuntan lo que les piden.
# Necesita quickshell, sway, wtype y grim; si falta alguno, se salta.
#
#   pruebas/paneles-teclado.sh [carpeta para las capturas]
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for c in quickshell sway wtype grim dbus-run-session; do
  command -v "$c" >/dev/null || { echo "  --  falta $c: se salta"; exit 0; }
done
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-teclado.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FOTOS="${1:-$T}"
mkdir -p "$T/bin" "$T/home/.local/state/serpantinum" "$T/rt" "$FOTOS"
chmod 700 "$T/rt"
touch "$T/home/.local/state/serpantinum/first_launch.done"
apunta() { printf '#!/bin/sh\necho "%s $*" >>"%s/log"\n%s\n' "$1" "$T" "$2" >"$T/bin/$1"; chmod +x "$T/bin/$1"; }
apunta vortex-arreglar '[ "$1" = revisar ] && echo "[{\"id\":\"sonido\",\"estado\":\"mal\",\"titulo\":\"Sonido\",\"detalle\":\"apagado\",\"arreglo\":\"sonido\"}]"'
apunta vortex-reporte 'echo listo'
apunta vortex-restore '[ "$1" = lista ] && echo "[]"'
apunta vortex-onedrive '[ "$1" = estado ] && echo "{\"instalado\":true,\"conectado\":true}"'
apunta vortex-mods 'echo "[]"'
apunta xdg-open ''

cat >"$T/dentro.sh" <<'D'
quickshell -p "$Q" >"$T/qs.log" 2>&1 &
pid=$!
sleep 6
abre() { quickshell -p "$Q" ipc call main handleCommand open "$1" "" >/dev/null 2>&1; sleep 4; : >"$T/log"; }
cierra() { quickshell -p "$Q" ipc call main handleCommand close "$1" "" >/dev/null 2>&1; sleep 1.5; }
tecla() { wtype -s 300 "$@"; sleep 0.7; }
# Tab hasta que Enter provoque «$1» (o se acaben los intentos).
tab_hasta() {
  for i in $(seq 1 14); do
    tecla -k Tab
    [ "$i" = 1 ] && grim "$FOTOS/$2.png"
    tecla -k Return
    sleep 0.5
    grep -q -- "$1" "$T/log" && { echo "ok $2: Tab y Enter llegan a «$1» ($i)"; return; }
  done
  echo "MAL $2: no se llega a «$1»: $(tr '\n' ';' <"$T/log")"
  grim "$FOTOS/$2-mal.png"
}
abre arreglar
# La foto del marco, con el teclado todavía puesto (al irse wtype, la ventana deja de tener el foco).
(sleep 2; grim "$FOTOS/marco.png") &
wtype -s 300 -k Tab -s 3000
wait $!
tab_hasta "vortex-arreglar arreglar sonido" arreglar; tab_hasta vortex-reporte reporte
tecla -k Escape; sleep 1; grim "$FOTOS/cerrado.png"; : >"$T/log"
tecla -k Return; [ -s "$T/log" ] && echo "MAL Esc no cerró el panel" || echo "ok Esc cierra"
abre restore; tab_hasta "vortex-restore crear" restore; cierra restore
abre onedrive; tab_hasta "vortex-onedrive montar" onedrive; tab_hasta "vortex-onedrive desconectar" desconectar; cierra onedrive
# La primera vez la carpeta no existe. Tab llega a «Nuevo widget», y pulsarlo otra vez no pisa al primero.
abre htmlwidgets
tecla -k Tab; tecla -k Return; sleep 1; tecla -k Return; sleep 1
n="$(find "$HOME/.config/vortex/widgets-html" -name '*.html' 2>/dev/null | wc -l)"
[ "$n" -ge 1 ] && echo "ok htmlwidgets: Tab y Enter crean uno" || echo "MAL htmlwidgets: no se creó nada"
[ "$n" = 2 ] && echo "ok htmlwidgets: el segundo no pisa al primero" || echo "MAL htmlwidgets: con dos pulsaciones hay $n archivos"
grim "$FOTOS/htmlwidgets.png"; cierra htmlwidgets
# Con muchos archivos: Tab los recorre en orden aun después de dar la vuelta, Enter abre uno y deja escribir.
W="$HOME/.config/vortex/widgets-html"
rm -f "$W"/*; for i in $(seq -w 0 29); do echo "<p>$i</p>" >"$W/a$i.html"; done
abre htmlwidgets
for i in $(seq 1 40); do tecla -k Tab; done   # Nuevo, 30 archivos, Guardar, Poner; Nuevo, a00… a05
tecla -k Return; sleep 1; tecla ZZZ; tecla -M ctrl -k s -m ctrl; sleep 1
[ "$(grep -l ZZZ "$W"/*)" = "$W/a05.html" ] && echo "ok htmlwidgets: con 30 archivos, en orden y se puede escribir" ||
  echo "MAL htmlwidgets: esperaba escribir en a05 y fue en «$(grep -l ZZZ "$W"/*)»"
grim "$FOTOS/htmlwidgets-30.png"; cierra htmlwidgets
abre modrinth; tab_hasta "vortex-mods agregar" mods; cierra modrinth
abre buscaminas; grim "$FOTOS/minas-antes.png"
tecla -k Right -k Down -k Return; sleep 1; grim "$FOTOS/minas.png"
kill $pid
swaymsg exit
D
printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$T" >"$T/sway.conf"
env -u WAYLAND_DISPLAY -u DISPLAY T="$T" FOTOS="$FOTOS" Q="$AQUI/shell/src/quickshell/Shell.qml" \
  SERPANTINUM_DIR="$AQUI/shell/src" HOME="$T/home" XDG_RUNTIME_DIR="$T/rt" PATH="$T/bin:$PATH" \
  WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
  timeout 400 dbus-run-session sway -c "$T/sway.conf" >"$T/sway.log" 2>&1
grep -E '^(ok|MAL)' "$T/salida" | sed 's/^/  /'
[[ -s "$T/salida" ]] && ! grep -q '^MAL' "$T/salida" && echo "Todo bien" || { echo "Hay fallos"; exit 1; }
