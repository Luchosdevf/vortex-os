#!/usr/bin/env bash
# Ajustes > Tema: el radio de las esquinas se guarda tal cual. Redondearlo dentro de onValueChanged
# cambiaba el 18 de fábrica a 16 con solo abrir la pestaña. (Revisión del código: no abre el shell.)
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
d="$raiz/shell/src/quickshell/guide/theme"
if grep -rnE "[Ss]napped|snapPoints" "$d/ThemeAppearanceSection.qml" "$d/ThemeTabState.qml"; then
  echo "radio-tema: el radio se vuelve a redondear" >&2
  exit 1
fi
echo "radio-tema: bien"
