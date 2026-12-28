#!/usr/bin/env bash
# Nombres de fuera con etiquetas no hacen que se visite ninguna dirección: se pintan tal cual.
# Necesita qml6 y python3. Levanta un servidor solo en 127.0.0.1 y cuenta lo que le piden.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"; SERVIDOR=""
trap '[[ -n "$SERVIDOR" ]] && kill "$SERVIDOR" 2>/dev/null; rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }

echo "== Todo Text declara su formato"
(cd "$AQUI" && python3 -I pruebas/texto-plano.py) && bien "ningún Text sin textFormat" || mal "hay Text sin textFormat"

cat >"$T/servidor.py" <<'PY'
import http.server, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        open(sys.argv[1] + "/pedidos", "a").write(s.path + "\n"); s.send_response(404); s.end_headers()
    def log_message(*a): pass
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
open(sys.argv[1] + "/puerto", "w").write(str(s.server_port))
s.serve_forever()
PY
python3 -I "$T/servidor.py" "$T" & SERVIDOR=$!
for _ in {1..50}; do [[ -s "$T/puerto" ]] && break; sleep 0.1; done
U="http://127.0.0.1:$(<"$T/puerto")"

# Cada caso va en una ventana aparte y con su propia dirección. «control» no usa nada de Vortexine's y sí
# debe pedirla (si no, la prueba no probaría nada).
caso() { # NOMBRE  QML
  cat >"$T/$1.qml" <<QML
import QtQuick
import QtQuick.Controls.Basic
import "file://$AQUI/apps/vortex-player/vortex_player/qml"
ApplicationWindow {
    id: v
    visible: true; width: 600; height: 500
    property string malo: "x <img src='$U/$1'> y"
    $2
    Timer { interval: 1500; running: true; onTriggered: Qt.quit() }
}
QML
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1 timeout 30 qml6 "$T/$1.qml" >"$T/$1.log" 2>&1
  echo $? >"$T/$1.salida"
}
caso control 'Text { text: v.malo }'
caso plano 'Text { textFormat: Text.PlainText; text: v.malo }'
caso boton 'Button { text: Tema.plano(v.malo) }'
caso globo 'BotonIcono { ayuda: v.malo; Component.onCompleted: ToolTip.show(ToolTip.text) }'
caso menu 'Menu { id: m; MenuItem { text: Tema.plano(v.malo) } } Component.onCompleted: m.open()'
caso dialogo 'Dialog { id: d; title: Tema.plano(v.malo) } Component.onCompleted: d.open()'

echo "== Con un servidor local mirando"
grep -qx /control "$T/pedidos" 2>/dev/null && bien "sin la protección sí se pide (la prueba ve las peticiones)" ||
  { mal "el control no llegó: la prueba no sirve"; tail -5 "$T/control.log"; }
for n in plano boton globo menu dialogo; do
  if grep -qx "/$n" "$T/pedidos" 2>/dev/null; then mal "$n: pidió la dirección"
  elif [[ "$(<"$T/$n.salida")" != 0 ]]; then mal "$n: la ventana se cerró con error $(<"$T/$n.salida")"
  else bien "$n: no pide nada"; fi
done
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS MAL"; exit 1; }
