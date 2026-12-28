#!/usr/bin/env bash
# Actualizar desde la 5.1.9 o la 5.2.0 con ajustes de verdad (como los crea el instalador y luego cambiados en
# Ajustes): «vortex actualizar» no cambia ninguno. Los de antes del rediseño sí pasan a él, una vez.
# Uso: bash pruebas/actualizar-ajustes.sh   (necesita jq; con git usa los archivos de esas versiones)
set -u
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
command -v jq >/dev/null || { echo "OMITIDA: falta jq"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mal=0
mkdir -p "$T/bin"
for c in gsettings gtk-update-icon-cache notify-send systemctl sudo pacman; do printf '#!/bin/sh\nexit 1\n' >"$T/bin/$c"; done
chmod +x "$T/bin/"*
sed '/^case "${1:-ayuda}" in$/,$d' "$AQUI/bin/vortex" | sed "s#^VORTEX_DIR=.*#VORTEX_DIR='$AQUI'#" >"$T/funciones.sh"

de_version() { # commit archivo: el de esa versión; sin git, el de ahora
  git -C "$AQUI" show "$1:$2" 2>/dev/null || cat "$AQUI/$2"
}
corre() { # home «orden»
  env HOME="$1" XDG_CONFIG_HOME="$1/.config" XDG_DATA_HOME="$1/.local/share" XDG_STATE_HOME="$1/.local/state" XDG_CACHE_HOME="$1/.cache" \
    PATH="$T/bin:$PATH" VORTEX_RUST_BIN="$T/bin" bash -c 'source "$1"; set +e; eval "$2"' _ "$T/funciones.sh" "$2" >"$T/salida" 2>&1
}
# Lo que se compara: todo menos la lista de apps con tema, que se añade si no había (no es un cambio tuyo).
foto() { jq -S 'del(.theme.apps)' "$1"; }

for v in 5.1.9:acdfc306 5.2.0:ffe1c058; do
  H=$T/${v%:*}; A=$H/.config/serpantinum/settings.json; mkdir -p "${A%/*}"
  jq -s '(.[0] * .[1]) | .general.language = "es" | .wallpaperDir = "/f" | .display.monitors = {}' \
    <(de_version "${v#*:}" shell/config/serpantinum/settings.json) <(de_version "${v#*:}" config/serpantinum/semilla.json) >"$A"
  # Cambios de la persona en Ajustes.
  jq '.bar.style = "fill" | .bar.position = "bottom" | .theme.activePreset = "Nord" | .theme.colors.base = "#2e3440"
      | .theme.fontFamily = "Fira Code" | .launcher.position = "top" | .dock.apps = [{desktop_id: "kitty"}, {desktop_id: "ski"}]' "$A" >"$A.n" && mv "$A.n" "$A"
  antes=$(foto "$A")
  corre "$H" diseno_mezcla
  if [[ "$(foto "$A")" == "$antes" ]]; then echo "  ok   desde la ${v%:*}: ningún ajuste cambia"
  else echo "  MAL  desde la ${v%:*}:"; diff <(echo "$antes") <(foto "$A") | head; mal=1; fi
done

H=$T/viejo; A=$H/.config/serpantinum/settings.json; mkdir -p "${A%/*}"
echo '{"bar":{"style":"fill"},"theme":{"activePreset":"Nord"},"otra":1}' >"$A"
corre "$H" diseno_mezcla
if [[ "$(jq -r '.bar.style + " " + .theme.activePreset + " \(.otra)"' "$A")" == "modular Obsidian 1" ]]; then echo "  ok   los de antes del rediseño sí pasan a él"
else echo "  MAL  los viejos quedaron: $(jq -c . "$A")"; mal=1; fi
jq '.bar.style = "fill"' "$A" >"$A.n" && mv "$A.n" "$A"
corre "$H" diseno_mezcla
[[ "$(jq -r .bar.style "$A")" == fill ]] && echo "  ok   y solo una vez" || { echo "  MAL  lo volvió a poner"; mal=1; }
H=$T/5.1.9; A=$H/.config/serpantinum/settings.json
corre "$H" 'cmd_diseno mezcla'
[[ "$(jq -r .theme.activePreset "$A")" == Obsidian ]] && echo "  ok   «vortex diseno mezcla» lo pone cuando lo pides" || { echo "  MAL  no lo puso al pedirlo"; cat "$T/salida" | tail -3; mal=1; }

# Los fondos que borraste no vuelven con la primera actualización de una instalación nueva, ni se anuncian como
# nuevos los que ya tienes.
H=$T/fondos; A=$H/.config/serpantinum/settings.json; mkdir -p "${A%/*}" "$H/Pictures/Fondos"
echo '{"theme":{"titleFont":"Unbounded"},"wallpaperDir":"'"$H"'/Pictures/Fondos"}' >"$A"
printf '#!/bin/sh\necho "%s/Pictures"\n' "$H" >"$T/bin/xdg-user-dir"; chmod +x "$T/bin/xdg-user-dir"
for f in vortex-ambar vortex-turquesa vortex-violeta vortex-negro; do echo mio >"$H/Pictures/Fondos/$f.jpg"; done
corre "$H" 'diseno_mezcla; fondos_nuevos'
if [[ ! -e "$H/Pictures/Fondos/vortex-azul.jpg" ]] && ! grep -q 'Fondo nuevo.*vortex-ambar' "$T/salida"; then
  echo "  ok   el fondo que borraste no vuelve y los que tienes no salen como nuevos"
else echo "  MAL  regresó un fondo borrado o anunció uno que ya estaba: $(grep -c 'Fondo nuevo' "$T/salida") avisos"; mal=1; fi

if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
