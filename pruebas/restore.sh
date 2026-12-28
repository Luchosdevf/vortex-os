#!/usr/bin/env bash
# shellcheck disable=SC2015
# Prueba de Vortexine Restore (bin/vortex-restore, 1.10) en un HOME temporal, con hyprctl, kitty y
# «vortex» falsos: no toca tu configuración ni tu escritorio.
#
#   pruebas/restore.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-restore-prueba.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }

H="$T/home"
mkdir -p "$T/bin" "$H/.config/hypr" "$H/.config/serpantinum" "$H/.config/vortex/onedrive" \
  "$H/.config/vortex/respaldo-20261026-1" "$H/.local/state/serpantinum/widgets/DP-1" "$H/.config/kitty"
printf '#!/bin/sh\necho "hyprctl $*" >>"%s/registro"\n' "$T" >"$T/bin/hyprctl"
# «vortex jugando» (4.0): no hay partida; todo lo demás se anota
printf '#!/bin/sh\n[ "$1" = jugando ] && exit 1\necho "vortex $*" >>"%s/registro"\n' "$T" >"$T/bin/vortex"
chmod +x "$T/bin/"*
echo 'gaps = 7' >"$H/.config/hypr/hyprland.lua"
echo '{"theme": "azul"}' >"$H/.config/serpantinum/settings.json"
echo '{"widgets": 1}' >"$H/.local/state/serpantinum/widgets/DP-1/layout.json"
echo 'font_size 13' >"$H/.config/kitty/kitty.conf"
echo 'hl.bind("SUPER + X")' >"$H/.config/vortex/hypr-mio.lua"
echo 'token = secreto' >"$H/.config/vortex/onedrive/rclone.conf"
echo 'viejo' >"$H/.config/vortex/respaldo-20261026-1/hyprland.lua"
r() { HOME="$H" XDG_DATA_HOME="$H/.local/share" HYPRLAND_INSTANCE_SIGNATURE=prueba PATH="$T/bin:$PATH" \
  bash "$AQUI/bin/vortex-restore" "$@"; }

echo "== crear y lista"
r crear "Todo bien" >/dev/null && bien "crea el primer punto" || mal "crear"
[[ "$(r lista --json | jq length)" == 1 ]] && bien "la lista tiene 1 punto" || mal "lista: $(r lista --json)"
guardados="$(git --git-dir="$H/.local/share/vortex/restore" ls-files)"
grep -q 'hypr/hyprland.lua' <<<"$guardados" && grep -q 'widgets/DP-1/layout.json' <<<"$guardados" &&
  grep -q 'hypr-mio.lua' <<<"$guardados" && bien "guarda Hyprland, widgets y hypr-mio.lua" || mal "guardados: $guardados"
! grep -q 'rclone.conf\|respaldo-' <<<"$guardados" && bien "no guarda claves (OneDrive) ni respaldos viejos" || mal "guardó de más: $guardados"

echo "== auto"
r auto && [[ "$(r lista --json | jq length)" == 1 ]] && bien "sin cambios, «auto» no crea punto" || mal "auto sin cambios"
echo 'gaps = 0  # se rompió' >"$H/.config/hypr/hyprland.lua"
echo 'bind = roto' >"$H/.config/hypr/nuevo.lua"
echo '{"theme": "rojo"}' >"$H/.config/serpantinum/settings.json"
r auto
[[ "$(r lista --json | jq -r '.[0].partes | join(",")')" == "hyprland,tema" ]] && bien "con cambios, punto con sus partes (hyprland, tema)" || mal "partes: $(r lista --json | jq -c '.[0]')"
[[ "$(r lista --json | jq -r '.[0].tipo')" == auto ]] && bien "marcado como automático" || mal "tipo"

