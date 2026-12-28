#!/usr/bin/env bash
# Vortex Web: cerrar la última ventana con algo bajándose no corta la descarga; la app sale cuando termina (o
# cuando falla). Abre el navegador de verdad en un sway sin pantalla contra un servidor de 127.0.0.1.
# Necesita sway, python3, dbus-run-session y el binario (VORTEX_WEB=/ruta/vortex-web).
set -uo pipefail
BIN="${VORTEX_WEB:-/usr/lib/vortex/vortex-web}"
for c in sway swaymsg python3 dbus-run-session; do command -v "$c" >/dev/null || { echo "SE SALTA: falta $c"; exit 0; }; done
[[ -x "$BIN" ]] || { echo "SE SALTA: no está $BIN (compila vortex-web-gtk y pásalo en VORTEX_WEB)"; exit 0; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-web-desc.XXXXXX")"
trap 'rm -rf "$T"' EXIT
cat >"$T/lento.py" <<'PY'
import http.server, sys, time
corte = int(sys.argv[1])   # cuántos trozos manda de los 100 antes de colgar
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/grande.bin":
            self.send_response(404); self.end_headers(); return
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Disposition", 'attachment; filename="grande.bin"')
        self.send_header("Content-Length", str(100 * 4096))
        self.end_headers()
        try:
            for _ in range(corte):
                self.wfile.write(b"x" * 4096); self.wfile.flush(); time.sleep(0.1)
        except OSError:
            pass
    def log_message(self, *a):
        pass
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
print(s.server_port, flush=True)
s.serve_forever()
PY
cat >"$T/dentro.sh" <<'EOS'
coproc S { exec python3 -I "$T/lento.py" "$CORTE"; }
read -r puerto <&"${S[0]}"
"$BIN" "http://127.0.0.1:$puerto/grande.bin" >"$T/web.log" 2>&1 &
w=$!
for ((i = 0; i < 100; i++)); do [[ -n "$(find "$HOME" -name 'grande.bin*' -size +0 2>/dev/null)" ]] && break; sleep 0.2; done
swaymsg '[app_id="org.vortexine.Web"] kill' >/dev/null && echo cerrada >"$T/cerrada"
for ((i = 0; i < 150; i++)); do kill -0 $w 2>/dev/null || { echo salio >"$T/salio"; break; }; sleep 0.2; done
find "$HOME" -name grande.bin -printf '%s' >"$T/bytes"
kill $w 2>/dev/null; kill "$S_PID" 2>/dev/null
swaymsg exit >/dev/null
EOS
FALLOS=0
probar() { if eval "$2"; then printf '  ok  %s\n' "$1"; else printf '  MAL %s\n' "$1"; FALLOS=$((FALLOS + 1)); fi; }
correr() { # CORTE
  rm -rf "$T/casa" "${T:?}/run" "$T/cerrada" "$T/salio" "$T/bytes"
  mkdir -p "$T/casa" "$T/run"
  chmod 700 "$T/run"
  printf 'exec bash %s/dentro.sh\n' "$T" >"$T/sway.conf"
  # La caja de WebKit no arranca dentro de un chroot; aquí solo se abre el servidor de prueba.
  env -u DISPLAY -u WAYLAND_DISPLAY -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY \
    HOME="$T/casa" XDG_CONFIG_HOME="$T/casa/.config" XDG_DATA_HOME="$T/casa/.local/share" \
    XDG_CACHE_HOME="$T/casa/.cache" XDG_STATE_HOME="$T/casa/.local/state" XDG_RUNTIME_DIR="$T/run" \
    WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
    WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1 CORTE="$1" T="$T" BIN="$BIN" \
    timeout 60 dbus-run-session -- sway -c "$T/sway.conf" >/dev/null 2>&1
}
echo "== Cerrar la ventana a media descarga"
correr 100
probar "la ventana se cerró" "[[ -e '$T/cerrada' ]]"
probar "el archivo llegó entero" "[[ \"\$(cat '$T/bytes' 2>/dev/null)\" == 409600 ]]"
probar "y la app salió al terminar" "[[ -e '$T/salio' ]]"
echo "== Se corta el servidor a la mitad"
correr 30
probar "la app no se queda abierta para siempre" "[[ -e '$T/salio' ]]"
((FALLOS)) && { echo "$FALLOS fallos"; exit 1; }
echo "Todo bien"
