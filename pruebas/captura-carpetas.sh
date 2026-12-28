#!/usr/bin/env bash
# screenshot.sh (el panel de capturas del shell) sin XDG_PICTURES_DIR: guarda en la carpeta de
# imágenes del idioma («Imágenes»), no crea un «Pictures» aparte.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
t="$(mktemp -d)"
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/run" "$t/casa de Ñandú"
casa="$t/casa de Ñandú"
printf '#!/bin/sh\nfor a; do d="$a"; done\necho png >"$d"\n' >"$t/bin/grim"
printf '#!/bin/sh\ncat >/dev/null\n' >"$t/bin/wl-copy"
printf '#!/bin/sh\ncase "$1" in PICTURES) echo "$HOME/Imágenes";; VIDEOS) echo "$HOME/Vídeos";; esac\n' >"$t/bin/xdg-user-dir"
printf '#!/bin/sh\nexit 0\n' >"$t/bin/quickshell"
printf '#!/bin/sh\nexit 0\n' >"$t/bin/serpantinum-core"
chmod +x "$t"/bin/*
falla() { echo "captura-carpetas: $1" >&2; exit 1; }
correr() {
  env -u XDG_PICTURES_DIR -u XDG_VIDEOS_DIR PATH="$t/bin:$PATH" HOME="$casa" XDG_RUNTIME_DIR="$t/run" \
    bash "$raiz/shell/src/scripts/screenshot.sh" --full --monitor X 2>&1 | cat >/dev/null   # el cat espera al aviso de fondo
}
correr
ls "$casa/Imágenes/Screenshots"/Screenshot_*.png >/dev/null 2>&1 || falla "no quedó en Imágenes/Screenshots"
[[ ! -e "$casa/Pictures" && ! -e "$casa/Videos" ]] || falla "creó carpetas en inglés"
# Sin carpeta definida (xdg-user-dir contesta la casa) no ensucia la casa.
printf '#!/bin/sh\necho "$HOME"\n' >"$t/bin/xdg-user-dir"
rm -rf "$casa"; mkdir -p "$casa"
correr
[[ -d "$casa/Pictures/Screenshots" && ! -e "$casa/Screenshots" ]] || falla "sin carpeta definida, no usó Pictures"
# El panel ofrece también la carpeta donde quedaron las de antes (~/Pictures/Screenshots), sin repetirla.
buscar="$(sed -n 's/^ *"\(for d in .*\)",$/\1/p' "$raiz/shell/src/quickshell/guide/screenshot/ScreenshotTab.qml")"
buscar="${buscar//\\\"/\"}"
buscar="${buscar//\\\\/\\}"
mkdir -p "$casa/Imágenes" "$casa/Pictures/Screenshots"
printf '#!/bin/sh\necho "$HOME/Otra"\n' >"$t/bin/xdg-user-dir"
lista() { PATH="$t/bin:$PATH" HOME="$casa" bash -c "$buscar" "$1"; }
grep -qxF "$casa/Pictures/Screenshots" <<<"$(lista "$casa/Imágenes")" || falla "el panel no ofrece la carpeta de las capturas de antes"
[[ "$(lista "$casa/Pictures" | grep -cxF "$casa/Pictures/Screenshots")" == 1 ]] || falla "la carpeta sale repetida"
# Si grim falla no dice que la copió; con el disco lleno avisa en tu idioma (antes, siempre en español).
printf '#!/bin/sh\necho "$@" >>"%s/avisos"\n' "$t" >"$t/bin/notify-send"
printf '#!/bin/sh\nexit 1\n' >"$t/bin/grim"
chmod +x "$t/bin/notify-send"
export LC_ALL=de_DE.UTF-8
dicho() { jq -r ".sistema.$1" "$raiz/shell/src/assets/languages/de.json"; }
correr || true
grep -qF "$(dicho captura_no)" "$t/avisos" || falla "con grim roto no dijo que no se pudo: $(cat "$t/avisos")"
! grep -qF "$(dicho captura_sin)" "$t/avisos" || falla "con grim roto dijo que la copió"
: >"$t/avisos"
printf '#!/bin/sh\nfor a; do d="$a"; done\necho png >"$d"\n' >"$t/bin/grim"
printf '#!/bin/sh\nexit 1\n' >"$t/bin/cp"
chmod +x "$t/bin/cp"
correr || true
grep -qF "$(dicho captura_sin)" "$t/avisos" || falla "con el disco lleno no avisó en alemán: $(cat "$t/avisos")"
echo "captura-carpetas: bien"
