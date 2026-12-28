#!/usr/bin/env bash
# Los atajos «Descargas», «Imágenes»… de los selectores de archivos del shell llevan a la carpeta de
# verdad (user-dirs.dirs), no a «Downloads» o «Pictures», que en un sistema en español no existen.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
# Primero los selectores: ninguno arma a mano la ruta en inglés.
if grep -rnE '\+ "/(Downloads|Pictures|Music|Documents)" \}' "$raiz/shell/src/quickshell"; then
  echo "carpetas-usuario: un selector usa el nombre en inglés a la fuerza" >&2
  exit 1
fi
node - "$raiz/shell/src/quickshell/reusables/inputs/CarpetasUsuario.js" <<'JS'
const fs = require("fs");
const ruta = new Function(fs.readFileSync(process.argv[2], "utf8").replace(".pragma library", "") + "; return ruta;")();
const dirs = '# x\nXDG_DOWNLOAD_DIR="$HOME/Descargas"\nXDG_PICTURES_DIR="/datos/Mis fotos/"\nXDG_DESKTOP_DIR="$HOME/"\n';
const casos = [
    [ruta(dirs, "DOWNLOAD", "Downloads", "/home/añá"), "/home/añá/Descargas"],
    [ruta(dirs, "PICTURES", "Pictures", "/home/a"), "/datos/Mis fotos"],
    [ruta(dirs, "DESKTOP", "Desktop", "/home/a"), "/home/a/Desktop"],
    [ruta("", "MUSIC", "Music", "/home/a"), "/home/a/Music"],
];
for (const [hay, debe] of casos)
    if (hay !== debe) { console.error(`carpetas-usuario: ${hay} != ${debe}`); process.exit(1); }
JS
echo "carpetas-usuario: bien"
