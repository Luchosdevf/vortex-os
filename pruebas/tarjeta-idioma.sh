#!/usr/bin/env bash
# La tarjeta de Reimagined (portada de Ajustes) sale en el idioma del shell, no en español a la fuerza.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
python3 -I - "$raiz/shell/src" <<'PY'
import json, re, sys
src = sys.argv[1]
qml = open(src + "/quickshell/guide/general/GeneralReimaginedCard.qml", encoding="utf-8").read()
# Textos visibles escritos a mano (fuera de I18n.t).
sueltos = []
for linea in qml.splitlines():
    if linea.lstrip().startswith("//"):
        continue
    resto = re.sub(r'I18n\.t\("[^"]*", "(?:[^"\\]|\\.)*"\)', "", linea)
    sueltos += [t for t in re.findall(r'"([^"]*)"', resto)
                if re.match(r"[A-ZÁÉÍÓÚ¿¡y]", t) and " " in t and not re.search(r"Vortex Reimagined$| USD", t)]
    sueltos += [t for t in re.findall(r'"(Comprar|Activar|Cancelar|Instalando…)"', resto)]
claves = re.findall(r'I18n\.t\("guide\.reimagined\.([a-z_]+)"', qml)
es = json.load(open(src + "/assets/languages/es.json", encoding="utf-8"))["guide"].get("reimagined", {})
faltan = [c for c in claves if c not in es]
if sueltos or faltan or len(claves) < 30:
    sys.exit(f"tarjeta-idioma: sin traducir {sueltos}, claves que faltan {faltan}, usadas {len(claves)}")
PY
echo "tarjeta-idioma: bien"
