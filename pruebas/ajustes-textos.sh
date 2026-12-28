#!/usr/bin/env bash
# Ajustes a 1366x768 en alemán, ruso y árabe (Widgets, Bloqueo, Tema, Fondo, Barra y Clima): ningún título de
# la barra lateral ni botón se corta, y la vista del fondo no queda en inglés.
# Uso: bash pruebas/ajustes-textos.sh   (necesita sway, quickshell y dbus)
set -u
cd "$(dirname "$0")/.." || exit 1
for p in sway swaymsg quickshell dbus-run-session python3; do
  command -v "$p" >/dev/null || { echo "OMITIDA: falta $p"; exit 0; }
done

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mal=0
cp -R "${SRCDIR:-shell/src}" "$T/src"

# Sonda (solo en la copia): recorre la ventana de Ajustes y apunta los textos cortados.
python3 - "$T/src/quickshell/guide/GuidePopup.qml" <<'P' || exit 1
import sys
p = sys.argv[1]
s = open(p).read().rstrip()
assert s.endswith("}")
sonda = '''
    Quickshell.Io.IpcHandler {
        target: "sonda"
        function mirar(pagina: string): void {
            const ver = o => {
                if (!o || o.visible === false) return;
                if (typeof o.text === "string" && o.truncated === true) console.log("CORTADO", pagina, o.text);
                if (o.text === "No Wallpaper Selected") console.log("INGLES", pagina, o.text);
                const hijos = o.children || [];
                for (let i = 0; i < hijos.length; i++) ver(hijos[i]);
                if (o.item && hijos.length === 0) ver(o.item);
            };
            ver(window);
            console.log("MIRADO", pagina);
        }
    }
'''
ident = s.split("\n{")[0]
import re
raiz = re.search(r'^\w+ \{\s*\n(?:.*\n)*?\s*id: (\w+)', s, re.M).group(1)
s = s[:-1] + sonda.replace("ver(window)", "ver(" + raiz + ")") + "}\n"
s = s.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io as Quickshell_Io\n", 1).replace("Quickshell.Io.IpcHandler", "Quickshell_Io.IpcHandler")
open(p, "w").write(s)
P

cat >"$T/dentro.sh" <<'D'
S=$SERPANTINUM_DIR/quickshell/Shell.qml
quickshell -p "$S" >"$C/qs.log" 2>&1 & pid=$!
sleep 6
quickshell -p "$S" ipc call main handleCommand open guide ""; sleep 7
for t in general:general_weather display:display_widgets display:display_lockscreen theme:theme_appearance theme:theme_wallpapers theme:theme_apps bar:bar_general bar:bar_modules; do
  quickshell -p "$S" ipc call main handleCommand open guide "$t"; sleep 3.5
  quickshell -p "$S" ipc call sonda mirar "${t#*:}"; sleep 0.5
done
kill $pid; swaymsg exit
D

for l in de ru ar; do
  C=$T/$l; mkdir -p "$C/home/.local/state/serpantinum" "$C/home/.config/serpantinum" "$C/rt"; chmod 700 "$C/rt"
  touch "$C/home/.local/state/serpantinum/first_launch.done"
  echo "{\"general\":{\"language\":\"$l\"}}" >"$C/home/.config/serpantinum/settings.json"
  printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$C" >"$C/sway.conf"
  env -u WAYLAND_DISPLAY -u DISPLAY -u LANGUAGE -u LC_ALL C="$C" LANG=C.UTF-8 HOME="$C/home" HTTPS_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 \
    XDG_RUNTIME_DIR="$C/rt" SERPANTINUM_DIR="$T/src" QS_DIR="$T/src/quickshell" WLR_BACKENDS=headless WLR_RENDERER=pixman \
    WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 timeout 90 dbus-run-session -- sway -c "$C/sway.conf" >"$C/sway.log" 2>&1
  n=$(grep -ac MIRADO "$C/qs.log")
  cortes=$(grep -a 'CORTADO\|INGLES' "$C/qs.log" | sed 's/.*qml[^:]*: //' | grep -v ' /' | sort -u)  # las rutas largas sí se abrevian
  if [[ $n != 8 ]]; then echo "  MAL  $l: solo miró $n de 8 páginas"; grep -a 'ERROR\|sonda' "$C/qs.log" | head; mal=1
  elif [[ -n $cortes ]]; then echo "  MAL  $l:"; printf '%s\n' "$cortes"; mal=1
  else echo "  ok   $l: nada cortado en las 8 páginas"; fi
done
if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
