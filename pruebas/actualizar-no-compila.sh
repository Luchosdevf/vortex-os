#!/usr/bin/env bash
# Simulación de «vortex actualizar» cuando vortex-rust no compila: error de compilación, sin memoria (el compilador
# muere con SIGKILL), sin internet para las dependencias, sin disco, Ctrl+C y un apagón. En todos, la PC se queda
# con la versión anterior completa (comandos, barra, programas y config que se entienden) y al reintentar se pone al
# día. También reproduce cómo quedaba a medias con la 5.1.9 y cómo se arregla solo.
#
# La parte «cortes» sale desde la 5.2.0 publicada: corte de luz en cada paso, dos actualizaciones a la vez, disco
# lleno, repositorio o firma caídos y archivos tuyos cambiados.
#
#   pruebas/actualizar-no-compila.sh [cortes]   (con «cortes», solo esa parte)
#
# Usa bin/vortex, git, cargo, makepkg y pacman de verdad, con paquetes chicos que se llaman como los de Vortexine's,
# en una raíz de mentira (pacman --root, con fakeroot): no toca tu sistema ni pide contraseña. Lo demás (sudo,
# systemctl, paru, flatpak, hyprctl…) es falso. Necesita Arch; makepkg no corre como root, así que de root crea un
# usuario de usar y tirar.
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VIEJA=b1e4e567   # la 5.1.9 publicada
PUBLICADA=ffe1c058   # la 5.2.0 publicada
PARTE=""

falta=""
for c in pacman makepkg fakeroot git cargo script flock repo-add; do
  command -v "$c" >/dev/null || falta+=" $c"
done
if [[ -n "$falta" ]]; then
  echo "SE SALTA: esta simulación necesita Arch con base-devel y cargo (faltan:$falta)."
  exit 0
fi

# --- De root: se corre como un usuario nuevo ------------------------------------------------------------
[[ "${1:-}" != cortes ]] || PARTE=cortes
if ((EUID == 0)) && [[ "${1:-}" != --origen ]]; then
  USUARIO="vxprueba$$"
  O="$(mktemp -d "${TMPDIR:-/tmp}/vortex-nocompila-origen.XXXXXX")"
  trap 'pkill -KILL -u "$USUARIO" 2>/dev/null; userdel "$USUARIO" 2>/dev/null; rm -rf "$O"' EXIT
  cp "$AQUI/bin/vortex" "$O/vortex"
  git -c safe.directory="$AQUI" -C "$AQUI" show "$VIEJA:bin/vortex" >"$O/vortex-5.1.9" 2>/dev/null || rm -f "$O/vortex-5.1.9"
  git -c safe.directory="$AQUI" -C "$AQUI" show "$PUBLICADA:bin/vortex" >"$O/vortex-5.2.0" 2>/dev/null || rm -f "$O/vortex-5.2.0"
  cp "${BASH_SOURCE[0]}" "$O/prueba.sh"
  useradd -M -d "$O/casa-usuario" "$USUARIO" || { echo "no pude crear el usuario de prueba"; exit 1; }
  chown -R "$USUARIO" "$O"
  chmod 755 "$O"
  runuser -u "$USUARIO" -- bash "$O/prueba.sh" --origen "$O" "$PARTE"
  exit
fi

if [[ "${1:-}" == --origen ]]; then
  O="$2" PARTE="${3:-}"
  T="$(mktemp -d "$O/t.XXXXXX")"
else
  T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-nocompila.XXXXXX")"
  O="$T/origen"
  mkdir -p "$O"
  cp "$AQUI/bin/vortex" "$O/vortex"
  git -C "$AQUI" show "$VIEJA:bin/vortex" >"$O/vortex-5.1.9" 2>/dev/null || rm -f "$O/vortex-5.1.9"
  git -C "$AQUI" show "$PUBLICADA:bin/vortex" >"$O/vortex-5.2.0" 2>/dev/null || rm -f "$O/vortex-5.2.0"
fi
trap 'chmod -R u+w "$T" 2>/dev/null; [[ -n "${GUARDAR:-}" ]] || rm -rf "$T"' EXIT
FALLOS=0
pgrep_() { /usr/bin/pgrep "$@"; }
probar() { if eval "$2"; then printf '  ok  %s\n' "$1"; else printf '  MAL %s\n' "$1"; FALLOS=$((FALLOS + 1)); fi; }

