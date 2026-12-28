#!/usr/bin/env bash
# shellcheck disable=SC2015
# Prueba: subcomandos de «vortex» que terminaban en error sin decir nada (o sin hacer su trabajo).
# HOME temporal y programas falsos; no toca tu sistema.
#
#   pruebas/comandos-errores.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-comandos.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
mkdir -p "$T/home/.local/bin" "$T/bin" "$T/dir/bin"
printf '#!/bin/sh\necho "mcp $*"\n' >"$T/dir/bin/vortex-mcp"
printf '#!/bin/sh\nexit 1\n' >"$T/bin/claude"   # «mcp remove» falla si no estaba registrado
chmod +x "$T/dir/bin/vortex-mcp" "$T/bin/claude"
cp "$AQUI/bin/vortex" "$T/dir/bin/vortex"   # así usa el vortex-mcp falso de al lado
v() { salida="$(env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" bash "$T/dir/bin/vortex" "$@" 2>&1)"; rc=$?; }

v claude navegador
[[ $rc == 0 && "$salida" == "mcp navegador abrir" ]] && bien "«claude navegador» sin más abre el navegador" || mal "claude navegador: rc=$rc «$salida»"
v claude navegador brave https://example.invalid
[[ "$salida" == "mcp navegador abrir brave https://example.invalid" ]] && bien "con navegador y dirección, igual que antes" || mal "rc=$rc «$salida»"
v claude desactivar
[[ $rc == 0 && "$salida" == *"Claude desactivado"* ]] && bien "«claude desactivar» termina aunque el servidor ya no estuviera registrado" || mal "claude desactivar: rc=$rc «$salida»"
v fondo
[[ $rc != 0 && "$salida" == *"no hay fondos en"* ]] && bien "«fondo» sin carpeta de fondos lo dice" || mal "fondo: rc=$rc «$salida»"
printf '#!/bin/sh\necho "EFI variables are not supported" >&2\nexit 2\n' >"$T/bin/efibootmgr"; cp "$T/bin/claude" "$T/bin/bootctl"; chmod +x "$T/bin/efibootmgr" "$T/bin/bootctl"
v windows
[[ $rc != 0 && "$salida" == *"no encontré Windows"* ]] && bien "«windows» en una PC con BIOS lo dice" || mal "windows: rc=$rc «$salida»"
# Sin Java instalado (PATH solo con lo necesario).
mkdir -p "$T/poco"
for p in bash env dirname readlink head awk cat grep sed jq; do ln -s "$(command -v $p)" "$T/poco/$p" 2>/dev/null; done
salida="$(env -i PATH="$T/poco" HOME="$T/home" bash "$T/dir/bin/vortex" java 2>&1)"; rc=$?
[[ $rc == 0 && "$salida" == *"Java: no está instalado"* && "$salida" != *"not found"* ]] && bien "«java» sin Java lo dice en español" || mal "java: rc=$rc «$salida»"
if [[ ! -e /usr/lib/vortex/vortex-gestor-rs ]]; then
  v reabrir
  [[ $rc != 0 && "$salida" == *"vortex actualizar"* && "$salida" != *"No such file"* ]] && bien "«reabrir» sin el gestor dice qué hacer" || mal "reabrir: rc=$rc «$salida»"
fi
for c in snapshot "dns estado" "conteo estado" "swap estado" firmware wifi-qr; do
  # shellcheck disable=SC2086
  v $c
  [[ $rc != 0 && "$salida" == *"vortex actualizar"* && "$salida" != *"not found"* ]] && bien "«$c» sin vortex-utiles dice qué hacer" || mal "$c: rc=$rc «$salida»"
done

echo
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS fallos"; exit 1; }
