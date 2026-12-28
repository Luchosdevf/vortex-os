#!/usr/bin/env bash
# Las apps que abre el shell no heredan el ajuste de memoria ni lo demás que es solo del shell, y el shell
# sigue con el suyo. Necesita quickshell.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
Q="$AQUI/shell/src/quickshell"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-abrir.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
mkdir -p "$T/run" && chmod 700 "$T/run"
cp "$Q/reusables/Abrir.js" "$T/"
cat >"$T/shell.qml" <<QML
import Quickshell
import Quickshell.Io
import QtQuick
import "Abrir.js" as Abrir
ShellRoot {
    Component.onCompleted: {
        Abrir.entrada(Quickshell, { command: ["sh", "-c", "env >$T/entrada; pwd >$T/carpeta"], workingDirectory: "/tmp" });
        Abrir.orden(Quickshell, ["sh", "-c", "env >$T/orden"]);
        console.warn("shell=" + Quickshell.env("MALLOC_CONF"));
    }
    Timer { running: true; interval: 800; onTriggered: Qt.quit() }
}
QML
env XDG_RUNTIME_DIR="$T/run" QT_QPA_PLATFORM=offscreen MALLOC_CONF=narenas:2 QT_NO_XDG_DESKTOP_PORTAL=1 \
  __NV_DISABLE_EXPLICIT_SYNC=1 VORTEX_SE_QUEDA=1 timeout 20 quickshell -p "$T/shell.qml" >"$T/log" 2>&1
for f in entrada orden; do
  if grep -q '^VORTEX_SE_QUEDA=1' "$T/$f" 2>/dev/null &&
    ! grep -qE '^(MALLOC_CONF|QT_NO_XDG_DESKTOP_PORTAL|__NV_DISABLE_EXPLICIT_SYNC)=' "$T/$f"; then
    echo "  ok  $f: sin lo del shell y con lo demás"
  else
    echo "  MAL $f: $(grep -E '^(MALLOC|QT_NO|__NV|VORTEX_SE)' "$T/$f" 2>/dev/null || cat "$T/log")"; FALLOS=1
  fi
done
grep -q 'shell=narenas:2' "$T/log" && echo "  ok  el shell conserva el suyo" || { echo "  MAL el shell lo perdió"; FALLOS=1; }
if grep -rnE '^[^/]*\.execute\(\)' --include='*.qml' "$Q"; then echo "  MAL queda un entry.execute()"; FALLOS=1; else echo "  ok  nadie usa entry.execute()"; fi
((FALLOS == 0)) && echo "Todo bien" || exit 1
