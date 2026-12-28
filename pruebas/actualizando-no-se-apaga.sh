#!/usr/bin/env bash
# Mientras «vortex actualizar» trabaja pide a systemd que no se apague, y los botones de apagar y reiniciar del
# shell lo dicen en vez de saltárselo. Todo con un systemd-inhibit y un systemctl de mentira.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
S="$AQUI/shell/src/scripts/system"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-apagar.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
mkdir -p "$T/bin" "$T/run" "$T/home"
printf '#!/bin/bash\necho "$*" >>"%s/pedido"\nwhile [[ "$1" == --* ]]; do shift; done\n"$@"\nexit\n' "$T" >"$T/bin/systemd-inhibit"
for c in systemctl loginctl notify-send; do printf '#!/usr/bin/env bash\necho "%s $*" >>"%s/llamadas"\n' "$c" "$T" >"$T/bin/$c"; done
chmod +x "$T/bin/"*
export PATH="$T/bin:$PATH" XDG_RUNTIME_DIR="$T/run" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" SERPANTINUM_DIR="$AQUI/shell/src"
eval "$(sed -n '/^inhibir_apagado() {/,/^}/p; /^permitir_apagado() {/,/^}/p' "$AQUI/bin/vortex")"
boton() { rm -f "$T/llamadas"; bash "$S/$1.sh" >/dev/null 2>&1; echo $?; }

# shellcheck disable=SC2034  # la usan las funciones sacadas de bin/vortex
INHIBIDOR=""; inhibir_apagado; sleep 0.5
grep -q -- '--what=shutdown --mode=block' "$T/pedido" && bien "pide que no se apague" || mal "no lo pidió"
for b in poweroff reboot; do
  rc="$(boton "$b")"
  [[ "$rc" == 75 ]] && ! grep -qE '^(systemctl|loginctl) ' "$T/llamadas" && grep -q '^notify-send .*' "$T/llamadas" &&
    bien "$b mientras actualiza: no apaga y lo dice" || mal "$b: rc=$rc $(cat "$T/llamadas" 2>/dev/null)"
done
permitir_apagado; sleep 0.3
rc="$(boton poweroff)"
[[ "$rc" != 75 ]] && bien "al terminar, apagar vuelve a lo de siempre" || mal "sigue sin dejar apagar"
# Una marca vieja (de una actualización que murió) no estorba.
echo 999999 >"$T/run/vortex-actualizando"
rc="$(boton reboot)"
[[ "$rc" != 75 ]] && bien "una marca vieja no estorba" || mal "la marca vieja bloquea"
# Sin permiso de systemd (p. ej. por SSH), actualizar sigue y los botones también.
printf '#!/usr/bin/env bash\nexit 1\n' >"$T/bin/systemd-inhibit"
# shellcheck disable=SC2034  # la usan las funciones sacadas de bin/vortex
INHIBIDOR=""; inhibir_apagado; sleep 0.5
rc="$(boton poweroff)"
[[ "$rc" != 75 ]] && bien "si systemd no lo concede, no estorba" || mal "bloquea sin inhibidor"
permitir_apagado && bien "y soltarlo no da error" || mal "soltar falló"
# El inhibidor no sobrevive al que actualiza, aunque lo maten.
printf '#!/usr/bin/env bash\nwhile [[ "$1" == --* ]]; do shift; done\n"$@"\n' >"$T/bin/systemd-inhibit"
bash -c 'eval "$(sed -n "/^inhibir_apagado() {/,/^}/p" "$1")"; inhibir_apagado; echo "$INHIBIDOR" >"$2"; sleep 30' _ "$AQUI/bin/vortex" "$T/hijo" &
P=$!; sleep 0.7; kill -9 "$P"; wait "$P" 2>/dev/null; sleep 2.5
kill -0 "$(<"$T/hijo")" 2>/dev/null && mal "el inhibidor quedó vivo" || bien "muere con la actualización"
grep -q '^  inhibir_apagado$' "$AQUI/bin/vortex" && bien "actualizar lo llama" || mal "actualizar no lo llama"
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS MAL"; exit 1; }