# --- Programas falsos -------------------------------------------------------------------------------------
mkdir -p "$T/bin" "$T/tmp" "$T/run" "$T/hooks"
falso() { # NOMBRE CUERPO
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$T/bin/$1"
  chmod +x "$T/bin/$1"
}
for c in systemctl hyprctl flatpak kitty gdbus checkupdates cachyos-rate-mirrors paccache journalctl xdg-mime \
  xdg-settings xdg-user-dir nmcli ufw easyeffects loginctl waydroid curl chwd mkinitcpio pacman-key \
  plymouth-set-default-theme bluetoothctl quickshell pkill; do
  falso "$c" "echo \"$c \$*\" >>\"$T/falsos.log\"; exit 0"
done
for c in pgrep hyprctl vortex vortex-usb vortex-enlace vortex-shared vortex-pdf vortex-qr vortex-sesiones \
  vortex-utiles vortex-limpieza vortex-bt-agente vortex-disco vortex-android vortex-licencia vortex-mascota \
  vortex-gestor vortex-camara; do
  falso "$c" "echo \"$c \$*\" >>\"$T/falsos.log\"; exit 1"
done
# --version, -Qua y -Syu: el sistema está al día (o su firma no se puede comprobar).
falso paru '[[ "${FALLA:-}" == firma && " $* " == *" -Syu "* ]] || exit 0; echo "error: cachyos: la firma de «CachyOS» tiene una clave «ABC» desconocida"; exit 1'
# Un corte de luz: mueren de golpe todos los de la sesión de la actualización.
falso corte 'sid="$(ps -o sid= $$ | tr -d " ")"; [[ -n "$sid" && "$sid" != "$(ps -o sid= "$SESION_PRUEBA" | tr -d " ")" ]] || exit 1; : >"$PRUEBA/cortado"; /usr/bin/pkill -KILL -s "$sid"; sleep 5' 
# De un código de root, la copia donde se construye sale con permiso de escritura (aquí lo de «root» se finge
# quitando ese permiso, y tar lo copiaría así).
falso tar '[[ " $* " == *" -cf "* ]] && exec /usr/bin/tar --mode=u+w "$@"; exec /usr/bin/tar "$@"'
falso notify-send "printf '%s\\n' \"\$*\" >>\"$T/avisos.log\"; [[ \" \$* \" == *' -p '* ]] && echo 7; exit 0"
# pacman de verdad, contra la raíz de mentira. fakeroot basta para que instale ahí.
falso pacman "p() { fakeroot /usr/bin/pacman --config '$T/pacman.conf' --root '$T/raiz' --dbpath '$T/raiz/var/lib/pacman' \\
  --cachedir '$T/cache-pacman' --logfile '$T/pacman.log' --hookdir '$T/hooks' \"\$@\"; }
[[ \" \$* \" == *' -U '* ]] || { p \"\$@\"; exit; }
case \"\${FALLA:-}:\${CORTA:-}\" in
  lento-pacman:*) : >\"\$PRUEBA/compilando\"; sleep 60 ;;
  lleno-pacman:*) echo 'error: Partición / demasiado llena'; echo 'error: no hay suficiente espacio libre en disco'; exit 1 ;;
  *:pacman-antes) corte ;;
  *:pacman-despues) p \"\$@\"; corte ;;
  # A media transacción: queda el candado, el programa vacío y su ficha vacía.
  *:pacman-a-medias) p \"\$@\"; : >'$T/raiz/usr/lib/vortex/vortex-bench-rs'; for f in '$T'/raiz/var/lib/pacman/local/vortex-rust-*/desc; do : >\"\$f\"; done
    : >'$T/raiz/var/lib/pacman/db.lck'; corte ;;
