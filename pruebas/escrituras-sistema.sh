#!/usr/bin/env bash
# shellcheck disable=SC2015
# Prueba: con el disco lleno, los archivos del sistema sin los que la PC no entra o no dice quién es
# (greetd, os-release) quedan como estaban, nunca a medias. Todo en una carpeta temporal y con sudo
# falso: no toca tu sistema. El disco lleno se imita con «ulimit -f 1» (nada puede pasar de 1 KB).
#
#   pruebas/escrituras-sistema.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-escrituras.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
probar() { local n="$1"; shift; if "$@"; then bien "$n"; else mal "$n"; fi; }
lleno() { (trap '' XFSZ; ulimit -f 1; "$@") >"$T/salida" 2>&1; }
relleno() { for i in $(seq 40); do echo "# comentario de relleno para pasar de 1 KB, línea $i"; done; }
sin_restos() { [[ -z "$(find "$1" -name '*vortex-nuevo*' -o -name '*.vortex' -o -name '.vortex-*')" ]]; }

mkdir -p "$T/bin" "$T/os" "$T/raiz/etc/greetd" "$T/sis"
printf '#!/usr/bin/env bash\n"$@"\n' >"$T/bin/sudo"
chmod +x "$T/bin/sudo"
export PATH="$T/bin:$PATH"

echo "== vortex-os-release"
O="$T/os/os-release"
# Quitarle las líneas viejas cabe en 1 KB, agregarle las nuevas ya no: el caso que la dejaba sin nombre.
base_os() { { printf '#%0940d\n' 0; printf 'NAME="Arch Linux"\nPRETTY_NAME="Arch Linux"\nID=arch\n'; } >"$O"; chmod 644 "$O"; }
base_os; cp "$O" "$T/antes"
lleno env VORTEX_OS_RELEASE="$O" bash "$AQUI/bin/vortex-os-release"
probar "disco lleno: os-release queda como estaba" cmp -s "$T/antes" "$O"
probar "no deja restos" sin_restos "$T/os"
VORTEX_OS_RELEASE="$O" bash "$AQUI/bin/vortex-os-release"
probar "con espacio: pone el nombre y conserva ID" bash -c "grep -qx 'NAME=\"Vortexine'\''s OS\"' '$O' && grep -qx 'ID=arch' '$O' && [[ \$(grep -c '^NAME=' '$O') == 1 ]]"
probar "conserva los permisos" test "$(stat -c %a "$O")" = 644

echo "== inicio de sesión automático (instalador)"
G="$T/raiz/etc/greetd/config.toml"
base_g() { { relleno; cat "$AQUI/config/sistema/greetd.toml"; } >"$G"; chmod 644 "$G"; }
auto() { env VORTEX_RAIZ="$T/raiz" VORTEX_GRUPO_AUTOLOGIN="$(id -gn)" bash "$AQUI/iso/airootfs/usr/local/bin/vortex-post-instalacion" inicio-automatico "$(id -un)"; }
base_g; cp "$G" "$T/antes"
lleno auto
probar "disco lleno: greetd queda como estaba" cmp -s "$T/antes" "$G"
probar "no deja restos" sin_restos "$T/raiz"
base_g
auto >"$T/salida" 2>&1
probar "con espacio: agrega el inicio automático" grep -q '^\[initial_session\]' "$G"
probar "conserva los permisos" test "$(stat -c %a "$G")" = 644

echo "== «vortex actualizar» (pantalla de inicio)"
export VORTEX_DIR="$AQUI" VORTEX_INICIO_RAIZ="$T/raiz" USER=mike
aviso() { echo "aviso: $*"; }
eval "$(sed -n '/^greetd_config() {/,/^}/p; /^pantalla_inicio() {/,/^}/p' "$AQUI/bin/vortex")"
grub_btrfs_nombre() { :; }
plymouth_vortex() { :; }
pantalla_inicio >"$T/salida" 2>&1   # deja puesto el saludo y la configuración de greetd
base_g; cp "$G" "$T/antes"
# greetd.toml cabe en 1 KB: aquí el disco está lleno del todo (nada se puede escribir).
(trap '' XFSZ; ulimit -f 0; pantalla_inicio) 2>&1 | cat >"$T/salida"
probar "disco lleno: greetd queda como estaba" cmp -s "$T/antes" "$G"
probar "lo avisa" grep -q 'no pude' "$T/salida"
probar "no deja restos" sin_restos "$T/raiz"
# Un greetd.toml del sistema que falta (copia de Vortex incompleta) no deja greetd sin pantalla de inicio.
mkdir -p "$T/corto/config/sistema" "$T/corto/config/greeter"
base_g; cp "$G" "$T/antes"
(VORTEX_DIR="$T/corto"; cp "$AQUI/config/greeter/"* "$T/corto/config/greeter/"; pantalla_inicio) >"$T/salida" 2>&1
probar "sin el greetd.toml de Vortex: no cambia greetd" cmp -s "$T/antes" "$G"
# El saludo (lo que se ejecuta al entrar) tampoco queda cortado.
E="$T/raiz/usr/share/vortex/greeter"
echo "# viejo" >>"$E/shell.qml"; cp "$E/shell.qml" "$T/antes"
lleno pantalla_inicio
probar "disco lleno: la pantalla de inicio queda entera (la de antes)" cmp -s "$T/antes" "$E/shell.qml"
pantalla_inicio >"$T/salida" 2>&1
probar "con espacio: se pone al día" cmp -s "$AQUI/config/greeter/shell.qml" "$E/shell.qml"

echo "== instalador (escribir_sistema)"
S="$T/sis/config.toml"
relleno >"$S"; cp "$S" "$T/antes"
escribe() { bash -c 'source "$1/install/lib.sh" >/dev/null 2>&1; VORTEX_DRY_RUN=0; _log() { :; }; { cat "$2"; echo nuevo; } | escribir_sistema "$2.destino"' _ "$AQUI" "$1"; }
cp "$S" "$S.destino"
lleno escribe "$S"
probar "disco lleno: el archivo queda como estaba" cmp -s "$T/antes" "$S.destino"
probar "no deja restos" sin_restos "$T/sis"
escribe "$S" >"$T/salida" 2>&1
probar "con espacio: lo escribe" grep -qx nuevo "$S.destino"

echo
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS fallos"; exit 1; }
