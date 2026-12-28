#!/usr/bin/env bash
# La descarga del repo de CachyOS (install/10-repos.sh) se reintenta: un corte de internet en ese momento
# tumbaba toda la instalación. Corre el paso de verdad con curl, sudo y pacman falsos.
set -uo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-repo.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
printf '[options]\n#[multilib]\n#Include = x\n[core]\n' >"$T/pacman.conf"
sed "s|/etc/pacman.conf|$T/pacman.conf|g; s|/etc/pacman.d/|$T/pacman.d/|g; s|/etc/paru.conf|$T/paru.conf|g" \
  "$raiz/install/10-repos.sh" >"$T/paso.sh"
# curl falla la primera vez (internet cortado) y luego baja.
cat >"$T/bin/curl" <<FIN
#!/bin/sh
[ -e "$T/ya" ] || { : >"$T/ya"; exit 6; }
while [ \$# -gt 0 ]; do [ "\$1" = -o ] && : >"\$2"; shift; done
FIN
cat >"$T/bin/tar" <<FIN
#!/bin/sh
for d; do :; done
mkdir -p "\$d/cachyos-repo"
printf '#!/bin/sh\nprintf "[cachyos]\\\\n" >>"$T/pacman.conf"\n' >"\$d/cachyos-repo/cachyos-repo.sh"
chmod +x "\$d/cachyos-repo/cachyos-repo.sh"
FIN
printf '#!/bin/sh\ncase "$1" in pacman) exit 0 ;; sed) exit 0 ;; esac\nexec "$@"\n' >"$T/bin/sudo"
printf '#!/bin/sh\nexit 0\n' >"$T/bin/sleep"
chmod +x "$T/bin/"*
salida="$(PATH="$T/bin:$PATH" VORTEX_LOG="$T/log" VORTEX_DIR="$raiz" VORTEX_ES_CACHYOS=0 VORTEX_SI=1 PASO="$T/paso.sh" bash -c '
  set -euo pipefail
  source "$VORTEX_DIR/install/lib.sh"
  instalar_pacman() { :; }
  tiene() { true; }
  source "$PASO"
  echo TERMINO' 2>&1)"
grep -q TERMINO <<<"$salida" || { echo "$salida"; echo "repo-cachyos: un corte al bajar el repo tumbó el paso" >&2; exit 1; }
echo "repo-cachyos: bien"
