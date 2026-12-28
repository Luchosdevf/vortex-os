#!/usr/bin/env bash
# El sonido que se repite (la música de la presentación) tiene que parar si el shell muere de golpe: se quedaba
# sonando para siempre. Se ejecuta el guion de Sounds.qml con un pw-play falso: no suena nada.
# Uso: bash pruebas/sonido-bucle.sh
set -u
cd "$(dirname "$0")/.." || exit 1
command -v python3 >/dev/null || { echo "OMITIDA: falta python3"; exit 0; }
T=$(mktemp -d); trap 'pkill -KILL -F "$T/pid" 2>/dev/null; rm -rf "$T"' EXIT
mkdir -p "$T/bin"
printf '#!/bin/sh\necho x >>"%s/veces"\nsleep 0.2\n' "$T" >"$T/bin/pw-play"
chmod +x "$T/bin/pw-play"
: >"$T/veces"
# Las dos cadenas que forman el guion del bucle, tal como están en Sounds.qml.
python3 -I - shell/src/quickshell/singletons/audio/Sounds.qml >"$T/guion.sh" <<'P'
import re, sys
t = open(sys.argv[1]).read()
trozo = t[t.index('if (doLoop) {'):t.index('} else {', t.index('if (doLoop) {'))]
trozo = re.sub(r'(?m)^\s*//.*$', '', trozo)
trozo = trozo[trozo.index('script =') + 8:trozo.rindex(';')]
valores = {"sfxProps": "", "volFlag": "", "cleanPath": "x.wav"}
print("".join(a[1:-1] if a.startswith('"') else valores[a] for a in re.findall(r'"(?:[^"\\]|\\.)*"|\w+', trozo)))
P
# «el shell»: lanza el guion y muere sin avisarle.
PATH="$T/bin:$PATH" sh -c 'sh "$1/guion.sh" & echo $! >"$1/pid"; sleep 1; kill -KILL $$' _ "$T" 2>/dev/null
antes=$(wc -l <"$T/veces")
sleep 1.5
if ((antes < 2)); then echo "  MAL  el bucle no llegó a repetirse ($antes)"; exit 1; fi
echo "  ok   mientras el shell vive, se repite"
# Un proceso muerto que nadie ha recogido (zombi: pasa en contenedores) ya no está sonando.
if kill -0 "$(cat "$T/pid")" 2>/dev/null && ! grep -qs '^State:.*Z' "/proc/$(cat "$T/pid")/status"; then echo "  MAL  el shell murió y el sonido sigue"; exit 1; fi
echo "  ok   si el shell muere, para"
echo "Todo bien."
