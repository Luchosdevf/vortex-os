#!/usr/bin/env bash
# Vortex Web con el disco lleno (/dev/full): cambiar un ajuste avisa que no se pudo guardar. Abre el navegador de
# verdad en un sway sin pantalla y escucha el bus. Necesita sway, dbus y el binario (VORTEX_WEB=/ruta/vortex-web).
set -uo pipefail
BIN="${VORTEX_WEB:-/usr/lib/vortex/vortex-web}"
for c in sway swaymsg dbus-run-session dbus-monitor gdbus; do command -v "$c" >/dev/null || { echo "SE SALTA: falta $c"; exit 0; }; done
[[ -x "$BIN" ]] || { echo "SE SALTA: no está $BIN (compila vortex-web-gtk y pásalo en VORTEX_WEB)"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-web-sg.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/casa" "$T/run"
chmod 700 "$T/run"
cat >"$T/dentro.sh" <<'EOS'
dbus-monitor --session >"$T/bus" 2>&1 &
m=$!
export VORTEX_WEB_DATOS="$T/datos"
"$BIN" >"$T/web.log" 2>&1 &
w=$!
for ((i = 0; i < 100; i++)); do
  gdbus call --session --dest org.vortexine.Web --object-path /org/vortexine/Web \
    --method org.gtk.Actions.List 2>/dev/null | grep -q bloquear && break
  sleep 0.2
done
sleep 2
mkdir -p "$T/datos"
ln -sf /dev/full "$T/datos/ajustes.tmp"
gdbus call --session --dest org.vortexine.Web --object-path /org/vortexine/Web \
  --method org.gtk.Actions.Activate bloquear '[]' '{}' >"$T/gdbus" 2>&1
sleep 3
kill $w $m 2>/dev/null
swaymsg exit >/dev/null
EOS
printf 'exec bash %s/dentro.sh\n' "$T" >"$T/sway.conf"
env -u DISPLAY -u WAYLAND_DISPLAY HOME="$T/casa" XDG_CONFIG_HOME="$T/casa/.config" XDG_DATA_HOME="$T/casa/.local/share" \
  XDG_CACHE_HOME="$T/casa/.cache" XDG_STATE_HOME="$T/casa/.local/state" XDG_RUNTIME_DIR="$T/run" LANG=es_MX.UTF-8 \
  WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
  WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1 T="$T" BIN="$BIN" \
  timeout 60 dbus-run-session -- sway -c "$T/sway.conf" >/dev/null 2>&1
if grep -q 'No pude guardar tus ajustes: el disco está lleno' "$T/bus"; then
  echo "Todo bien"
else
  echo "MAL: no avisó ($(cat "$T/gdbus" 2>/dev/null))"; exit 1
fi