echo "== volver solo una parte"
: >"$T/registro"
r volver 2 hyprland >/dev/null
[[ "$(cat "$H/.config/hypr/hyprland.lua")" == 'gaps = 7' ]] && bien "Hyprland volvió al punto «Todo bien»" || mal "hyprland.lua: $(cat "$H/.config/hypr/hyprland.lua")"
[[ ! -e "$H/.config/hypr/nuevo.lua" ]] && bien "quita el archivo que se agregó después" || mal "nuevo.lua sigue"
[[ "$(cat "$H/.config/serpantinum/settings.json")" == '{"theme": "rojo"}' ]] && bien "el tema (otra parte) no se tocó" || mal "settings.json cambió"
grep -q 'hyprctl reload' "$T/registro" && bien "recarga Hyprland" || mal "registro: $(cat "$T/registro")"
! grep -q 'reiniciar-shell' "$T/registro" && bien "no reinicia el shell si no hacía falta" || mal "reinició el shell"
[[ "$(r lista --json | jq -r '.[0].tipo')" == volver ]] && r lista --json | jq -e 'any(.[]; .tipo == "antes")' >/dev/null &&
  bien "queda el punto «Antes de volver» (se puede deshacer)" || mal "puntos: $(r lista --json | jq -c '[.[].tipo]')"

echo "== deshacer y volver todo"
antes="$(r lista --json | jq -r 'map(.tipo) | index("antes") + 1')"
r volver "$antes" hyprland >/dev/null
[[ "$(cat "$H/.config/hypr/hyprland.lua")" == 'gaps = 0  # se rompió' && -f "$H/.config/hypr/nuevo.lua" ]] &&
  bien "volver a «Antes de volver» lo deshace" || mal "no se deshizo"
: >"$T/registro"
primero="$(r lista --json | jq length)"
r volver "$primero" >/dev/null
[[ "$(cat "$H/.config/hypr/hyprland.lua")" == 'gaps = 7' && "$(cat "$H/.config/serpantinum/settings.json")" == '{"theme": "azul"}' ]] &&
  bien "sin partes, vuelve todo" || mal "no volvió todo"
grep -q 'reiniciar-shell' "$T/registro" && bien "y reinicia el shell (tema y widgets)" || mal "no reinició el shell"
[[ -f "$H/.config/vortex/onedrive/rclone.conf" && -d "$H/.config/vortex/respaldo-20261026-1" ]] &&
  bien "las claves y los respaldos siguen ahí" || mal "borró lo que no debía"

echo "== errores"
r volver 999 2>/dev/null && mal "aceptó un punto que no existe" || bien "un punto que no existe da error"
r volver 1 inventada 2>/dev/null && mal "aceptó una parte inventada" || bien "una parte inventada da error"

echo "== emergencia"
r auto inicio && r auto inicio
echo 'roto' >"$H/.config/hypr/hyprland.lua"
salida="$(printf '\n' | r emergencia 2>&1)"
grep -q 'Sugerido: 2' <<<"$salida" && bien "sugiere el inicio de sesión anterior" || mal "salida: $salida"
[[ "$(cat "$H/.config/hypr/hyprland.lua")" == 'gaps = 7' ]] && bien "con Enter vuelve a ese punto" || mal "hyprland.lua: $(cat "$H/.config/hypr/hyprland.lua")"
printf 'q\n' | r emergencia >/dev/null 2>&1 && bien "con q sale sin tocar nada" || mal "q"

echo "== un apagón mientras se guardaba"
D="$H/.local/share/vortex/restore"
objeto() { printf '%s/objects/%s/%s' "$D" "${1:0:2}" "${1:2}"; }
antes="$(r lista --json | jq length)"
ultimo="$(git --git-dir="$D" rev-parse HEAD)"
chmod u+w "$(objeto "$ultimo")" && : >"$(objeto "$ultimo")"
echo 'gaps = 9' >"$H/.config/hypr/hyprland.lua"
salida="$(r crear "Después del apagón" 2>&1)"
grep -q 'recuperé hasta' <<<"$salida" && grep -q 'guardado' <<<"$salida" && bien "con el último punto vacío, regresa al anterior y guarda" || mal "salida: $salida"
[[ "$(r lista --json | jq length)" == "$antes" ]] && bien "los puntos de antes siguen (uno perdido, uno nuevo)" || mal "había $antes, hay $(r lista --json | jq length)"
[[ -z "$(r lista 2>&1 >/dev/null)" ]] && bien "ya sano, no vuelve a avisar" || mal "sigue avisando"
: >"$D/$(git --git-dir="$D" symbolic-ref HEAD)"
r crear "Sin rama" >/dev/null 2>&1 && [[ "$(r lista --json | jq length)" == $((antes + 1)) ]] && bien "con la rama vacía también" || mal "rama vacía"
find "$D/objects" -type f -exec chmod u+w {} + -exec truncate -s 0 {} +
salida="$(r crear "Desde cero" 2>&1)"
[[ "$(r lista --json | jq length)" == 1 ]] && ls -d "$D".danado-* >/dev/null 2>&1 && bien "si no queda nada sano, lo aparta y empieza de nuevo" || mal "salida: $salida"

