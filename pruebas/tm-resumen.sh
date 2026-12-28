#!/usr/bin/env bash
# Task Manager en la ventana más angosta (900): la tarjeta «Tu PC» enseña la RAM entera, sin puntos suspensivos;
# ancha, sigue con CPU y RAM.
#   pruebas/tm-resumen.sh     (necesita qmltestrunner)
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORRE="$(command -v qmltestrunner || echo /usr/lib/qt6/bin/qmltestrunner)"
[[ -x "$CORRE" ]] || { echo "  --  sin qmltestrunner: se salta"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-tm-resumen.XXXXXX")"
trap 'rm -rf "$T"' EXIT
cat >"$T/tst_resumen.qml" <<QML
import QtQuick
import QtTest
Item {
    id: raiz
    width: 656; height: 560
    property QtObject tm: QtObject {
        property var resumen: ({cpu: 17, memUsada: 3.7 * 1073741824, memTotal: 15.6 * 1073741824})
        property var grupos: []
        property var procesos: []
    }
    function detalles(o, l) {
        if (o.objectName === "detalle" && o.text.indexOf("RAM ") >= 0 && o.text.indexOf(" de ") > 0) l.push(o)
        for (var i = 0; i < o.children.length; i++) raiz.detalles(o.children[i], l)
        return l
    }
    Loader { id: l; anchors.fill: parent; source: "file://$AQUI/rust/apps/vortex-task-manager/qml/PaginaProcesos.qml" }
    TestCase {
        name: "resumen"; when: windowShown
        function test_ram_entera() {
            tryVerify(() => l.item !== null)
            wait(100)
            var t = raiz.detalles(l.item, []).filter(x => x.text.indexOf("de RAM") < 0)[0]
            verify(t)
            compare(t.text, "RAM 3,7 GB de 15,6 GB")
            verify(!t.truncated, "cortada: " + t.text + " en " + t.width)
            raiz.width = 1400
            wait(100)
            compare(t.text, "CPU 17 % · RAM 3,7 GB de 15,6 GB")
            verify(!t.truncated)
        }
    }
}
QML
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software timeout 60 "$CORRE" -input "$T/tst_resumen.qml" >"$T/salida" 2>&1
codigo=$?
grep -aE 'FAIL|Actual|Expected|Loc:|Totals' "$T/salida"
exit "$codigo"
