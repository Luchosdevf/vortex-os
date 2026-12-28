#!/usr/bin/env bash
# Los paneles de la gratis con archivos dañados: una cuenta regresiva a medias y un clima con días
# vacíos no deben dar TypeError, y lo que sí se entiende se conserva. Necesita sway y quickshell.
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
for p in sway swaymsg quickshell dbus-run-session; do
    command -v "$p" >/dev/null || { echo "SE SALTA (no hay $p)"; exit 0; }
done
T=$(mktemp -d /tmp/paneles-raros.XXXXXX)
trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T"/{bin,rt,home/.config/serpantinum,home/.local/state/serpantinum/cuentas,home/.cache/serpantinum/weather}
chmod 700 "$T/rt"
S="$T/home/.local/state/serpantinum"
touch "$S/first_launch.done"
BUENA='{"id":"1","nombre":"Viaje","fecha":"2099-01-01"}'
echo "[null,$BUENA,{\"nombre\":7},{}]" >"$S/cuentas/lista.json"
echo '{"forecast":[null,{}],"current":{"temp":"x"}}' >"$T/home/.cache/serpantinum/weather/weather.json"
for c in curl nmcli hyprctl systemctl pkexec sudo pacman flatpak xdg-open bluetoothctl brightnessctl; do
    printf '#!/bin/sh\nexit 1\n' >"$T/bin/$c"
    chmod +x "$T/bin/$c"
done
cat >"$T/dentro.sh" <<'DENTRO'
quickshell -p "$Q" >"$T/qs.log" 2>&1 &
pid=$!
sleep 7
quickshell -p "$Q" ipc call main handleCommand open calendar "" >/dev/null 2>&1
sleep 4
kill $pid
swaymsg exit
DENTRO
printf 'exec bash %s/dentro.sh\n' "$T" >"$T/sway.conf"
env -u WAYLAND_DISPLAY -u DISPLAY T="$T" Q="$AQUI/shell/src/quickshell/Shell.qml" SERPANTINUM_DIR="$AQUI/shell/src" \
    HOME="$T/home" XDG_RUNTIME_DIR="$T/rt" PATH="$T/bin:$PATH" \
    WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
    timeout 60 dbus-run-session sway -c "$T/sway.conf" >"$T/sway.log" 2>&1
grep -q 'Configuration Loaded' "$T/qs.log" || { echo "MAL: el shell no arrancó"; tail -5 "$T/qs.log"; exit 1; }
mal=0
grep -E '(CalendarPopup|Cuentas)\.qml.*TypeError' "$T/qs.log" | sed 's/^/MAL: /' | head -5
grep -qE '(CalendarPopup|Cuentas)\.qml.*TypeError' "$T/qs.log" && mal=1
[[ -f "$S/cuentas/lista.json.danado" ]] || { echo "MAL: no quedó copia de la lista dañada"; mal=1; }
[[ $mal == 0 ]] && echo "Todo bien"
exit $mal
