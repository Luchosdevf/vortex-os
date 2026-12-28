#!/usr/bin/env bash
# Ninguna app abre más grande que la pantalla: en modo KDE las ventanas flotan con el tamaño que pide la app, y en
# 1366×768 Camera, Codify, Local AI y Runner quedaban cortadas (la barra de título, fuera). Toma las líneas de tamaño
# de cada Main.qml y las evalúa en una pantalla virtual.
#   pruebas/apps-caben.sh   (pide qml de Qt 6 y sway)
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
t="$(mktemp -d)"
chmod 700 "$t"
trap 'rm -rf -- "${t:?}"' EXIT
qml="$(command -v qml6 || command -v qml || echo /usr/lib/qt6/bin/qml)"
fallos=0
for pantalla in 1366x768 1920x1080; do
  ancho="${pantalla%x*}" alto="${pantalla#*x}"
  for app in "$raiz"/rust/apps/*/qt/qml/Main.qml; do
    nombre="${app%/qt/qml/Main.qml}" nombre="${nombre##*/}"
    tam="$(grep -E '^    (width|height|minimumWidth|minimumHeight): [^a-z]*(Math\.|[0-9])' "$app" || true)"
    [[ -n "$tam" ]] || continue
    printf 'import QtQuick\nimport QtQuick.Window\nWindow {\n    id: v\n%s\n    visible: true\n    Timer { running: true; interval: 300; onTriggered: { console.log("TAM", v.width, v.height); Qt.quit() } }\n}\n' "$tam" >"$t/v.qml"
    printf '"%s" "%s" >"%s" 2>&1\nswaymsg exit\n' "$qml" "$t/v.qml" "$t/sale" >"$t/dentro"
    printf 'output HEADLESS-1 resolution %s\nfloating_maximum_size -1 x -1\nfor_window [title=".*"] floating enable\nexec sh %s\n' "$pantalla" "$t/dentro" >"$t/sway"
    rm -f "$t/sale"
    env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR="$t" WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
      QT_QPA_PLATFORM=wayland QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES="qml.debug=true;js.debug=true" \
      timeout 30 sway -c "$t/sway" >/dev/null 2>&1 || true
    read -r w h < <(sed -n 's/.*TAM //p' "$t/sale" 2>/dev/null) || true
    if [[ -z "${h:-}" ]] || ((w > ancho || h > alto)); then
      echo "  MAL $nombre en $pantalla: ${w:-?}x${h:-?}"
      fallos=$((fallos + 1))
    else
      echo "  ok  $nombre en $pantalla: ${w}x$h"
    fi
    unset w h
  done
done
exit $((fallos > 0))
