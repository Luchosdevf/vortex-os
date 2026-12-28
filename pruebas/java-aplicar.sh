#!/usr/bin/env bash
# shellcheck disable=SC2015
# Prueba: «vortex java aplicar» no dice «listo» si no pudo guardar. HOME temporal; no toca tus launchers.
#
#   pruebas/java-aplicar.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-java.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
P="$T/.minecraft/launcher_profiles.json"
mkdir -p "$T/.minecraft"
echo '{"profiles":{"a":{"name":"a"}}}' >"$P"

aplicar() { salida="$(HOME="$T" XDG_CONFIG_HOME="$T/.config" VORTEX_JAVA_XMX=4 bash "$AQUI/bin/vortex" java aplicar 2>&1)"; rc=$?; }

aplicar
[[ $rc == 0 && "$salida" == *"Launcher oficial: listo"* ]] && grep -q -- '-Xmx4G' "$P" && bien "guarda y dice listo" || mal "rc=$rc: $salida"
aplicar
[[ "$(cat "$P.antes-de-vortex")" == '{"profiles":{"a":{"name":"a"}}}' ]] &&
  bien "repetirlo no pisa el respaldo de lo que tenías" || mal "el respaldo quedó: $(cat "$P.antes-de-vortex")"

# No se puede escribir el archivo nuevo (como con el disco lleno)
mkdir "$P.tmp"
antes="$(cat "$P")"
aplicar
[[ "$salida" != *"Launcher oficial: listo"* ]] && bien "si no pudo guardar, no dice listo" || mal "dijo listo sin guardar"
[[ $rc != 0 && "$salida" == *"no pude guardar"* ]] && bien "lo avisa y sale con error" || mal "rc=$rc: $salida"
[[ "$(cat "$P")" == "$antes" ]] && bien "tus perfiles quedan como estaban" || mal "cambió el archivo"

# TLauncher y Prism: con el disco lleno no quedan a medias (una línea cortada rompe el lanzador)
rm -rf "$T/.minecraft"
L="$T/.tlauncher/tlauncher-2.0.properties"
M="$T/.local/share/PrismLauncher/prismlauncher.cfg"
mkdir -p "${L%/*}" "${M%/*}"
# Justo por debajo de 1 KB: el archivo de antes cabe, el nuevo ya no.
printf '#%0960d\nminecraft.gamedir=/x' 0 >"$L"     # sin salto de línea al final
printf '[General]\n#%0940d\nMinMemAlloc=8192\n' 0 >"$M"
cp "$L" "$T/l.antes"; cp "$M" "$T/m.antes"
echo "respaldo viejo" >"$L.antes-de-vortex"
salida="$(trap '' XFSZ; ulimit -f 1; HOME="$T" XDG_CONFIG_HOME="$T/.config" VORTEX_JAVA_XMX=4 bash "$AQUI/bin/vortex" java aplicar 2>&1)"; rc=$?
cmp -s "$L" "$T/l.antes" && bien "disco lleno: TLauncher queda como estaba" || mal "TLauncher a medias"
cmp -s "$M" "$T/m.antes" && bien "disco lleno: Prism queda como estaba" || mal "Prism a medias"
[[ $rc != 0 && "$salida" != *"listo"* && "$salida" == *"TLauncher: no pude"* && "$salida" == *"Prism Launcher: no pude"* ]] &&
  bien "avisa de los dos y sale con error" || mal "rc=$rc: $salida"

aplicar
[[ $rc == 0 ]] && grep -qx 'minecraft.gamedir=/x' "$L" && grep -q '^minecraft.javaargs=-Xmx4G ' "$L" &&
  bien "sin salto de línea final: no pega la línea nueva a la anterior" || mal "rc=$rc: $(tail -c 200 "$L")"
[[ "$(grep -c . "$M")" == 5 ]] && grep -qx 'MaxMemAlloc=4096' "$M" && grep -qx 'MinMemAlloc=512' "$M" && grep -q '^JvmArgs=-XX' "$M" &&
  bien "Prism: memoria y argumentos puestos" || mal "$(tail -n 3 "$M")"
aplicar
[[ "$(grep -c . "$L")" == 3 && "$(grep -c . "$M")" == 5 ]] && bien "repetirlo no duplica líneas" || mal "duplicó"

echo
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS fallos"; exit 1; }
