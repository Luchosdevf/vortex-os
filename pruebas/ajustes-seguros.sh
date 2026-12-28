#!/usr/bin/env bash
# shellcheck disable=SC2015
# Los ajustes nunca quedan vacíos ni a medias, y si no se pudieron guardar se dice. El disco lleno se simula con
# «ulimit -f 1» (ningún archivo pasa de 1 KB y settings.json es más grande), en un HOME temporal. Todo lo que podría tocar procesos, la
# red o el sistema es falso.
#
#   pruebas/ajustes-seguros.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-ajustes-prueba.XXXXXX")"
trap 'rm -rf -- "${T:?}"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }

mkdir -p "$T/bin" "$T/run"
for c in hyprctl Hyprland quickshell serpantinum notify-send systemctl systemd-run pkill pgrep killall sudo pkexec pacman \
  flatpak git make curl vortex-pantallas gsettings setsid gtk-update-icon-cache; do
  printf '#!/bin/sh\nexit 1\n' >"$T/bin/$c"
done
chmod +x "$T/bin/"*
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_STATE_HOME="$T/home/.local/state" XDG_DATA_HOME="$T/home/.local/share" \
  XDG_CACHE_HOME="$T/home/.cache" XDG_RUNTIME_DIR="$T/run" PATH="$T/bin:$PATH" VORTEX_RUST_BIN="$T/bin"
unset HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS QS_SETTINGS
A="$XDG_CONFIG_HOME/serpantinum/settings.json" CONF="$XDG_CONFIG_HOME/vortex"
ORIGINAL='{"otra": 1, "general": {"language": "es"}, "dock": {"enabled": false}, "theme": {"apps": []}, "relleno": "'"$(printf 'x%.0s' {1..1500})"'"}'
nuevo() {
  rm -rf -- "${T:?}/home"
  mkdir -p "${A%/*}" "$CONF"
  printf '%s\n' "$ORIGINAL" >"$A"
}
vortex() { VORTEX_SHELL_QML="$T/Shell.qml" bash "$AQUI/bin/vortex" "$@" >"$T/salida" 2>&1; }
# lleno COMANDO…: con el disco lleno (la salida va a un tubo, que no cuenta).
lleno() {
  bash -c 'trap "" XFSZ; ulimit -f 1; "$@" 2>&1' _ "$@" | cat >"$T/salida"
  return "${PIPESTATUS[0]}"
}
lleno_vortex() { lleno env VORTEX_SHELL_QML="$T/Shell.qml" bash "$AQUI/bin/vortex" "$@"; }
intacto() { [[ "$(cat "$A")" == "$ORIGINAL" ]]; }

echo "== con el disco lleno no se pierden los ajustes"
for orden in "rendimiento alto" "daltonismo rojo" "ventanas kde" "diseno mezcla"; do
  nuevo
  # shellcheck disable=SC2086
  lleno_vortex $orden && mal "vortex $orden dijo que sí" || bien "vortex $orden sale con error"
  intacto && bien "y los ajustes siguen enteros" || mal "vortex $orden dejó: $(head -c 80 "$A")"
done
[[ ! -e "$CONF/dock-mosaico.json" ]] && bien "sin un respaldo del dock vacío" || mal "quedó un respaldo del dock"

echo "== vortex diseno anterior"
nuevo
echo '{"bar": null, "theme": null, "dock": null, "launcher": null}' >"$CONF/ajustes-antes-mezcla.json"
mkdir -p "$CONF/antes-mezcla" && : >"$CONF/antes-mezcla/icon-theme"
lleno_vortex diseno anterior && mal "dijo que sí con el disco lleno" || bien "disco lleno: sale con error"
intacto && [[ -d "$CONF/antes-mezcla" ]] && bien "y conserva los ajustes y el respaldo de las apps" || mal "perdió algo"
echo 'roto' >"$A"
vortex diseno anterior && mal "con settings.json roto dijo que sí" || bien "con settings.json roto: sale con error"
nuevo
echo 'roto' >"$A"
vortex diseno mezcla && mal "mezcla con settings.json roto dijo que sí" || bien "mezcla con settings.json roto: sale con error"

echo "== set_setting"
pon() { bash -c 'source "$1"; set_setting "$2" "$3"' _ "$AQUI/shell/src/scripts/config.sh" "$@" >"$T/salida" 2>&1; }
nuevo
pon apagado false && pon nada null && pon texto "hola mundo" && pon lista '[1,2]'
[[ "$(jq -c '[.apagado, .nada, .texto, .lista, .otra]' "$A")" == '[false,null,"hola mundo",[1,2],1]' ]] &&
  bien "false y null se guardan como tales, no como texto" || mal "quedó: $(jq -c . "$A")"
nuevo
lleno bash -c 'source "$1"; set_setting otra 2' _ "$AQUI/shell/src/scripts/config.sh" && mal "dijo que sí" || bien "disco lleno: devuelve error"
intacto && bien "y los ajustes siguen enteros" || mal "quedó: $(cat "$A")"
grep -qi "no pude guardar" "$T/salida" && bien "y lo dice" || mal "no dijo nada: $(cat "$T/salida")"

echo "== si settings.json es un enlace, el enlace se queda"
nuevo
mkdir -p "$T/home/dotfiles"
mv "$A" "$T/home/dotfiles/s.json"
ln -s "$T/home/dotfiles/s.json" "$A"
chmod 600 "$A"
vortex rendimiento alto
pon otra 7
[[ -L "$A" && "$(jq -c '[.rendimiento, .otra]' "$T/home/dotfiles/s.json")" == '["alto",7]' && "$(stat -Lc %a "$A")" == 600 ]] &&
  bien "se escribe en su destino, con sus permisos" || mal "enlace: $(ls -l "$A"; cat "$A")"

echo "== voz de Claude"
nuevo
mkdir -p "$HOME/.claude" "$HOME/.local/bin"
SUYOS='{"mio": 1, "relleno": "'"$(printf 'x%.0s' {1..1500})"'"}'
printf '%s\n' "$SUYOS" >"$HOME/.claude/settings.json"
printf '#!/bin/sh\nexit 0\n' >"$HOME/.local/bin/claude"
chmod +x "$HOME/.local/bin/claude"
voz='VORTEX_DRY_RUN=0; tiene() { command -v "$1" >/dev/null; }; run() { "$@"; }; bien() { echo "$*"; }; aviso() { echo "$*"; }; source "$1"; claude_instalar_usuario'
lleno bash -c "$voz" _ "$AQUI/install/claude.sh"
[[ "$(cat "$HOME/.claude/settings.json")" == "$SUYOS" ]] && bien "disco lleno: sus ajustes de Claude siguen enteros" || mal "quedó: $(cat "$HOME/.claude/settings.json")"
grep -q "Voz activada" "$T/salida" && mal "dijo «Voz activada» sin haber guardado" || bien "y no dice que activó la voz"
bash -c "$voz" _ "$AQUI/install/claude.sh" >"$T/salida" 2>&1
[[ "$(jq -c '[.mio, .language]' "$HOME/.claude/settings.json")" == '[1,"spanish"]' ]] && bien "con espacio: activa la voz" || mal "no activó"

echo
((FALLOS == 0)) && echo "Todo bien" || {
  echo "$FALLOS fallos"
  exit 1
}
