#!/usr/bin/env bash
# Task Manager, «Servicios»: la lista se vuelve a leer cada 5 s; si un servicio cambia (o le picas a «Detener»),
# no debe saltar arriba mientras lees. Cambiar de pestaña o buscar sí empieza desde arriba.
#   pruebas/tm-servicios.sh     (necesita qmltestrunner)
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORRE="$(command -v qmltestrunner || echo /usr/lib/qt6/bin/qmltestrunner)"
[[ -x "$CORRE" ]] || { echo "  --  sin qmltestrunner: se salta"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-tm-servicios.XXXXXX")"
trap 'rm -rf "$T"' EXIT
cat >"$T/tst_servicios.qml" <<QML
import QtQuick
import QtTest
Item {
    id: raiz
    width: 900; height: 500
    property QtObject tm: QtObject {
        property bool cargandoServicios: false
        property var serviciosUsuario: raiz.hacer("inactive")
        property var serviciosSistema: []
        property bool serviciosFalloUsuario: false
        property bool serviciosFalloSistema: false
        function cargarServicios() {}
        function servicio(a, b, c) {}
    }
    function hacer(estado) {
        var l = []
        for (var i = 0; i < 60; i++) l.push({unidad: "s" + i + ".service", nombre: "s" + i, descripcion: "d", activo: i === 30 ? estado : "active", sub: "running", cambiable: true, alInicio: "enabled"})
        return l
    }
    function texto(o, parte) {
        if (o.visible === false) return false
        if (typeof o.text === "string" && o.text.indexOf(parte) >= 0) return true
        var h = o.contentItem !== undefined && o.model !== undefined ? o.children : o.children
        for (var i = 0; i < h.length; i++) if (texto(h[i], parte)) return true
        return false
    }
    function lista(o) {
        if (o.contentY !== undefined && o.model !== undefined) return o
        for (var i = 0; i < o.children.length; i++) { var r = lista(o.children[i]); if (r) return r }
        return null
    }
    Loader { id: l; anchors.fill: parent; source: "file://$AQUI/rust/apps/vortex-task-manager/qml/PaginaServicios.qml" }
    TestCase {
        name: "servicios"; when: windowShown
        function test_scroll() {
            tryVerify(() => l.item !== null)
            var v = raiz.lista(l.item)
            verify(v)
            wait(100)
            v.contentY = 900
            wait(50)
            raiz.tm.serviciosUsuario = raiz.hacer("activating")
            wait(100)
            compare(v.count, 60)
            compare(v.contentY, 900)
            l.item.filtro = "s"
            wait(100)
            compare(v.contentY, v.originY)
        }
        function test_systemctl_falla() {
            tryVerify(() => l.item !== null)
            l.item.filtro = ""
            raiz.tm.serviciosUsuario = []
            raiz.tm.serviciosFalloUsuario = true
            wait(100)
            verify(raiz.texto(l.item, "No pude leer los servicios"), "dice que no hay en vez de que falló")
            verify(!raiz.texto(l.item, "No hay servicios"))
        }
    }
}
QML
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software timeout 60 "$CORRE" -input "$T/tst_servicios.qml" >"$T/salida" 2>&1
codigo=$?
grep -E 'FAIL|Actual|Expected|Totals|QML|Error' "$T/salida"
exit "$codigo"
