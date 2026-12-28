#!/usr/bin/env bash
# «vortex actualizar» solo rehace un paquete si cambia su pkgver-pkgrel: un arreglo sin subirlo no llega a las PCs ya
# instaladas. Falla si algo que entra en un paquete cambió desde la última versión publicada y su versión no subió.
#   bash pruebas/pkgrel.sh [COMMIT_PUBLICADO]
set -euo pipefail
cd "$(dirname "$0")/.."
# Al publicar una versión, poner aquí su commit.
publicada="${1:-ffe1c058}" # 5.2.0
git cat-file -e "$publicada^{commit}" 2>/dev/null || { echo "MAL: no está el commit publicado $publicada (¿clon sin historia?)"; exit 1; }

version() { sed -n 's/^pkgver=//p;s/^pkgrel=//p' | paste -sd- -; }

# Lo que entra en cada paquete: su carpeta de packaging/ y lo que toma del repo.
entradas() {
  echo "packaging/$1"
  case "$1" in
    vortex-rust) printf '%s\n' rust ':(exclude)rust/apps/vortex-web' ;;
    vortex-web) printf '%s\n' rust/apps/vortex-web rust/crates/vortex-core rust/Cargo.toml ;;
    vortex-shell) echo shell ;;
    *) grep -o 'startdir/\.\./\.\./apps/[A-Za-z0-9._-]*' "packaging/$1/PKGBUILD" | sed 's|.*\.\./\.\./||' || true ;;
  esac
}

malos=0
for f in packaging/*/PKGBUILD; do
  p="$(basename "$(dirname "$f")")"
  antes="$(git show "$publicada:$f" 2>/dev/null | version)" || continue # paquete nuevo
  mapfile -t rutas < <(entradas "$p")
  git diff --quiet "$publicada" -- "${rutas[@]}" && continue
  ahora="$(version <"$f")"
  if [[ "$ahora" != "$antes" && "$(printf '%s\n' "$antes" "$ahora" | sort -V | tail -1)" == "$ahora" ]]; then
    echo "bien: $p cambió y subió de $antes a $ahora"
  else
    echo "MAL: $p cambió desde $publicada y sigue en $ahora (publicado: $antes): sube su pkgrel"
    malos=1
  fi
done
((malos)) || echo "Todo bien"
exit "$malos"
