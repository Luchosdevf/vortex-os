#!/usr/bin/env bash
# La barra de Vortex Player en la ventana más angosta (940): el volumen debe quedar dentro, con y sin el nombre
# de la salida de audio.
#   pruebas/player-barra.sh     (necesita qmltestrunner)
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORRE="$(command -v qmltestrunner || echo /usr/lib/qt6/bin/qmltestrunner)"
[[ -x "$CORRE" ]] || { echo "  --  sin qmltestrunner: se salta"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-barra.XXXXXX")"
trap 'rm -rf "$T"' EXIT
cat >"$T/tst_barra.qml" <<QML
import QtQuick
import QtTest
import "file://$AQUI/apps/vortex-player/vortex_player/qml"
Item {
    id: raiz
    width: 940; height: 100
    QtObject {
        id: rep
        signal cambioCancion()
        property var cancion: ({})
        property string aleatorioModo: "no"; property string repetir: "no"; property string dormirTexto: ""
        property bool pausado: true; property bool hayAnterior: false; property bool haySiguiente: false; property bool dormirActivo: false
        property real posicion: 0; property real duracion: 0; property real velocidad: 1; property real abA: -1; property real abB: -1
        property int volumen: 80
    }
    QtObject {
        id: vp
        property var salida: ({}); property var remoto: ({}); property var ajustes: ({}); property var bajandoRadio: []
        property int versionGustos: 0; property int vistaPlaylist: -1
        function leGusta(r, v) { return false }
        function guardarVolumen(v) {}
    }
    Barra { id: barra; width: parent.width - 16; height: 92 }
    TestCase {
        name: "barra"; when: windowShown
        function derecha() {
            var v = findChild(barra, "volumen")
            return v.mapToItem(barra, v.width, 0).x
        }
        function test_volumen_dentro_data() {
            return [{ tag: "angosta", w: 924, salida: {} }, { tag: "con salida", w: 924, salida: { nombre: "Audífonos de Ana", hz: 48000 } },
                    { tag: "mediana", w: 1180, salida: {} }, { tag: "ancha", w: 1900, salida: {} }]
        }
        function test_volumen_dentro(d) {
            raiz.width = d.w + 16
            vp.salida = d.salida
            wait(50)
            verify(derecha() <= barra.width, "el volumen termina en " + derecha() + " de " + barra.width)
            var ancho = findChild(barra, "volumen").width
            verify(ancho >= 40 && ancho <= 110, "volumen de " + ancho)
            if (d.tag === "ancha") compare(ancho, 110)
        }
    }
}
QML
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software timeout 60 "$CORRE" -input "$T/tst_barra.qml" >"$T/salida" 2>&1
rc=$?
grep -aE 'FAIL|Loc:|Totals' "$T/salida"
((rc)) || echo "Todo bien"
exit "$rc"
