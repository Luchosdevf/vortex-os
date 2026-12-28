#!/usr/bin/env bash
# Prueba de firefox_idioma (bin/vortex): qué paquete de idioma de Firefox toca según el idioma del sistema.
# pacman es falso y contesta con una lista corta; no instala nada.
#
#   pruebas/firefox-idioma.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FALLOS=0
# shellcheck source=/dev/null
source <(sed -n '/^firefox_idioma()/,/^}/p' "$AQUI/bin/vortex")
declare -F firefox_idioma >/dev/null || { echo "  MAL no encontré firefox_idioma en bin/vortex"; exit 1; }

PUESTOS="firefox"
pacman() {
  case "$1" in
    -Q) [[ " $PUESTOS " == *" $2 "* ]] ;;
    -Ssq) printf 'firefox-i18n-%s\n' de en-gb es-ar es-cl es-es es-mx fr pt-br pt-pt zh-tw ;;
  esac
}
caso() { # caso IDIOMA PAQUETE [descripción]
  local sale
  sale="$(unset LC_ALL LC_MESSAGES; LANG="$1"; firefox_idioma)"
  if [[ "$sale" == "${2:+firefox-i18n-$2}" ]]; then
    printf '  ok  %s → %s\n' "${3:-$1}" "${sale:-nada}"
  else
    printf '  MAL %s → %s (esperaba %s)\n' "${3:-$1}" "${sale:-nada}" "${2:-nada}"
    FALLOS=$((FALLOS + 1))
  fi
}
caso es_MX.UTF-8 es-mx
caso es_ES.UTF-8 es-es
caso es_AR.UTF-8 es-ar
caso es_CO.UTF-8 es-mx
caso pt_BR.UTF-8 pt-br
caso pt_AO.UTF-8 pt-pt
caso de_AT.UTF-8 de
caso ca_ES.UTF-8@valencia ""
caso en_US.UTF-8 ""
caso en_GB.UTF-8 en-gb
caso C.UTF-8 ""
caso "" "" "sin idioma"
PUESTOS="firefox firefox-i18n-es-mx"
caso es_MX.UTF-8 "" "ya lo tiene"
PUESTOS=""
caso es_MX.UTF-8 "" "sin Firefox"

((FALLOS == 0)) && echo "firefox-idioma: todo bien" || { echo "firefox-idioma: $FALLOS fallos"; exit 1; }
