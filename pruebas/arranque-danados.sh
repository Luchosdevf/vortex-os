#!/usr/bin/env bash
# Arranque con cosas rotas: un valor sin sentido en la barra no la deja sin dibujar, y un idioma o la lista de
# atajos cortados (archivos del sistema) se avisan. El shell abre en todos los casos.
# Uso: bash pruebas/arranque-danados.sh   (necesita sway, quickshell y dbus)
set -u
cd "$(dirname "$0")/.." || exit 1
for p in sway swaymsg quickshell dbus-run-session grim python3; do
  command -v "$p" >/dev/null || { echo "OMITIDA: falta $p"; exit 0; }
done

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mal=0
mkdir -p "$T/bin"
cp -R "${SRCDIR:-shell/src}" "$T/src"
printf '#!/bin/sh\necho "$*" >>"$AVISOS"\n' >"$T/bin/notify-send"; chmod +x "$T/bin/notify-send"
# Sonda (solo en la copia): qué dice la hoja de atajos abierta y cómo salen las claves sin texto de respaldo.
python3 - "$T/src/quickshell/keybinds/KeybindsPopup.qml" <<'P' || exit 1
import sys
p = sys.argv[1]
s = open(p).read().rstrip()
s = s[:-1] + '''
    IpcHandler {
        target: "sonda"
        function mirar(): void {
            const ver = o => {
                if (!o || o.visible === false) return;
                if (typeof o.text === "string" && o.text !== "") console.log("HOJA", o.text.replace(/\\n/g, " "));
                const hijos = o.children || [];
                for (let i = 0; i < hijos.length; i++) ver(hijos[i]);
            };
            ver(window);
            console.log("CLAVE [" + I18n.t("guide.tabs.bar") + "] [" + I18n.t("guide.wellbeing.desktop") + "]");
        }
    }
}
'''
open(p, "w").write(s)
P
for v in idioma atajos en; do cp -R "$T/src" "$T/src_$v"; done
printf '{"a":' >"$T/src_idioma/assets/languages/es.json"
printf '{"a":' >"$T/src_atajos/assets/atajos.json"
printf '{"a":' >"$T/src_en/assets/languages/en.json"

cat >"$T/dentro.sh" <<'D'
S=$SERPANTINUM_DIR/quickshell/Shell.qml
quickshell -p "$S" >"$C/qs.log" 2>&1 & pid=$!
sleep 8
# Colores distintos en la franja de arriba: sin barra hay uno solo.
grim -g "0,0 1366x60" -t ppm - | python3 -I -c 'import sys; d=sys.stdin.buffer.read().split(b"\n",3)[3]; print(len({d[i:i+3] for i in range(0,len(d),3)}))' >"$C/colores"
quickshell -p "$S" ipc call main handleCommand open keybinds ""; sleep 3
quickshell -p "$S" ipc call sonda mirar; sleep 0.5
kill -0 $pid && touch "$C/vivo"
kill $pid; swaymsg exit
D

caso() { # nombre ajustes [src]
  C=$T/$1; SRC=${3:-$T/src}
  mkdir -p "$C/rt" "$C/home/.local/state/serpantinum" "$C/home/.config/serpantinum"; chmod 700 "$C/rt"; : >"$C/avisos"
  touch "$C/home/.local/state/serpantinum/first_launch.done"
  printf '%s' "$2" >"$C/home/.config/serpantinum/settings.json"
  printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$C" >"$C/sway.conf"
  env -u WAYLAND_DISPLAY -u DISPLAY -u LANGUAGE -u LC_ALL PATH="$T/bin:$PATH" T="$T" C="$C" AVISOS="$C/avisos" LANG=C.UTF-8 HOME="$C/home" \
    HTTPS_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 XDG_RUNTIME_DIR="$C/rt" SERPANTINUM_DIR="$SRC" QS_DIR="$SRC/quickshell" \
    WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
    timeout 60 dbus-run-session -- sway -c "$C/sway.conf" >"$C/sway.log" 2>&1
}
mira() { # nombre descripción texto-del-aviso («» = ninguno)
  local c=$T/$1 n; n=$(cat "$c/colores" 2>/dev/null || echo 0)
  if [[ ! -e $c/vivo || $n -lt 20 ]]; then echo "  MAL  $2: el shell o la barra no salieron ($n colores)"; mal=1
  elif [[ -z $3 && -s $c/avisos ]] || { [[ -n $3 ]] && ! grep -qF -- "$3" "$c/avisos"; }; then echo "  MAL  $2: aviso «$(cat "$c/avisos")»"; mal=1
  else echo "  ok   $2"; fi
}

caso sano '{}';                                       mira sano "con todo sano la barra sale y no avisa" ""
caso posicion '{"bar":{"position":"diagonal"}}';      mira posicion "una posición de barra imposible" "bar.position"
caso modulos '{"bar":{"modules":5}}';                 mira modulos "unos módulos que no son una lista" "bar.modules"
caso idioma '{"general":{"language":"es"}}' "$T/src_idioma"; mira idioma "el idioma cortado" "es.json"
caso atajos '{}' "$T/src_atajos";                     mira atajos "la lista de atajos cortada" "atajos.json"
dice() { if grep -aqF -- "$3" "$T/$1/qs.log"; then echo "  ok   $2"; else echo "  MAL  $2"; grep -a 'HOJA\|CLAVE' "$T/$1/qs.log" | sed 's/.*qml[^:]*: //' | head -5; mal=1; fi; }
dice atajos "y la hoja dice qué pasó y cómo arreglarlo" "atajos.json sudo pacman -S vortex-shell"
caso en '{}' "$T/src_en";                             mira en "el inglés cortado con el sistema en inglés" "en.json"
dice en "y se leen palabras, no claves" "CLAVE [Bar] [Desktop]"
if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
