#!/usr/bin/env bash
# Lo primero que ve quien no sabe Linux: el botón de la presentación responde a un clic (no hay que adivinar que se
# mantiene apretado) y a Enter, la Bienvenida dice cómo abrir la terminal y pedir ayuda en los 23 idiomas, y la
# ventana de «no se pudo instalar» de la USB también.
#
#   pruebas/primer-arranque.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
Q="$AQUI/shell/src/quickshell"
fallos=0
bien() { printf '  ok  %s\n' "$1"; }
mal() { printf '  MAL %s\n' "$1"; fallos=$((fallos + 1)); }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-primero.XXXXXX")"
trap 'rm -rf "$T"' EXIT

n=0
for f in "$AQUI"/shell/src/assets/languages/*.json; do
  a="$(jq -r '.guide.welcome.ayuda // ""' "$f")"
  [[ $a == *"Super + T"* && $a == *"vortex reporte"* && $a == *"Wi"* || $a == *"Super + T"* && $a == *"vortex reporte"* && $a == *"وای"* || $a == *"Super + T"* && $a == *"vortex reporte"* && $a == *"الواي"* ]] && n=$((n + 1))
done
((n == $(find "$AQUI/shell/src/assets/languages" -name '*.json' | wc -l))) && grep -q 'guide.welcome.ayuda' "$Q/guide/WelcomeTab.qml" \
  && bien "la Bienvenida dice terminal, Wi-Fi y cómo pedir ayuda ($n idiomas)" || mal "faltan idiomas con la ayuda de la Bienvenida ($n)"

grep -q 'sequences: \["Return", "Enter", "Space"\]' "$Q/serp/Start.qml" && grep -q 'mantener: false' "$Q/serp/Start.qml" \
  && bien "la presentación se pasa con Enter o con un clic" || mal "la presentación pide adivinar cómo pasarla"

eval "$(sed -n '/^consejo() {/,/^}/p' "$AQUI/iso/airootfs/usr/local/bin/vortex-instalador")"
c="$(consejo "algo falló")"
[[ $c == *"Windows + T"* && $c == *"/issues"* ]] && bien "si la instalación falla, se dice cómo abrir una terminal y pedir ayuda" \
  || mal "la ventana de fallo no dice cómo abrir una terminal ni pedir ayuda"

QTR="$(command -v qmltestrunner6 || echo /usr/lib/qt6/bin/qmltestrunner)"
if [[ -x "$QTR" ]]; then
  mkdir -p "$T/reusables/buttons"
  cp "$Q/reusables/buttons/FillButton.qml" "$T/reusables/buttons/"
  # Las piezas de dibujo (sombreadores) se cambian por huecos con las mismas propiedades.
  python3 -I - "$T/reusables/buttons" <<'P'
import re, sys, pathlib
d = pathlib.Path(sys.argv[1]); t = (d / "FillButton.qml").read_text()
propias = {}
for m in re.finditer(r"^( *)(GlassFill|FluidWave|LiquidFill|LiquidGlass|WallpaperBlur) \{\n(.*?)^\1\}", t, re.M | re.S):
    s = len(m.group(1)) + 4
    nombres = re.findall(rf"^ {{{s}}}(\w+)(?=:)", m.group(3), re.M) + re.findall(r"property \w+ (\w+)", m.group(3))
    propias.setdefault(m.group(2), set()).update(n for n in nombres if n not in ("id", "anchors", "visible", "width", "height", "x", "y", "z", "opacity", "radius", "scale"))
for tipo, ps in propias.items():
    cuerpo = "".join(f"    property var {p}\n" for p in sorted(ps)) + "    property real radius\n    property bool active: false\n"
    for m in re.finditer(r"property \w+ (\w+)", "".join(x.group(0) for x in re.finditer(rf"{tipo} \{{.*?\n        \}}", t, re.S))):
        cuerpo = cuerpo.replace(f"    property var {m.group(1)}\n", "")
    (d / f"{tipo}.qml").write_text("import QtQuick\nItem {\n" + cuerpo + "}\n")
P
  printf 'singleton ThemeBackend 1.0 ThemeBackend.qml\nsingleton I18n 1.0 I18n.qml\nsingleton Sounds 1.0 Sounds.qml\n' >"$T/qmldir"
  printf 'pragma Singleton\nimport QtQuick\nQtObject { property color blue: "blue"; property color mantle: "black"; property color base: "black"; property color text: "white"; property color crust: "black"; property string fontFamily: "Sans"; property string iconFont: "Sans" }\n' >"$T/ThemeBackend.qml"
  printf 'pragma Singleton\nimport QtQuick\nQtObject { property bool rtl: false; property int layoutDirection: 0; property int textAlignment: 1 }\n' >"$T/I18n.qml"
  printf 'pragma Singleton\nimport QtQuick\nQtObject { function playSfx() {} function playUntilStopped() { return -1 } function stopSfx() {} }\n' >"$T/Sounds.qml"
  cat >"$T/tst_boton.qml" <<'Q'
import QtQuick
import QtTest
import "reusables/buttons"

Item {
    width: 400; height: 200
    FillButton { id: suelto; width: 200; height: 48; mantener: false; fillDuration: 200 }
    FillButton { id: sostenido; y: 100; width: 200; height: 48; fillDuration: 200 }
    SignalSpy { id: a; target: suelto; signalName: "triggered" }
    SignalSpy { id: b; target: sostenido; signalName: "triggered" }
    TestCase {
        name: "Boton"
        when: windowShown
        function test_un_clic() { mouseClick(suelto); tryCompare(a, "count", 1, 2000); }
        function test_los_demas_se_mantienen() { mouseClick(sostenido); wait(600); compare(b.count, 0); }
    }
}
Q
  if env -u WAYLAND_DISPLAY -u DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software timeout 60 "$QTR" -input "$T/tst_boton.qml" >"$T/qt.log" 2>&1; then
    bien "un clic basta en la presentación; los demás botones siguen pidiendo mantener"
  else
    mal "el botón de un clic no responde"; grep -E -A3 'FAIL|rror' "$T/qt.log" | head -20
  fi
else
  echo "  --  falta qmltestrunner: se salta"
fi

((fallos == 0)) && echo "Todo bien" || { echo "$fallos fallos"; exit 1; }
