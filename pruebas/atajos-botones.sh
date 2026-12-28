#!/usr/bin/env bash
# Un atajo de ventana (Espacio, Enter) no debe quitarle la tecla al botón que tiene el foco del teclado, ni al revés:
# con clic de ratón, Espacio sigue siendo el atajo.
#   pruebas/atajos-botones.sh     (necesita qmltestrunner)
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORRE="$(command -v qmltestrunner || echo /usr/lib/qt6/bin/qmltestrunner)"
[[ -x "$CORRE" ]] || { echo "  --  sin qmltestrunner: se salta"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-atajos.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
correr() {
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software timeout 60 "$CORRE" -input "$1" >"$T/salida" 2>&1 || FALLOS=1
  grep -aE 'FAIL|Actual|Expected|Loc:|Totals' "$T/salida"
}

# Vortex Player: Espacio pausa; con Tab en un botón, Espacio aprieta ese botón
for boton in Boton BotonIcono; do
  cat >"$T/tst_$boton.qml" <<QML
import QtQuick
import QtTest
import "file://$AQUI/apps/vortex-player/vortex_player/qml"
Item {
    id: raiz
    width: 200; height: 100
    property int atajo: 0
    property int clics: 0
    Shortcut { sequence: "Space"; onActivated: raiz.atajo++ }
    $boton { id: b; onClicked: raiz.clics++ }
    TestCase {
        name: "$boton"; when: windowShown
        function test_foco_de_teclado() {
            b.forceActiveFocus(Qt.TabFocusReason)
            keyClick(Qt.Key_Space)
            compare([raiz.atajo, raiz.clics], [0, 1])
        }
        function test_sin_foco() {
            raiz.atajo = 0; raiz.clics = 0
            raiz.forceActiveFocus()
            keyClick(Qt.Key_Space)
            compare([raiz.atajo, raiz.clics], [1, 0])
        }
    }
}
QML
  correr "$T/tst_$boton.qml"
done

# Vortexine Video: con un error de cámara, Enter aprieta «Reintentar» (el atajo del disparador se lo comía)
cat >"$T/tst_video.qml" <<QML
import QtQuick
import QtTest
Item {
    id: raiz
    width: 10; height: 10
    property QtObject vv: QtObject {
        signal mostrarVentana()
        property bool sinCamara: true
        property string ultima: ""
        property string miniatura: ""
        property bool ultimaEsVideo: false
        function ajuste(c) { return c === "modo" ? "foto" : c === "temporizador" ? 0 : c === "microfono" || c === "cuadricula" ? false : "" }
        function guardar(c, v) {}
        function resoluciones(f) { return [] }
        function elegirFormato(f, p) { return -1 }
        function etiquetaResolucion(t) { return t }
        function duracion(ms) { return "" }
    }
    Loader { id: l; source: "file://$AQUI/rust/apps/vortex-video/qt/qml/Main.qml" }
    TestCase {
        id: caso
        name: "video"; when: windowShown
        function boton(o) {
            if (o.contentItem && o.contentItem.text === "Reintentar") return o
            for (var i = 0; i < o.children.length; i++) { var r = boton(o.children[i]); if (r) return r }
            return null
        }
        function test_enter_reintenta() {
            tryVerify(() => l.item !== null)
            var v = l.item
            caso.parent = v.contentItem
            v.requestActivate()
            v.errorCamara = "No se pudo abrir tu cámara"
            wait(200)
            var b = boton(v.contentItem)
            verify(b)
            b.forceActiveFocus(Qt.TabFocusReason)
            keyClick(Qt.Key_Return)
            compare(v.errorCamara, "")
        }
    }
}
QML
correr "$T/tst_video.qml"
((FALLOS)) || echo "Todo bien"
exit "$FALLOS"