esac
p \"\$@\""
# sudo de mentiras: solo deja pasar pacman (el de arriba), git sobre el código y archivos dentro de la prueba. Como
# en la ISO el código es de root, para git se le da permiso de escribir y se le quita al terminar.
cat >"$T/bin/sudo" <<FALSO
#!/usr/bin/env bash
while [[ "\${1:-}" == -n ]]; do shift; done
[[ "\${1:-}" == -v || \$# == 0 ]] && exit 0
case "\${CORTA:-}: \$* " in
  git:*" merge "*|comandos:*" install -Dm755 "*destino*|version:*" sed -i "*vortex-release*) corte ;;
esac
[[ "\${FALLA:-}" == lleno-comandos && " \$* " == *" install -Dm755 "*destino* ]] && { echo "install: no se puede escribir: No queda espacio en el dispositivo" >&2; exit 1; }
case "\$1" in
  pacman) exec "\$@" ;;
  env)
    [[ " \$* " == *" git "*" -C $T/repo "* ]] || exit 1
    chmod -R u+w "$T/repo"; "\$@"; r=\$?
    [[ -e "$T/repo-mio" ]] || chmod -R a-w "$T/repo"
    exit \$r ;;
  install|mv|rm|cp|mkdir|sed|tee|find|test)
    for a in "\${@:2}"; do
      [[ "\$a" != /* || "\$a" == "$T"/* || "\$a" == /proc/* ]] || { echo "sudo rechazado: \$*" >>"$T/falsos.log"; exit 1; }
    done
    exec "\$@" ;;
  *) echo "sudo rechazado: \$*" >>"$T/falsos.log"; exit 1 ;;
esac
FALSO
chmod +x "$T/bin/sudo"

# --- La raíz de mentira, con un repo de pacman propio -----------------------------------------------------
mkdir -p "$T/raiz/usr/lib/modules/$(uname -r)" "$T/raiz/var/lib/pacman" "$T/cache-pacman" "$T/repo-pacman" "$T/casa/.config/hypr"
cat >"$T/pacman.conf" <<EOF
[options]
Architecture = auto
SigLevel = Never
LocalFileSigLevel = Never
DisableSandbox
[prueba]
Server = file://$T/repo-pacman
EOF
# Una dependencia que solo está en el repo: la barra nueva la pide y pacman -U la tiene que traer.
mkdir -p "$T/dep"
cat >"$T/dep/PKGBUILD" <<'EOF'
pkgname=dependencia-nueva
pkgver=1
pkgrel=1
arch=('any')
package() { install -Dm644 /dev/null "$pkgdir/usr/share/dependencia-nueva/marca"; }
EOF
limpio() {
  env -i SHELL=/bin/bash HOME="$T/casa" PATH="$T/bin:/usr/bin" TERM=dumb LANG=C.UTF-8 TMPDIR="$T/tmp" XDG_RUNTIME_DIR="$T/run" \
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=maintenance.auto GIT_CONFIG_VALUE_0=false \
    CARGO_NET_RETRY=0 CARGO_HTTP_TIMEOUT=5 FALLA="${FALLA:-}" CORTA="${CORTA:-}" SESION_PRUEBA="$$" DORMIR="${DORMIR:-60}" PRUEBA="$T" \
    VORTEX_URL="$T/publicado.git" VORTEX_RAIZ="$T/raiz" VORTEX_ESPERA=0 VORTEX_RELEASE="$T/vortex-release" \
    VORTEX_BIN_DESTINO="$T/destino" VORTEX_SYS="$T/raiz/sys" VORTEX_INICIO_RAIZ="$T/raiz" VORTEX_NM_CONF="$T/raiz/nm" \
    VORTEX_PACCACHE_CONF="$T/raiz/paccache.conf" VORTEX_LITE_MARCA="$T/raiz/lite" "$@"
}
# Antes de correr nada: que de verdad se usen los falsos.
for c in sudo pacman systemctl paru flatpak hyprctl notify-send pkill pgrep; do
  [[ "$(limpio bash -c "command -v $c")" == "$T/bin/$c" ]] || { echo "MAL: «$c» no es el falso; no sigo"; exit 1; }
done
(cd "$T/dep" && limpio makepkg -f >"$T/dep.log" 2>&1) && cp "$T"/dep/*.pkg.tar.* "$T/repo-pacman/" &&
  repo-add -q "$T/repo-pacman/prueba.db.tar.gz" "$T"/repo-pacman/*.pkg.tar.zst >>"$T/dep.log" 2>&1 &&
  limpio pacman -Sy >>"$T/dep.log" 2>&1 || { cat "$T/dep.log"; echo "MAL: no pude armar el pacman de prueba"; exit 1; }

# Para «sin memoria»: el compilador se muere con SIGKILL, como cuando lo mata el kernel.
cat >"$T/rustc-matado" <<'EOF'
#!/usr/bin/env bash
[[ " $* " == *" --crate-name "* ]] && kill -9 $$
exec "$@"
EOF
chmod +x "$T/rustc-matado"

# --- «Publicar» una versión -------------------------------------------------------------------------------
P="$T/trabajo"
git init -q --bare -b main "$T/publicado.git"
git init -q -b main "$P"
git -C "$P" remote add origin "$T/publicado.git"
pkgbuild() { # NOMBRE VERSIÓN ARCH DEPENDS CUERPO
  mkdir -p "$P/packaging/$1"
  { printf 'pkgname=%s\npkgver=0.1.0\npkgrel=%s\narch=(%s)\ndepends=(%s)\noptions=(!debug !lto)\n' "$1" "$2" "'$3'" "$4"
    printf '%s\n' "$5"; } >"$P/packaging/$1/PKGBUILD"
}
publicar() { # N [roto] [script=vortex|vortex-5.1.9]
  local n="$1" roto="${2:-}" guion="${3:-vortex}" f error=""
  mkdir -p "$P/bin" "$P/install" "$P/config/hypr" "$P/config/terminal" "$P/rust/src"
  cp "$O/$guion" "$P/bin/vortex"
  chmod +x "$P/bin/vortex"
  # El lanzador y el programa de la misma versión: cada uno solo se entiende con el suyo.
  printf '#!/usr/bin/env bash\n# version %s\nexec "${VORTEX_RUST_BIN:-/usr/lib/vortex}/vortex-bench-rs" --v %s\n' "$n" "$n" >"$P/bin/vortex-bench"
  chmod +x "$P/bin/vortex-bench"
  for f in vortex-otaku vortex-onedrive vortex-camara vortex-exe; do
    printf '#!/usr/bin/env bash\nexit 0\n' >"$P/bin/$f"; chmod +x "$P/bin/$f"
  done
  echo '#!/usr/bin/env bash' >"$P/config/terminal/poner-saludo.sh"
  echo '#!/usr/bin/env bash' >"$P/install.sh"
  echo "VORTEX_VERSION=\"$n.0\"" >"$P/install/lib.sh"
  echo "-- version $n" >"$P/config/hypr/hyprland.lua"
  [[ -z "$roto" ]] || error='let _roto: u32 = "esto no compila";'
  printf '[package]\nname = "vortex-bench-rs"\nversion = "0.1.0"\nedition = "2021"\n[workspace]\n' >"$P/rust/Cargo.toml"
  printf 'version = 4\n\n[[package]]\nname = "vortex-bench-rs"\nversion = "0.1.0"\n' >"$P/rust/Cargo.lock"
  cat >"$P/rust/src/main.rs" <<EOF
fn main() {
    $error
    if std::env::args().nth(2).as_deref() != Some("$n") {
        eprintln!("no conozco eso");
        std::process::exit(2);
    }
    println!("vortex $n");
}
EOF
  # shellcheck disable=SC2016  # lo expande makepkg
  pkgbuild vortex-rust "$n" x86_64 "" '
prepare() {
  cd "$startdir/../../rust"
  if [[ "${FALLA:-}" == red ]]; then
    printf "[dependencies]\nfalta = { git = \"http://127.0.0.1:9/falta.git\" }\n" >>Cargo.toml
    cargo fetch
  else
    cargo fetch --locked
  fi
}
build() {
  cd "$startdir/../../rust"
  case "${FALLA:-}" in
    oom) export RUSTC_WRAPPER="$PRUEBA/rustc-matado" ;;
    disco) head -c 100000 /dev/zero >/dev/full ;;
    cortar) : >"$PRUEBA/compilando"; sleep "${DORMIR:-60}" ;;
  esac
  cargo build --release --frozen --target-dir "${VORTEX_CARGO_TARGET:-$srcdir}/vortex-rust"
}
package() {
  install -Dm755 "${VORTEX_CARGO_TARGET:-$srcdir}/vortex-rust/release/vortex-bench-rs" "$pkgdir/usr/lib/vortex/vortex-bench-rs"
}'
  local dep=""
  ((n > 1)) && dep=" 'dependencia-nueva'"
  pkgbuild vortex-shell "$n" any "'vortex-rust>=0.1.0-$n'$dep" \
    "package() { echo $n | install -Dm644 /dev/stdin \"\$pkgdir/usr/share/serpantinum/version\"; }"
  pkgbuild vortex-shop "$n" any "'vortex-rust>=0.1.0-$n'" \
    "package() { echo $n | install -Dm644 /dev/stdin \"\$pkgdir/usr/share/vortex-shop/version\"; }"
  git -C "$P" add -A
  git -C "$P" -c user.email=prueba@example.invalid -c user.name=prueba commit -qm "version $n${roto:+ rota}" || return 1
  git -C "$P" push -q -f origin main
}

# --- Instalar y actualizar ----------------------------------------------------------------------------------
# Una PC nueva con la versión N instalada (con el guion que se le diga).
pc_nueva() { # N guion
  chmod -R u+w "$T/repo" 2>/dev/null
  rm -rf "$T/repo" "$T/destino" "$T/casa/.local" "$T/casa/.cache" "$T/casa/.config/vortex" "$T/repo-mio"
  limpio pacman -Rdd --noconfirm vortex-rust vortex-shell vortex-shop dependencia-nueva >/dev/null 2>&1
  limpio pacman -Rdd --noconfirm vortex-rust vortex-shell vortex-shop >/dev/null 2>&1
  git -C "$P" checkout -q -B main && git -C "$P" reset -q --hard && git -C "$P" update-ref -d HEAD
  git -C "$P" read-tree --empty && git -C "$P" clean -qfdx
  publicar "$1" "" "$2" || return 1
  git clone -q "$T/publicado.git" "$T/repo"
  mkdir -p "$T/destino"
  cp "$T/repo/bin/vortex" "$T/destino/vortex"
  printf 'VERSION="%s.0"\nVORTEX_REPO="%s"\n' "$1" "$T/repo" >"$T/vortex-release"
  chmod -R a-w "$T/repo"   # como en la ISO: el código es de root
  echo "-- version 0" >"$T/casa/.config/hypr/hyprland.lua"
  FALLA="" actualizar >/dev/null 2>&1 || true
}
# «vortex actualizar» en una terminal, como la persona. Lo que sale queda en $T/salida.
actualizar() {
  rm -f "$T/compilando"
  limpio script -qec "$T/destino/vortex actualizar" "$T/terminal.log" </dev/null >/dev/null 2>&1
  local rc=$?
  sed 's/\r//g' "$T/terminal.log" >"$T/salida"
  return "$rc"
}
# Con Ctrl+C (o matando todo, como un apagón o el kernel sin memoria) cuando vortex-rust está compilando.
actualizar_y_cortar() { # ctrlc|matar
  rm -f "$T/compilando"
  # Lo que se lanza con «&» desde un guion ignora Ctrl+C: se le devuelve, como en una terminal.
  FALLA=cortar limpio env --default-signal=INT,QUIT script -qec "$T/destino/vortex actualizar" "$T/terminal.log" </dev/null >/dev/null 2>&1 &
  local pid=$! i
  for ((i = 0; i < 300; i++)); do [[ -e "$T/compilando" ]] && break; sleep 0.2; done
  sleep 1
  # Todo lo que cuelga de la actualización (el «script» de afuera y sus hijos).
  local -a hijos=("$pid")
  for ((i = 0; i < ${#hijos[@]}; i++)); do
    mapfile -t -O "${#hijos[@]}" hijos < <(ps -o pid= --ppid "${hijos[i]}" | tr -d ' ')
  done
  if [[ "$1" == ctrlc ]]; then
    # Lo que hace la terminal con Ctrl+C: SIGINT al grupo que está al frente (el de la compilación).
    local dormido
    for dormido in "${hijos[@]}"; do
      [[ "$(ps -o args= -p "$dormido" 2>/dev/null)" == "sleep 60" ]] || continue
      kill -INT -- "-$(ps -o pgid= -p "$dormido" | tr -d ' ')"
    done
  else
    # Cada uno con SIGKILL: nadie alcanza a limpiar nada.
    kill -9 "${hijos[@]}" 2>/dev/null
  fi
  for ((i = 0; i < 300; i++)); do kill -0 "$pid" 2>/dev/null || break; sleep 0.2; done
  kill -0 "$pid" 2>/dev/null && { kill -9 "${hijos[@]}" 2>/dev/null; echo "  (no terminó)"; }
  wait "$pid" 2>/dev/null
  sed 's/\r//g' "$T/terminal.log" >"$T/salida"
}

# --- Qué quedó ------------------------------------------------------------------------------------------------
pkg() { limpio pacman -Q "$1" 2>/dev/null | awk '{print $2}'; }
de() { cat "$T/raiz/usr/share/$1/version" 2>/dev/null; }
comando() { VORTEX_RUST_BIN="$T/raiz/usr/lib/vortex" "$T/destino/vortex-bench" 2>&1; }
completa() { # N: comandos, programa, barra, tienda y config de la versión N, y el comando funciona
  [[ "$(comando)" == "vortex $1" && "$(pkg vortex-rust)" == "0.1.0-$1" && "$(de serpantinum)" == "$1" &&
    "$(de vortex-shop)" == "$1" && "$(cat "$T/casa/.config/hypr/hyprland.lua")" == "-- version $1" ]] &&
    grep -qx "VERSION=\"$1.0\"" "$T/vortex-release"
}
que_quedo() { echo "      (comando: $(comando); rust $(pkg vortex-rust); barra $(de serpantinum); tienda $(de vortex-shop); código $(git -C "$T/repo" log -1 --format=%s))"; }
queda() { probar "$1" "completa $2"; completa "$2" || { que_quedo; tail -n 25 "$T/salida"; }; }
dice() { grep -qF -- "$1" "$T/salida"; }
revisar_avisos() {
  rm -f "$T/avisos.log"
  limpio "$T/destino/vortex" actualizaciones revisar >/dev/null 2>&1
  sleep 1
  [[ -s "$T/avisos.log" ]]
}

if [[ "$PARTE" != cortes ]]; then
echo "== Instalar la 1 y actualizar a la 2 cuando todo va bien"
pc_nueva 1 vortex
queda "la 1 quedó completa" 1
publicar 2
actualizar; rc=$?
probar "sale sin error" "((rc == 0))"
queda "queda la 2 completa" 2
probar "pacman trajo la dependencia nueva de la barra" "[[ -n \"\$(pkg dependencia-nueva)\" ]]"
actualizar; rc=$?
probar "otra vez seguida: sale sin error y no reconstruye nada" "((rc == 0)) && dice 'No había nada nuevo que instalar' && ! dice 'Finished making'"
queda "y sigue completa" 2

echo "== La 2 no compila (error en el código)"
pc_nueva 1 vortex
publicar 2 roto
actualizar; rc=$?
probar "sale con error" "((rc == 1))"
queda "sigue la 1 completa" 1
probar "lo dice en palabras" "dice 'tu PC sigue con la versión de antes (1.0)' && dice 'se instaló Vortexine'\''s OS 2.0' && dice 'no se pudo construir' && dice 'Qué hacer:'"
probar "no dice que ya tienes la 2" "! dice 'ya tienes Vortexine' && ! dice '1.0 → 2.0'"
probar "el aviso no insiste con lo mismo" "! revisar_avisos"
publicar 3 roto
probar "con otra versión publicada, sí avisa" "revisar_avisos"
actualizar
queda "otra rota: sigue la 1" 1
publicar 4
# git deja un candado vacío mientras hace su mantenimiento: no es código dañado (se bajaba todo otra vez).
chmod u+w "$T/repo/.git/objects" && rm -f "$T/repo/.git/objects/maintenance.lock" &&
  : >"$T/repo/.git/objects/maintenance.lock" && chmod a-w "$T/repo/.git/objects"
actualizar; rc=$?
probar "un candado de git no cuenta como código dañado" "! dice 'quedó dañado'"
probar "cuando sale la buena, se pone sola" "((rc == 0))"
queda "queda la 4 completa" 4

for caso in oom:memoria red:internet disco:disco; do
  falla="${caso%:*}" palabra="${caso#*:}"
  echo "== La 2 falla: $palabra"
  pc_nueva 1 vortex
  publicar 2
  FALLA="$falla" actualizar; rc=$?
  probar "sale con error" "((rc == 1))"
  queda "sigue la 1 completa" 1
  case "$falla" in
    oom) probar "el compilador sí murió con SIGKILL y lo dice" "dice 'SIGKILL' && dice 'se acabó la memoria'" ;;
    red) probar "sí falló al bajar la dependencia y lo dice" "dice '127.0.0.1' && dice 'falló internet'" ;;
    disco) probar "sí se llenó el disco y lo dice" "dice 'No space left' && dice 'no alcanzó el disco'" ;;
  esac
  actualizar; rc=$?
  probar "al reintentar sale bien" "((rc == 0))"
  queda "queda la 2 completa" 2
done

echo "== Ctrl+C mientras compila"
pc_nueva 1 vortex
publicar 2
actualizar_y_cortar ctrlc
queda "sigue la 1 completa" 1
probar "el código volvió a la 1" "[[ \"\$(git -C '$T/repo' log -1 --format=%s)\" == 'version 1' ]]"
probar "lo dice" "dice 'se detuvo antes de terminar' && dice 'sigue como estaba'"
actualizar
queda "al reintentar queda la 2" 2

echo "== Se apaga la PC (o mueren todos) mientras compila"
pc_nueva 1 vortex
publicar 2 ""
actualizar_y_cortar matar
queda "sigue la 1 completa (no se había puesto nada de la 2)" 1
FALLA=oom actualizar
queda "si al reintentar falla, sigue la 1" 1
probar "y el código vuelve a la 1" "[[ \"\$(git -C '$T/repo' log -1 --format=%s)\" == 'version 1' ]]"
actualizar
queda "y luego queda la 2" 2

echo "== Tu propia carpeta del código (install.sh), sin ser de root"
pc_nueva 1 vortex
: >"$T/repo-mio"; chmod -R u+w "$T/repo"
publicar 2 roto
actualizar
queda "sigue la 1 completa" 1

if [[ -s "$O/vortex-5.1.9" ]]; then
  echo "== La primera vez que llega el arreglo: PC con la 5.1.9 y la versión nueva no compila"
  pc_nueva 1 vortex-5.1.9
  publicar 2 roto
  actualizar
  queda "sigue la 1 completa" 1

  echo "== Lo que pasaba con la 5.1.9, y cómo se arregla solo"
  pc_nueva 1 vortex-5.1.9
  publicar 2 roto vortex-5.1.9
  actualizar
  probar "con la 5.1.9 quedaba a medias (comando nuevo sobre programa viejo)" "! completa 1 && ! completa 2 && [[ \"\$(comando)\" == *'no conozco'* ]]"
  # El arreglo llega, pero vortex-rust sigue sin compilar.
  publicar 3 roto
  actualizar
  queda "el que quedó a medias se empareja en la 1" 1
  publicar 4
  actualizar
  queda "y cuando ya compila, la 4" 4

  echo "== A medias de antes y ahora no hay memoria"
  pc_nueva 1 vortex-5.1.9
  publicar 2 roto vortex-5.1.9
  actualizar
  publicar 3 ""
  FALLA=oom actualizar
  queda "vuelve a la 1 completa" 1
else
  echo "== SE SALTA lo de la 5.1.9: este clon no tiene el commit $VIEJA"
fi
fi

if [[ -s "$O/vortex-5.2.0" ]]; then
  # Una PC con la 5.2.0 publicada, con sus ajustes y su config cambiados, y la versión nueva ya publicada.
  desde_520() {
    pc_nueva 1 vortex-5.2.0
    mkdir -p "$T/casa/.config/serpantinum"
    echo '{"mio": "no tocar"}' >"$T/casa/.config/serpantinum/settings.json"
    echo "-- lo mío" >>"$T/casa/.config/hypr/hyprland.lua"
    publicar 2
  }
  marca="$T/casa/.local/state/vortex/actualizando"
  echo "== Desde la 5.2.0 publicada"
  desde_520
  # No «completa 1»: desde_520 ya le puso «lo mío» a hyprland.lua.
  probar "la 5.2.0 de prueba quedó instalada" "[[ \"\$(comando)\" == 'vortex 1' && \"\$(pkg vortex-rust)\" == 0.1.0-1 ]]"
  actualizar; rc=$?
  probar "sale sin error" "((rc == 0))"
  queda "queda la nueva completa" 2
  probar "tus ajustes del shell no se tocan" "[[ \"\$(cat '$T/casa/.config/serpantinum/settings.json')\" == '{\"mio\": \"no tocar\"}' ]]"
  probar "tu hyprland.lua queda respaldado" "grep -rqx -- '-- lo mío' '$T'/casa/.config/vortex/respaldo-*/.config/hypr/hyprland.lua"

  for punto in git pacman-antes pacman-despues comandos version pacman-a-medias; do
    echo "== Se va la luz: $punto"
    desde_520
    rm -f "$T/cortado"
    CORTA="$punto" actualizar >/dev/null 2>&1
    probar "se cortó ahí" "[[ -e '$T/cortado' ]]"
    [[ ! -e "$marca" ]] || echo otro-arranque >"$marca" # al volver es otro arranque
    actualizar; rc=$?
    probar "al volver a correr sale bien" "((rc == 0))"
    ((rc == 0)) || tail -n 30 "$T/salida"
    queda "y queda la nueva completa" 2
    probar "sin candado de pacman colgado" "[[ ! -e '$T/raiz/var/lib/pacman/db.lck' ]]"
  done

  echo "== Otro programa tiene el candado de pacman"
  desde_520
  : >"$T/raiz/var/lib/pacman/db.lck"
  sleep 120 9<"$T/raiz/var/lib/pacman/db.lck" &
  dueno=$!
  actualizar; rc=$?
  probar "no empieza y lo dice" "((rc != 0)) && dice 'Otro programa sigue instalando' && dice 'vuelve a correr'"
  probar "el candado ajeno se queda" "[[ -e '$T/raiz/var/lib/pacman/db.lck' ]]"
  probar "comando y programa siguen de acuerdo" "[[ \"\$(comando)\" == 'vortex 1' && \"\$(pkg vortex-rust)\" == 0.1.0-1 ]]"
  kill "$dueno"; wait "$dueno" 2>/dev/null
  rm -f "$T/raiz/var/lib/pacman/db.lck"
  actualizar; rc=$?
  probar "cuando termina el otro, sale bien" "((rc == 0))"
  queda "y queda la nueva completa" 2

  # La equis de la ventana: la terminal desaparece y a lo que corre en ella le llega SIGHUP.
  cat >"$T/cerrar.py" <<'EOF'
import os, pty, select, sys, time
vortex, marca = sys.argv[1:]
pid, fd = pty.fork()
if pid == 0:
    os.execv("/usr/bin/bash", ["bash", "-c", f"'{vortex}' actualizar; read -r _"])
fin = time.time() + 120
while not os.path.exists(marca) and time.time() < fin:
    if select.select([fd], [], [], 0.2)[0]:
        try:
            os.read(fd, 4096)
        except OSError:
            break
if not os.path.exists(marca):
    sys.exit("la actualización nunca llegó al punto de cierre")
time.sleep(1)
os.close(fd)
os.waitpid(pid, 0)
EOF
  for punto in cortar lento-pacman; do
    echo "== Se cierra la ventana: $punto"
    desde_520
    rm -f "$T/compilando"
    FALLA="$punto" limpio python3 -I "$T/cerrar.py" "$T/destino/vortex" "$T/compilando"; rc=$?
    probar "se cerró a medias" "((rc == 0))"
    # Lo que siga trabajando después de cerrar tiene que acabarse solo.
    for ((i = 0; i < 150; i++)); do pgrep_ -f "$T/destino/vortex|$T/repo/bin/vortex" >/dev/null || break; sleep 0.2; done
    probar "no queda nada corriendo a escondidas" "! pgrep_ -f '$T/destino/vortex|$T/repo/bin/vortex' >/dev/null"
    probar "comando y programa siguen de acuerdo" "[[ \"\$(comando)\" == 'vortex 1' && \"\$(pkg vortex-rust)\" == 0.1.0-1 ]]"
    probar "el código volvió a la 1" "[[ \"\$(git -C '$T/repo' log -1 --format=%s)\" == 'version 1' ]]"
    actualizar; rc=$?
    probar "al volver a abrir sale bien" "((rc == 0))"
    ((rc == 0)) || tail -n 30 "$T/salida"
    queda "y queda la nueva completa" 2
  done

  echo "== Dos actualizaciones a la vez"
  desde_520
  rm -f "$T/compilando"
  FALLA=cortar DORMIR=15 limpio script -qec "$T/destino/vortex actualizar" "$T/primera.log" </dev/null >/dev/null 2>&1 &
  primera=$!
  for ((i = 0; i < 300; i++)); do [[ -e "$T/compilando" ]] && break; sleep 0.2; done
  limpio script -qec "$T/destino/vortex actualizar" "$T/segunda.log" </dev/null >/dev/null 2>&1; rc=$?
  probar "la segunda no hace nada y lo dice" "((rc != 0)) && grep -q 'Ya se está actualizando' '$T/segunda.log'"
  wait "$primera"
  queda "la primera termina bien" 2

  echo "== El repositorio de Vortexine's no responde"
  desde_520
  mv "$T/publicado.git" "$T/publicado.no"
  actualizar; rc=$?
  mv "$T/publicado.no" "$T/publicado.git"
  echo "      (salió con $rc)"; tail -n 20 "$T/salida" | sed 's/^/      | /'
  probar "lo dice y sale con error" "((rc == 1)) && dice 'No pude bajar lo nuevo'"
  queda "sigue la de antes completa" 1 >/dev/null 2>&1
  probar "comando y programa siguen de acuerdo" "[[ \"\$(comando)\" == 'vortex 1' ]]"
  actualizar
  queda "cuando vuelve, se actualiza" 2

  echo "== La firma de los paquetes del sistema no se puede comprobar"
  desde_520
  FALLA=firma actualizar; rc=$?
  probar "lo dice y sale con error" "((rc == 1)) && dice 'no se pudo comprobar su firma'"
  queda "lo de Vortexine's sí queda al día" 2

  echo "== Disco lleno al instalar los paquetes"
  desde_520
  FALLA=lleno-pacman actualizar; rc=$?
  probar "sale con error y lo dice" "((rc == 1)) && dice 'no alcanzó el disco'"
  probar "comando y programa siguen de acuerdo" "[[ \"\$(comando)\" == 'vortex 1' && \"\$(pkg vortex-rust)\" == 0.1.0-1 ]]"
  actualizar
  queda "con espacio, se actualiza" 2

  echo "== Disco lleno al copiar los comandos"
  desde_520
  FALLA=lleno-comandos actualizar; rc=$?
  probar "no dice que salió bien" "((rc == 1)) && dice 'Qué hacer:'"
  actualizar; rc=$?
  probar "con espacio, sale bien" "((rc == 0))"
  queda "y queda completa" 2

  echo "== Con un archivo del código cambiado por ti"
  desde_520
  chmod -R u+w "$T/repo"
  echo "# mío" >>"$T/repo/bin/vortex-otaku"
  chmod -R a-w "$T/repo"
  # Pregunta antes de guardar lo tuyo y poner lo oficial: se le contesta que sí.
  printf 's\n' | limpio script -qec "$T/destino/vortex actualizar" "$T/terminal.log" >/dev/null 2>&1; rc=$?
  sed 's/\r//g' "$T/terminal.log" >"$T/salida"
  probar "preguntó antes" "dice '¿Los guardo en un respaldo'"
  probar "sale bien" "((rc == 0))"
  queda "queda la nueva completa" 2
  probar "lo tuyo quedó guardado" "grep -rqx '# mío' '$T/casa/.local/share/vortex/cambios-apartados'"
else
  echo "== SE SALTA lo de la 5.2.0: este clon no tiene el commit $PUBLICADA"
fi

echo
if ((FALLOS)); then echo "$FALLOS fallos"; exit 1; fi
echo "Todo bien"
