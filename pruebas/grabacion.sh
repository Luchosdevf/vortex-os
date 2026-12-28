#!/usr/bin/env bash
# screenshot.sh --record: un grabador que se muere al arrancar avisa del error y no deja la grabación
# «en marcha»; uno que sigue vivo avisa que empezó.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
t="$(mktemp -d)"
trap 'kill "$(cat "$t/pid" 2>/dev/null)" 2>/dev/null || true; rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/run" "$t/casa"
for c in grim wl-copy quickshell pactl xdg-user-dir; do printf '#!/bin/sh\nexit 0\n' >"$t/bin/$c"; done
printf '#!/bin/sh\necho "$@" >>"%s/avisos"\n' "$t" >"$t/bin/serpantinum-core"
chmod +x "$t"/bin/*
falla() { echo "grabacion: $1" >&2; exit 1; }
grabador() { printf '#!/bin/sh\n%s\n' "$1" >"$t/bin/gpu-screen-recorder"; chmod +x "$t/bin/gpu-screen-recorder"; }
correr() {
  : >"$t/avisos"
  env PATH="$t/bin:$PATH" HOME="$t/casa" XDG_RUNTIME_DIR="$t/run" SERPANTINUM_DIR="$raiz/shell/src" \
    bash "$raiz/shell/src/scripts/screenshot.sh" --record --geometry "0,0 10x10" --monitor X >/dev/null 2>&1
}
estado="$t/casa/.cache/serpantinum/recording"

grabador 'exit 1'
correr && falla "dio por buena una grabación que no arrancó"
[[ ! -e "$estado/rec_pid" ]] || falla "quedó «grabando»"
grep -qi "error" "$t/avisos" || falla "no avisó del error: $(cat "$t/avisos")"

grabador "echo \$\$ >'$t/pid'; exec sleep 30"
correr
[[ -s "$estado/rec_pid" ]] || falla "la grabación buena no quedó en marcha"
echo "grabacion: bien"
