#!/usr/bin/env bash
# Un archivo dañado de recordatorios o cuentas regresivas no se pisa sin dejar copia («.danado»). Carga los
# singletons de verdad en un quickshell sin pantalla, con lo demás de mentira, y agrega uno nuevo encima.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
q="$raiz/shell/src/quickshell"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-danado.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/qs/singletons/system" "$T/qs/launcher" "$T/estado/recordatorios" "$T/estado/cuentas" "$T/run"
chmod 700 "$T/run"
cp "$q/singletons/system/Recordar.qml" "$q/singletons/system/Cuentas.qml" "$T/qs/singletons/system/"
cp "$q/launcher/Cuentas.js" "$T/qs/launcher/"
falso() { printf 'pragma Singleton\nimport QtQuick\nQtObject {\n%s\n}\n' "$2" >"$T/qs/$1.qml"; echo "singleton $1 $1.qml" >>"$T/qs/qmldir"; }
falso I18n 'function t(c, d) { return d || c; }'
falso Caching "function getStateDir(n) { return \"$T/estado/\" + n; }"
falso DateTime 'property string shortDate: ""; property string year: ""'
falso Sounds 'function playSfx(a, b) {}'
printf 'singleton Recordar Recordar.qml\nsingleton Cuentas Cuentas.qml\n' >"$T/qs/singletons/system/qmldir"
cat >"$T/qs/shell.qml" <<'QML'
import QtQuick
import Quickshell
import "singletons/system"
ShellRoot {
    Component.onCompleted: { Recordar.iniciar(); Cuentas.cargado; }
    Timer {
        interval: 1500; running: true
        onTriggered: { Recordar.agregar(Date.now() + 3600000, "nuevo"); Cuentas.agregar("examen", "2099-01-01"); fin.start(); }
    }
    Timer { id: fin; interval: 1500; onTriggered: Qt.quit() }
}
QML
echo '[{"cuando": 1, "texto": "lo mío"' >"$T/estado/recordatorios/lista.json"
echo '{"no es": "una lista"}' >"$T/estado/cuentas/lista.json"
QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR="$T/run" timeout 30 quickshell -p "$T/qs" >"$T/log" 2>&1 || true
grep -q nuevo "$T/estado/recordatorios/lista.json" || { cat "$T/log"; echo "json-danado: no llegó a guardar" >&2; exit 1; }
grep -q 'lo mío' "$T/estado/recordatorios/lista.json.danado" 2>/dev/null || { echo "json-danado: se perdieron los recordatorios dañados" >&2; exit 1; }
grep -q 'no es' "$T/estado/cuentas/lista.json.danado" 2>/dev/null || { echo "json-danado: se perdieron las cuentas dañadas" >&2; exit 1; }
# Los demás que guardan datos de la persona dejan la misma copia (solo se revisa que esté escrito).
for f in buscaminas/BuscaminasPopup.qml quickactions/actions/DrawAction.qml widgets/WidgetLoader.qml quickactions/actions/Notes.qml; do
  grep -q '\.danado' "$q/$f" || { echo "json-danado: $f pisa su archivo dañado sin copia" >&2; exit 1; }
done
echo "json-danado: bien"
