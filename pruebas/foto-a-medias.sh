#!/usr/bin/env bash
# Con el disco lleno, saveToFile puede decir que sí y dejar el PNG vacío o a medias. Dibujar y las fotos de los
# presets revisan el final del archivo, borran lo incompleto y avisan.
# Uso: bash pruebas/foto-a-medias.sh   (necesita sway, quickshell, dbus y poder montar un tmpfs chico: root)
set -u
cd "$(dirname "$0")/.." || exit 1
for p in sway swaymsg quickshell dbus-run-session python3; do
  command -v "$p" >/dev/null || { echo "OMITIDA: falta $p"; exit 0; }
done

T=$(mktemp -d)
# shellcheck disable=SC2154  # «m» se asigna en el for de la propia trampa
trap 'for m in "$T"/*/lleno; do umount "$m" 2>/dev/null; done; rm -rf "$T"' EXIT
mkdir "$T/probar" && mount -t tmpfs -o size=4k none "$T/probar" 2>/dev/null || { echo "OMITIDA: no se puede montar un tmpfs"; exit 0; }
umount "$T/probar"
mal=0
mkdir -p "$T/bin"
cp -R "${SRCDIR:-shell/src}" "$T/src"
printf '#!/bin/sh\necho "$*" >>"$AVISOS"\n' >"$T/bin/notify-send"
chmod +x "$T/bin/notify-send"

cat >"$T/src/quickshell/Prueba.qml" <<'Q'
import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "quickactions/actions"
import "guide/general"
ShellRoot {
    FloatingWindow {
        id: barra
        implicitWidth: 600; implicitHeight: 500
        DrawAction { id: dibujo; anchors.fill: parent }
        GeneralPresetsTab { id: ajustes; width: 600; height: 500; visible: false }
        Rectangle { id: foto; width: 400; height: 300; z: -1; color: "#336699"
            Repeater { model: 400; Text { x: (index * 37) % 390; y: (index * 53) % 290; text: index; color: Qt.hsla((index % 97) / 97, 0.7, 0.5, 1) } } }
    }
    IpcHandler {
        target: "prueba"
        function dibujar(p: string): void { dibujo.exportDrawing(p, function(ok) { console.log("DIBUJO", ok); }); }
        function barraFoto(): void {
            let b = ({});
            b[Quickshell.screens[0].name] = { visible: true, snapshotItem: foto, width: 400, height: 300,
                anchors: { top: true, bottom: false, left: true, right: false }, margins: { top: 0, bottom: 0, left: 0, right: 0 } };
            ShellSurfaces.bars = b;
            ajustes.captureSurfaces("p", function(s) { console.log("PRESET", !!(s && s.bar)); });
        }
        function widgetsFoto(): void {
            let pantalla = Quickshell.screens[0].name;
            let w = ({});
            w[pantalla.replace(/[^a-zA-Z0-9_-]/g, "_")] = [{ type: "time", x: 50, y: 50 }];
            ajustes.presets = [{ id: "p", name: "p", snapshot: { screen: pantalla, width: 800, height: 600 }, widgets: w }];
            ajustes.widgetCaptureQueue = ["p"];
            ajustes.startWidgetCapture();
        }
    }
}
Q

cat >"$T/dentro.sh" <<'D'
S=$SERPANTINUM_DIR/quickshell/Prueba.qml
quickshell -p "$S" >"$C/qs.log" 2>&1 & pid=$!
sleep 5
quickshell -p "$S" ipc call prueba dibujar "$C/lleno/dibujo.png"; sleep 3
quickshell -p "$S" ipc call prueba barraFoto; sleep 3
[[ $C == */lleno ]] && dd if=/dev/zero of="$C/lleno/relleno" bs=1k 2>/dev/null
quickshell -p "$S" ipc call prueba widgetsFoto; sleep 6
kill $pid; swaymsg exit
D

caso() { # nombre tamaño
  C=$T/$1; mkdir -p "$C/home/.local/state/serpantinum" "$C/rt" "$C/lleno"; chmod 700 "$C/rt"; touch "$C/avisos"
  mount -t tmpfs -o size="$2" none "$C/lleno"
  ln -s "$C/lleno" "$C/home/.local/state/serpantinum/presets"
  printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$C" >"$C/sway.conf"
  env -u WAYLAND_DISPLAY -u DISPLAY -u LANGUAGE -u LC_ALL HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 PATH="$T/bin:$PATH" T="$T" C="$C" AVISOS="$C/avisos" LANG=C.UTF-8 HOME="$C/home" \
    XDG_RUNTIME_DIR="$C/rt" SERPANTINUM_DIR="$T/src" QS_DIR="$T/src/quickshell" WLR_BACKENDS=headless WLR_RENDERER=pixman \
    WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 timeout 60 dbus-run-session -- sway -c "$C/sway.conf" >"$C/sway.log" 2>&1
}
ok() { if eval "$2"; then echo "  ok   $1"; else echo "  MAL  $1"; grep -a 'DIBUJO\|PRESET\|ERROR' "$C/qs.log"; ls -l "$C/lleno"; mal=1; fi; }

caso bien 4m
ok "con espacio, el dibujo se guarda" 'grep -aq "DIBUJO true" "$C/qs.log" && [[ -s $C/lleno/dibujo.png ]]'
ok "con espacio, la foto de la barra se guarda" 'grep -aq "PRESET true" "$C/qs.log" && [[ -s $C/lleno/p_bar.png ]]'
ok "y no avisa de nada" '! grep -q "save" "$C/avisos"'
ok "y la de los widgets también" '[[ -s $C/lleno/p_widgets.png ]]'
caso lleno 12k
ok "sin espacio, el dibujo no se da por guardado" 'grep -aq "DIBUJO false" "$C/qs.log"'
ok "y el PNG a medias se borra" '[[ ! -e $C/lleno/dibujo.png ]]'
ok "la foto a medias se quita del preset" 'grep -aq "PRESET false" "$C/qs.log" && [[ ! -e $C/lleno/p_bar.png ]]'
ok "tampoco queda a medias la de los widgets" '[[ ! -e $C/lleno/p_widgets.png ]]'
ok "y se avisa" 'grep -q "Couldn.t save" "$C/avisos"'

if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
