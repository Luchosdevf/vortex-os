#!/usr/bin/env bash
# Local AI: el Markdown del chat y de las notas solo abre direcciones web y de correo.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
correr="$(command -v qmltestrunner || echo /usr/lib/qt6/bin/qmltestrunner)"
[[ -x "$correr" ]] || { echo "local-ai-enlaces: falta qmltestrunner; se salta"; exit 0; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat >"$tmp/tst_enlaces.qml" <<QML
import QtQuick
import QtTest
import "file://$raiz/rust/apps/vortex-local-ai/qt/qml"

TestCase {
    name: "Enlaces"
    Markdown { id: m; markdown: "hola" }
    function test_solo_web_y_correo() {
        for (const bien of ["https://vortex.test/a", "HTTP://vortex.test", "mailto:a@vortex.test"])
            verify(m.seAbre(bien), bien)
        for (const mal of ["file:///etc/passwd", "smb://equipo/x", "apt:paquete", "/usr/bin/x", "javascript:1"])
            verify(!m.seAbre(mal), mal)
    }
}
QML
QT_QPA_PLATFORM=offscreen HOME="$tmp" XDG_RUNTIME_DIR="$tmp" "$correr" -input "$tmp/tst_enlaces.qml"
