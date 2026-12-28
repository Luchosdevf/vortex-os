#!/usr/bin/env bash
# App Installer: cerrar la ventana a media instalación no la corta; termina por detrás, queda en «Instalado» y la
# app sale sola. Abre la ventana de verdad en un sway sin pantalla, con un flatpak falso y lento (no instala nada).
# Necesita sway, wtype, dbus-run-session y el binario (VORTEX_APP_INSTALLER=/ruta/vortex-app-installer-rs).
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="${VORTEX_APP_INSTALLER:-/usr/lib/vortex/vortex-app-installer-rs}"
for c in sway swaymsg wtype dbus-run-session; do command -v "$c" >/dev/null || { echo "SE SALTA: falta $c"; exit 0; }; done
[[ -x "$BIN" ]] || { echo "SE SALTA: no está $BIN (compila vortex-app-installer-qt y pásalo en VORTEX_APP_INSTALLER)"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-instalador.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/casa" "$T/run" "$T/bin"
chmod 700 "$T/run"
# Instalar tarda unos 6 s y va diciendo su avance, como el de verdad.
cat >"$T/bin/flatpak" <<EOS
#!/usr/bin/env bash
[[ " \$* " == *" install "* ]] || exit 0
echo empezo >"$T/empezo"
for i in \$(seq 1 24); do echo "Installing \$i%" || exit 1; sleep 0.25; done
echo listo >"$T/termino"
EOS
printf '#!/bin/sh\nexit 1\n' >"$T/bin/notify-send"
chmod +x "$T/bin/"*
printf '[Flatpak Ref]\nName=org.ejemplo.Lento\nTitle=Ejemplo Lento\nBranch=stable\nUrl=https://ejemplo.invalid/repo\nIsRuntime=false\n' >"$T/lento.flatpakref"
cat >"$T/dentro.sh" <<'EOS'
"$BIN" "$T/lento.flatpakref" >"$T/app.log" 2>&1 &
a=$!
sleep 4
# Sin ratón: tres Tab llegan a «Instalar» y Enter (un solo teclado virtual, para que no pierda el foco).
wtype -s 800 -k Tab -s 400 -k Tab -s 400 -k Tab -s 400 -k Return -s 800
for ((i = 0; i < 20; i++)); do [[ -e "$T/empezo" ]] && break; sleep 0.25; done
sleep 1
swaymsg '[app_id=".*"] kill' >/dev/null && echo cerrada >"$T/cerrada"
for ((i = 0; i < 80; i++)); do kill -0 $a 2>/dev/null || { echo salio >"$T/salio"; break; }; sleep 0.25; done
sleep 1
kill $a 2>/dev/null
swaymsg exit >/dev/null
EOS
printf 'output * resolution 760x720\ndefault_border none\nexec bash %s/dentro.sh\n' "$T" >"$T/sway.conf"
env -u DISPLAY -u WAYLAND_DISPLAY HOME="$T/casa" XDG_CONFIG_HOME="$T/casa/.config" XDG_DATA_HOME="$T/casa/.local/share" \
  XDG_CACHE_HOME="$T/casa/.cache" XDG_STATE_HOME="$T/casa/.local/state" XDG_RUNTIME_DIR="$T/run" LANG=es_MX.UTF-8 \
  PATH="$T/bin:$PATH" WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
  QT_QUICK_BACKEND=software QT_QPA_PLATFORM=wayland VORTEX_APP_INSTALLER_QML="$AQUI/rust/apps/vortex-app-installer/qt/qml" \
  T="$T" BIN="$BIN" timeout 60 dbus-run-session -- sway -c "$T/sway.conf" >/dev/null 2>&1
FALLOS=0
probar() { if eval "$2"; then printf '  ok  %s\n' "$1"; else printf '  MAL %s\n' "$1"; FALLOS=$((FALLOS + 1)); fi; }
probar "la instalación empezó" "[[ -e '$T/empezo' ]]"
probar "la ventana se cerró a la mitad" "[[ -e '$T/cerrada' ]]"
probar "la instalación terminó" "[[ -e '$T/termino' ]]"
probar "quedó en la lista de instalado" "grep -rq org.ejemplo.Lento '$T/casa/.local/share' '$T/casa/.config'"
probar "y la app salió sola" "[[ -e '$T/salio' ]]"
((FALLOS)) && { echo "$FALLOS fallos"; exit 1; }
echo "Todo bien"
