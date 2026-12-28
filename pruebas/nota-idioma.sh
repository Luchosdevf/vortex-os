#!/usr/bin/env bash
# La nota rápida de una versión de antes («Quick note.md», cuando el idioma no traducía el nombre) se sigue
# viendo y guardando ahí después de actualizar; y si ya hay una con el nombre traducido, gana esa.
# Necesita sway, quickshell y wtype.
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
for p in sway swaymsg quickshell dbus-run-session wtype; do
    command -v "$p" >/dev/null || { echo "SE SALTA (no hay $p)"; exit 0; }
done
T=$(mktemp -d /tmp/nota-idioma.XXXXXX)
trap 'rm -rf -- "$T"' EXIT
mal=0
for c in curl nmcli hyprctl systemctl pkexec sudo pacman flatpak xdg-open bluetoothctl brightnessctl; do
    mkdir -p "$T/bin"
    printf '#!/bin/sh\nexit 1\n' >"$T/bin/$c"
    chmod +x "$T/bin/$c"
done
cat >"$T/dentro.sh" <<'DENTRO'
quickshell -p "$Q" >"$T/qs.log" 2>&1 &
pid=$!
sleep 7
quickshell -p "$Q" ipc call main handleCommand open notas "" >/dev/null 2>&1
sleep 3
wtype -d 100 "  MAS"
sleep 2
kill $pid
swaymsg exit
DENTRO
correr() { # casa
    H="$T/$1"
    mkdir -p "$H"/{rt,Documents,.config/serpantinum,.local/state/serpantinum}
    chmod 700 "$H/rt"
    touch "$H/.local/state/serpantinum/first_launch.done"
    echo '{"general":{"language":"fr"}}' >"$H/.config/serpantinum/settings.json"
    printf 'exec bash %s/dentro.sh\n' "$T" >"$T/sway.conf"
    env -u WAYLAND_DISPLAY -u DISPLAY T="$T" Q="$AQUI/shell/src/quickshell/Shell.qml" SERPANTINUM_DIR="$AQUI/shell/src" \
        HOME="$H" XDG_RUNTIME_DIR="$H/rt" PATH="$T/bin:$PATH" \
        WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
        timeout 60 dbus-run-session sway -c "$T/sway.conf" >"$T/sway.log" 2>&1
}
mkdir -p "$T/vieja/Documents" "$T/ambas/Documents"
echo "mi nota de antes" >"$T/vieja/Documents/Quick note.md"
correr vieja
if grep -q 'mi nota de antes' "$T/vieja/Documents/Quick note.md" && grep -q AS "$T/vieja/Documents/Quick note.md" &&
    [[ ! -e "$T/vieja/Documents/Note rapide.md" ]]; then echo "  ok  la nota de antes se ve y se guarda"
else echo "  MAL la nota de antes no salió"; ls "$T/vieja/Documents"; mal=1; fi
echo "vieja" >"$T/ambas/Documents/Quick note.md"
echo "nueva" >"$T/ambas/Documents/Note rapide.md"
correr ambas
if grep -q AS "$T/ambas/Documents/Note rapide.md" && [[ "$(cat "$T/ambas/Documents/Quick note.md")" == vieja ]]; then echo "  ok  con las dos, la del idioma"
else echo "  MAL con las dos escribió en otra"; head "$T/ambas/Documents/"*; mal=1; fi
grep -h 'Binding loop.*ruta\|NotasPopup.*Error' "$T/qs.log" && { echo "  MAL errores en el registro"; mal=1; }
[[ $mal == 0 ]] && echo "Todo bien"
exit $mal
