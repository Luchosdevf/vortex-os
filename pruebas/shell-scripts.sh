#!/usr/bin/env bash
# shellcheck disable=SC2015
# Pruebas de scripts del shell con programas falsos y HOME temporal:
#   - screenshot.sh no mata un proceso ajeno por un rec_pid viejo, ni corta al grabador mientras cierra el video;
#   - i18n.sh: un «&» en un nombre de carpeta sale tal cual;
#   - location_manual.sh: unas coordenadas mal escritas no borran tus ajustes.
#
#   pruebas/shell-scripts.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$AQUI/shell/src/scripts"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-scripts.XXXXXX")"
# location_manual deja weather.sh corriendo aparte: se le da un momento antes de borrar
trap 'kill $(jobs -p) 2>/dev/null; sleep 2; rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }

mkdir -p "$T/bin" "$T/home" "$T/run"
for f in grim wl-copy quickshell serpantinum-core xdg-user-dir hyprctl curl pactl; do
  printf '#!/bin/sh\nexit 0\n' >"$T/bin/$f"
done
chmod +x "$T/bin/"*
export HOME="$T/home" XDG_RUNTIME_DIR="$T/run" PATH="$T/bin:$PATH" SERPANTINUM_DIR="$AQUI/shell/src"
unset MAIN_QML XDG_PICTURES_DIR XDG_VIDEOS_DIR
REC="$T/home/.cache/serpantinum/recording"
vivo() { kill -0 "$1" 2>/dev/null && [[ "$(cut -d' ' -f3 "/proc/$1/stat" 2>/dev/null)" != Z ]]; }

echo "== grabación"
mkdir -p "$REC"
sleep 30 &
ajeno=$!
echo "$ajeno" >"$REC/rec_pid"
bash "$S/screenshot.sh" --full >/dev/null 2>&1
vivo "$ajeno" && bien "un rec_pid viejo no mata otro programa con ese número" || mal "mató un proceso ajeno"
[[ ! -e "$REC/rec_pid" ]] && bien "y el pid viejo se olvida" || mal "rec_pid sigue ahí"

# Un grabador que tarda 5 s en cerrar el archivo (disco lento, grabación larga)
cat >"$T/bin/wf-recorder" <<EOS
#!/usr/bin/env bash
trap 'sleep 5; echo entero >"$T/video.mp4"; exit 0' INT
: >"$T/listo"
while :; do sleep 0.1; done
EOS
chmod +x "$T/bin/wf-recorder"
# setsid: un proceso de fondo de bash ignora SIGINT y el falso no podría atraparlo
python3 -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execv(sys.argv[1], sys.argv[1:])' "$T/bin/wf-recorder" &
grabador=$!
for ((i = 0; i < 50; i++)); do [[ -e "$T/listo" ]] && break; sleep 0.1; done
echo "$grabador" >"$REC/rec_pid"
echo "$T/video.mp4" >"$REC/final_file"
bash "$S/screenshot.sh" --full >/dev/null 2>&1
[[ "$(cat "$T/video.mp4" 2>/dev/null)" == entero ]] && bien "espera a que el grabador cierre el video" || mal "lo mató antes de terminar el video"

echo "== textos"
s="$(bash -c "source '$S/i18n.sh'; t screenshot.notifications.recording_saved_body 'file=a & b.mp4' 'folder=/x/Fotos & Videos'" 2>/dev/null)"
[[ "$s" == *"a & b.mp4"* && "$s" == *"Fotos & Videos"* ]] && bien "un «&» sale tal cual" || mal "$s"

echo "== ubicación a mano"
C="$T/home/.config/serpantinum/settings.json"
mkdir -p "${C%/*}"
echo '{"general":{"language":"es"}}' >"$C"
bash "$S/location_manual.sh" "19,43" "-99,13" >/dev/null 2>&1
rc=$?
[[ "$(jq -r '.general.language?' "$C")" == es ]] && bien "con coma decimal no borra tus ajustes" || mal "quedó: $(cat "$C")"
[[ $rc != 0 ]] && bien "y sale con error" || mal "rc=0"
bash "$S/location_manual.sh" 19.43 -99.13 >/dev/null 2>&1
[[ "$(jq -r '.general.location.latitude' "$C")" == 19.43 ]] && bien "bien escritas se guardan" || mal "no guardó: $(cat "$C")"

echo "== dependencias del paquete"
deps="$(bash -c 'startdir=$1; source "$1/PKGBUILD"; printf "%s\n" "${depends[@]}"' _ "$AQUI/packaging/vortex-shell")"
if grep -rq '\*\.webp' "$AQUI/shell/src/quickshell"; then
  grep -qx qt6-imageformats <<<"$deps" && bien "ofrece fondos .webp y pide el lector de Qt" || mal "ofrece .webp sin qt6-imageformats: el fondo no carga"
fi

echo
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS fallos"; exit 1; }
