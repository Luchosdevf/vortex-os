#!/usr/bin/env bash
# settings.json con «theme», «bar», «dock» o «launcher» de un tipo equivocado (editado a mano): el diseño nuevo se
# pone igual, con lo de fábrica en esa parte, y no culpa al disco. Sin Hyprland ni gsettings (una TTY), tampoco falla. Casa de mentira; nada del sistema se toca.
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command -v jq >/dev/null || { echo "SE SALTA: falta jq"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-tema.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/run"
for c in gsettings hyprctl quickshell pgrep pkill notify-send systemctl sudo pacman gtk-update-icon-cache vortex-shell-rs; do
  printf '#!/bin/sh\nexit 1\n' >"$T/bin/$c"; chmod +x "$T/bin/$c"
done
FALLOS=0
probar() { if eval "$2"; then printf '  ok  %s\n' "$1"; else printf '  MAL %s\n' "$1"; FALLOS=$((FALLOS + 1)); fi; }
A="$T/casa/.config/serpantinum/settings.json"
vortex() {
  env -i HOME="$T/casa" PATH="$T/bin:/usr/bin:/bin" LANG=es_MX.UTF-8 XDG_RUNTIME_DIR="$T/run" VORTEX_DIR="$AQUI" \
    VORTEX_RUST_BIN="$T/bin" bash "$AQUI/bin/vortex" "$@" >"$T/salida" 2>&1
}
for caso in '{"theme":"oscuro"}' '{"theme":7,"bar":"abajo","dock":"no","launcher":"arriba"}' \
  '{"theme":[],"dock":{"apps":"kitty"}}'; do
  echo "== $caso"
  rm -rf "$T/casa"; mkdir -p "${A%/*}"
  printf '%s\n' "$caso" >"$A"
  vortex diseno mezcla; rc=$?
  probar "se pone sin error" "((rc == 0))"
  probar "no culpa al disco" "! grep -q 'disco' '$T/salida'"
  probar "queda el tema y la barra del diseño" "jq -e '.theme.activePreset == \"Obsidian\" and .bar.style == \"modular\"' '$A' >/dev/null"
  vortex diseno anterior
  # shellcheck disable=SC2034  # «rc» lo lee probar() con eval
  rc=$?
  probar "y se puede regresar" "((rc == 0))"
done
((FALLOS)) && { echo "$FALLOS fallos"; exit 1; }
echo "Todo bien"
