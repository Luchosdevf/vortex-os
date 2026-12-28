#!/usr/bin/env bash
# shellcheck disable=SC2034
# Cambiar de escritorio o quitarlo a medias (bin/vortex escritorio): si no se pudo, todo queda como estaba.
# hyprctl, dconf, pacman y sudo falsos, HOME temporal. Como root, además, una sesión de Plasma falsa en un
# /usr/share/wayland-sessions propio (unshare): sin root y sin Plasma se salta esa parte.
#
#   pruebas/escritorio-cambio.sh        (tarda ~25 s: espera a una ventana que no se cierra)
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export VORTEX_RUST_BIN="${VORTEX_RUST_BIN:-${CARGO_TARGET_DIR:-$AQUI/rust/target}/debug}"
VE="$VORTEX_RUST_BIN/vortex-escritorio"
[[ -x "$VE" ]] || (cd "$AQUI/rust" && cargo build -q -p vortex-escritorio) || exit 1
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-cambio.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
probar() { if eval "$2"; then bien "$1"; else mal "$1"; fi; }

mkdir -p "$T/bin" "$T/home/.config/vortex" "$T/run" "$T/sesiones"
# Una ventana que no se deja cerrar (tiene algo sin guardar) y otra («calc») que sí se cierra.
cat >"$T/bin/hyprctl" <<'F'
#!/bin/sh
e='{"address":"0x1","mapped":true,"class":"editor","pid":1,"workspace":{"id":1}}'
c='{"address":"0x2","mapped":true,"class":"calc","pid":1,"workspace":{"id":1}}'
case "$*" in
  *"clients -j"*) if [ -e "$HOME/calc-cerrada" ]; then echo "[$e]"; else echo "[$e,$c]"; fi ;;
  *window.close*0x2*) : >"$HOME/calc-cerrada" ;;
  eval*) printf '%s\n' "$*" >>"$HOME/abiertas" ;;
esac
F
# Se quiere quitar KDE y la contraseña (o pacman) falla.
printf '#!/bin/sh\nexit 0\n' >"$T/bin/pacman"
printf '#!/bin/sh\nexit 1\n' >"$T/bin/sudo"
for p in dconf notify-send systemctl loginctl; do printf '#!/bin/sh\nexit 0\n' >"$T/bin/$p"; done
chmod +x "$T/bin/"*
export HOME="$T/home" XDG_RUNTIME_DIR="$T/run" PATH="$T/bin:$PATH" HYPRLAND_INSTANCE_SIGNATURE=prueba
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_SESSION_ID XDG_CURRENT_DESKTOP
ELEGIDO="$HOME/.config/vortex/escritorio"

echo mac >"$ELEGIDO"
"$VE" quitar kde >"$T/quitar.log" 2>&1
probar "si no se quitó KDE, sigue elegido Mac" "[[ \$(cat '$ELEGIDO') == mac ]]"

if [[ $EUID -eq 0 ]] && unshare -m --propagation unchanged true 2>/dev/null; then
  echo vortex >"$ELEGIDO"
  mkdir -p "$HOME/.local/share/applications"
  printf '[Desktop Entry]\nType=Application\nName=Calc\nExec=calc\n' >"$HOME/.local/share/applications/calc.desktop"
  printf '[Desktop Entry]\nName=Plasma\nExec=startplasma-wayland\nDesktopNames=KDE\n' >"$T/sesiones/plasma.desktop"
  unshare -m --propagation unchanged sh -c \
    'mount --bind "$1" /usr/share/wayland-sessions && exec "$2" cambiar mac' sh "$T/sesiones" "$VE" >"$T/cambiar.log" 2>&1
  sale=$?
  probar "con una app sin guardar no se cambia" "[[ $sale -ne 0 ]] && grep -q 'no se cerraron' '$T/cambiar.log'"
  probar "…lo que sí se cerró se vuelve a abrir, y solo eso" \
    "grep -q \"gio launch '.*calc.desktop'\" '$HOME/abiertas' && [[ \$(wc -l <'$HOME/abiertas') == 1 ]]"
  probar "…y el escritorio elegido sigue siendo el de antes" "[[ \$(cat '$ELEGIDO') == vortex ]]"
  probar "…y no queda una apariencia guardada que luego pise tus cambios" \
    "[[ ! -e '$HOME/.config/vortex/apariencia-vortex' ]]"
else
  echo "  --  sin root: se salta el cambio a medias"
fi

((FALLOS == 0)) && echo "Todo bien." || { echo "$FALLOS fallos"; exit 1; }
