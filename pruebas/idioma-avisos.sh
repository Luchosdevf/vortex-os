#!/usr/bin/env bash
# Los avisos y ventanas de bin/ (vortex, vortex-captura, vortex-terminal, vortex-texto) en el idioma de Ajustes o
# del sistema. Sin el shell instalado salen en español. Comandos de mentira; no toca tu sesión.
#
#   pruebas/idioma-avisos.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-idioma.XXXXXX")"
trap 'rm -rf "$T"' EXIT
fallos=0
bien() { echo "  ok  $1"; }
mal() { echo "  MAL $1"; fallos=1; }

# Cada texto en español del script es el mismo que en es.json, su clave existe en en.json, las cuatro copias de
# txt() son iguales y no queda ningún aviso con el texto puesto a mano.
python3 -I - "$AQUI" <<'P' && bien "textos, claves y copias de txt()" || mal "textos, claves o copias de txt()"
import json, re, sys
raiz = sys.argv[1]
es = json.load(open(raiz + "/shell/src/assets/languages/es.json"))["sistema"]
en = json.load(open(raiz + "/shell/src/assets/languages/en.json"))["sistema"]
usadas, copias, fallos = set(), set(), []
for f in ("vortex", "vortex-captura", "vortex-terminal", "vortex-texto"):
    t = open(f"{raiz}/bin/{f}").read()
    copias.add(re.search(r"^txt\(\) \{.*?^\}", t, re.M | re.S).group(0))
    for clave, texto in re.findall(r'\$\(txt (\w+) "((?:[^"\\]|\\.)*)"', t):
        usadas.add(clave)
        if es.get(clave) != texto: fallos.append(f"{f}: {clave} no coincide con es.json: {texto!r}")
        if clave not in en: fallos.append(f"{f}: {clave} no está en en.json")
    for n, linea in enumerate(t.split("\n"), 1):
        if re.search(r'^\s*[^#]*\b(notificar|avisar) (-\S+ (\S+ )?)*"(?!\$\()(?!Windows"|Claude")[^"$]*[a-záéíóú] ', linea):
            fallos.append(f"{f}:{n}: aviso sin traducir: {linea.strip()}")
if len(copias) != 1: fallos.append("las copias de txt() no son iguales")
if set(es) - usadas: fallos.append(f"claves que nadie usa: {sorted(set(es) - usadas)}")
print("\n".join(fallos))
sys.exit(bool(fallos))
P

mkdir -p "$T/bin" "$T/home/.config/serpantinum" "$T/rt"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/avisos"\n' "$T" >"$T/bin/notify-send"
printf '#!/bin/sh\nexit 1\n' >"$T/bin/grim"
printf '#!/bin/sh\necho "0,0 1x1"\n' >"$T/bin/slurp"
chmod +x "$T/bin"/*
# captura IDIOMA_DEL_SISTEMA [carpeta del shell]: el aviso de una captura que falla.
captura() {
  : >"$T/avisos"
  env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_RUNTIME_DIR="$T/rt" ${1:+LANG="$1"} \
    SERPANTINUM_DIR="${2:-$AQUI/shell/src}" bash "$AQUI/bin/vortex-captura" region >/dev/null 2>&1
  cat "$T/avisos"
}
espera() { [[ "$2" == *"$3"* ]] && bien "$1" || mal "$1: «$2» (esperaba «$3»)"; }
es='Captura No se pudo tomar la captura'
espera "en español" "$(captura es_MX.UTF-8)" "$es"
espera "C (el USB) es español" "$(captura C.UTF-8)" "$es"
espera "sin idioma es español" "$(captura '')" "$es"
espera "en inglés" "$(captura en_US.UTF-8)" "Screenshot Could not take the screenshot"
espera "en alemán" "$(captura de_DE.UTF-8)" "Bildschirmfoto konnte nicht"
espera "ucraniano (ua.json)" "$(captura uk_UA.UTF-8)" "Не вдалося"
espera "chino de Taiwán" "$(captura zh_TW.UTF-8)" "無法擷取螢幕"
espera "un idioma que no viene sale en inglés" "$(captura sv_SE.UTF-8)" "Could not take"
espera "sin el shell instalado, en español" "$(captura de_DE.UTF-8 "$T/no-hay")" "$es"
mkdir -p "$T/roto/assets/languages"
echo '{"sistema":' >"$T/roto/assets/languages/de.json"
espera "con el idioma roto, en español" "$(captura de_DE.UTF-8 "$T/roto")" "$es"
echo '{"general":{"language":"fr"}}' >"$T/home/.config/serpantinum/settings.json"
espera "manda el idioma de Ajustes" "$(captura de_DE.UTF-8)" "Impossible de prendre la capture"

# Las variables: un texto con & y barras llega entero.
eval "$(sed -n '/^txt() {/,/^}/p' "$AQUI/bin/vortex")"
v="$(LANG=C LC_ALL='' XDG_CONFIG_HOME="$T/nada" txt fondo_ok_c "{nombre} en {carpeta}" nombre='a & b.mp4' carpeta='~/x')"
[[ "$v" == 'a & b.mp4 en ~/x' ]] && bien "las variables llegan enteras" || mal "variables: «$v»"

((fallos == 0)) && echo "Todo bien" || { echo "Hay fallos"; exit 1; }
