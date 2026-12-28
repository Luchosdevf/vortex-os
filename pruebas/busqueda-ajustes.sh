#!/usr/bin/env bash
# El buscador de Ajustes con el índice a medias (primera vez y tras cada actualización) se quedaba en blanco:
# openSearch() paraba la carga y nadie la seguía. Revisión del código; no abre el shell (a mano: con la caché
# vacía, abrir Ajustes y teclear «fps» sin tocar la lupa).
set -euo pipefail
g="$(cd "$(dirname "$0")/.." && pwd)/shell/src/quickshell/guide"
falla() { echo "busqueda-ajustes: $1" >&2; exit 1; }
abrir="$(sed -n '/^    function openSearch() {$/,/^    }$/p' "$g/GuidePopup.qml")"
grep -q 'crawlSearchStep()' <<<"$abrir" || falla "abrir la búsqueda no sigue cargando el índice"
grep -q 'searchQuery.trim() === "" || !searchIndexReady' "$g/GuidePopup.qml" && falla "sin índice completo no salen resultados"
grep -q 'contentArea.searchInput.text += event.text' "$g/GuidePopup.qml" || falla "se pierden las letras tecleadas antes del foco"
echo "busqueda-ajustes: bien"