echo "== volver con el disco lleno"
r crear "Antes de llenar" >/dev/null
echo 'gaps = 1' >"$H/.config/hypr/hyprland.lua"
printf '#!/bin/sh\ncase " $* " in *" checkout "*) echo "error: No space left on device" >&2; exit 1 ;; esac\nexec %s "$@"\n' "$(command -v git)" >"$T/bin/git"
chmod +x "$T/bin/git"
rc=0
salida="$(r volver 2 hyprland 2>&1)" || rc=$?
rm "$T/bin/git"
((rc != 0)) && ! grep -q '^Listo' <<<"$salida" && bien "si no pudo escribir, no dice «Listo»" || mal "dijo que volvió (rc=$rc): $salida"

echo "== desde otra carpeta"
mkdir -p "$H/Documentos"
echo 'gaps = 3' >"$H/.config/hypr/hyprland.lua"
(cd "$H/Documentos" && r crear "Desde Documentos" >/dev/null)
echo 'gaps = 4' >"$H/.config/hypr/hyprland.lua"
(cd "$H/Documentos" && r volver 1 hyprland >/dev/null 2>&1)
[[ "$(cat "$H/.config/hypr/hyprland.lua")" == 'gaps = 3' ]] && bien "crear y volver sirven desde cualquier carpeta" || mal "desde Documentos quedó: $(cat "$H/.config/hypr/hyprland.lua")"

# Disco lleno al guardar lo de ahora: «volver» no puede pisarlo (se perdía y decía «Listo»). En una casa nueva,
# para que lo único que no quepa sea tu archivo.
H="$T/casa-llena"; mkdir -p "$H/.config/hypr"
echo 'gaps = 1' >"$H/.config/hypr/hyprland.lua"
r crear "antes" >/dev/null
{ echo '# mi trabajo de hoy'; head -c 3000 /dev/urandom | base64; } >"$H/.config/hypr/hyprland.lua"
cp "$H/.config/hypr/hyprland.lua" "$T/mio"
if (trap '' XFSZ; ulimit -f 1; r volver 1 hyprland >"$T/lleno" 2>&1); then mal "con el disco lleno «volver» dijo que sí"; fi
cmp -s "$H/.config/hypr/hyprland.lua" "$T/mio" && grep -q 'no cambié nada' "$T/lleno" &&
  bien "con el disco lleno no se pisa lo que no se pudo guardar" || mal "se perdió lo de ahora: $(head -c 200 "$T/lleno")"

# Una carpeta de configuración que es un enlace (stow, dotfiles): git no la sigue y «volver» se negaba del todo.
echo "== con una carpeta enlazada"
H="$T/casa-enlace"; mkdir -p "$H/.config/hypr" "$H/mis-dotfiles/gtk"
echo 'gaps = 1' >"$H/.config/hypr/hyprland.lua"; echo 'mio' >"$H/mis-dotfiles/gtk/settings.ini"
ln -s "$H/mis-dotfiles/gtk" "$H/.config/gtk-3.0"
salida="$(r crear "con enlace" 2>&1)"
grep -q 'no pude' <<<"$salida" && mal "se queja al guardar: $salida" || bien "guarda sin quejarse"
echo 'gaps = 2' >"$H/.config/hypr/hyprland.lua"
r volver 1 >"$T/enlace" 2>&1 && [[ "$(cat "$H/.config/hypr/hyprland.lua")" == 'gaps = 1' ]] &&
  bien "«volver» regresa lo demás" || mal "no volvió: $(cat "$T/enlace")"
[[ -L "$H/.config/gtk-3.0" && "$(cat "$H/mis-dotfiles/gtk/settings.ini")" == mio ]] &&
  bien "y lo enlazado queda como estaba" || mal "tocó lo enlazado"

echo
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS fallos"; exit 1; }
