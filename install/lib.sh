# shellcheck shell=bash
# Funciones comunes del instalador de Vortexine's OS.

# shellcheck disable=SC2034  # la usan los pasos que cargan lib.sh
VORTEX_VERSION="5.2.1"
VORTEX_DRY_RUN="${VORTEX_DRY_RUN:-0}"
VORTEX_SI="${VORTEX_SI:-0}"
VORTEX_LOG="${VORTEX_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/vortex/instalacion.log}"

if [[ -t 1 ]]; then
  C_AZUL=$'\e[1;34m' C_VERDE=$'\e[1;32m' C_AMARILLO=$'\e[1;33m' C_ROJO=$'\e[1;31m' C_GRIS=$'\e[2m' C_FIN=$'\e[0m'
else
  C_AZUL='' C_VERDE='' C_AMARILLO='' C_ROJO='' C_GRIS='' C_FIN=''
fi

mkdir -p "$(dirname "$VORTEX_LOG")"

_log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$VORTEX_LOG"; }
paso()  { _log "== $*"; printf '\n%s==> %s%s\n' "$C_AZUL" "$*" "$C_FIN"; }
info()  { _log "   $*"; printf '    %s\n' "$*"; }
bien()  { _log "ok $*"; printf '    %s✓ %s%s\n' "$C_VERDE" "$*" "$C_FIN"; }
aviso() { _log "!! $*"; printf '    %s! %s%s\n' "$C_AMARILLO" "$*" "$C_FIN" >&2; }
error() { _log "XX $*"; printf '%s✗ %s%s\n' "$C_ROJO" "$*" "$C_FIN" >&2; exit 1; }

# Ejecuta un comando, o solo lo muestra en modo de prueba (--prueba).
run() {
  _log "\$ $*"
  if [[ "$VORTEX_DRY_RUN" == 1 ]]; then
    printf '    %s$ %s%s\n' "$C_GRIS" "$*" "$C_FIN"
    return 0
  fi
  "$@"
}

# Como run, pero con sudo.
srun() { run sudo "$@"; }

# Escribe la entrada estándar en un archivo del sistema (con sudo).
escribir_sistema() {
  local destino="$1"
  local contenido
  contenido="$(cat)"
  _log "> $destino"
  if [[ "$VORTEX_DRY_RUN" == 1 ]]; then
    printf '    %s> %s%s\n' "$C_GRIS" "$destino" "$C_FIN"
    return 0
  fi
  # Al lado y luego de una vez (mv): con el disco lleno queda el de antes, nunca a medias.
  sudo install -Dm644 /dev/stdin "$destino.vortex-nuevo" <<<"$contenido" &&
    sudo mv -f -- "$destino.vortex-nuevo" "$destino" || { sudo rm -f -- "$destino.vortex-nuevo"; return 1; }
}

# Pregunta sí/no. Con --si, devuelve la respuesta por defecto.
preguntar() {
  local pregunta="$1" defecto="${2:-s}" r
  if [[ "$VORTEX_SI" == 1 || ! -t 0 ]]; then
    [[ "$defecto" == s ]]
    return
  fi
  local opciones="[S/n]"
  [[ "$defecto" == n ]] && opciones="[s/N]"
  read -r -p "    $pregunta $opciones " r
  r="${r:-$defecto}"
  [[ "${r,,}" == s* || "${r,,}" == y* ]]
}

tiene() { command -v "$1" >/dev/null 2>&1; }

# Lee una lista de paquetes (ignora comentarios y líneas vacías).
leer_paquetes() {
  sed -e 's/#.*//' -e 's/[[:space:]]*$//' "$1" | grep -v '^$'
}

# Los espejos a veces van atrasados y dan 404: se reintenta refrescando las bases de datos.
con_reintentos() {
  local intento
  for intento in 1 2 3; do
    "$@" && return 0
    [[ "$VORTEX_DRY_RUN" == 1 ]] && return 0
    aviso "Falló la descarga (intento $intento de 3). Reintento en 10 s…"
    sleep 10
    sudo pacman -Syy >/dev/null || true
  done
  return 1
}

# Marca como instalados «a propósito» los paquetes pedidos. Con --needed, pacman no cambia
# el motivo de instalación de uno que ya estaba como dependencia (p. ej. uv, que otro
# paquete AUR pide para compilar), y una limpieza de huérfanos lo borraría. Los grupos o
# nombres que no son un paquete instalado se ignoran.
marcar_explicitos() {
  local p
  for p in "$@"; do
    p="${p##*/}"   # quita el prefijo de repo («aur/quickshell-git»)
    srun pacman -D --asexplicit "$p" >/dev/null 2>&1 || true
  done
}

instalar_pacman() {
  (($#)) || return 0
  local pkgs
  mapfile -t pkgs < <(sin_variantes_instaladas "$@")
  ((${#pkgs[@]})) || return 0
  set -- "${pkgs[@]}"
  cambiar_jre_por_jdk "$@"
  con_reintentos srun pacman -S --needed --noconfirm "$@"
  marcar_explicitos "$@"
}

# jdk-openjdk ya trae el Java para correr programas y choca con jre-openjdk(-headless): con
# --noconfirm pacman contesta «no» a quitar el que choca y la instalación falla. Si se va a
# instalar el JDK y está el JRE de la misma versión, se cambia uno por otro (--ask 4: «sí» solo a
# quitar los paquetes en conflicto). Lo que use Java sigue funcionando: el JDK lo provee.
cambiar_jre_por_jdk() {
  local p hay=0
  for p in "$@"; do [[ "$p" == jdk-openjdk ]] && hay=1; done
  ((hay)) || return 0
  pacman -Qq jdk-openjdk >/dev/null 2>&1 && return 0
  pacman -Qq jre-openjdk >/dev/null 2>&1 || pacman -Qq jre-openjdk-headless >/dev/null 2>&1 || return 0
  info "Cambiando jre-openjdk por jdk-openjdk (el JDK trae el mismo Java y más)"
  con_reintentos srun pacman -S --needed --noconfirm --ask 4 jdk-openjdk
}

# Construye e instala uno de los paquetes propios (packaging/PAQUETE). Devuelve 1 si no se pudo.
#   --nocheck: las pruebas de cada paquete son para quien programa Vortex; aquí tardaban lo mismo que compilar
#     y una que dependiera de la máquina tumbaba la instalación («vortex actualizar» también se las salta).
#   Los reintentos compilan de a un archivo: con poca RAM, cargo se queda sin memoria con dos.
instalar_propio() {
  local p="$1" intento jobs=""
  if [[ "$VORTEX_DRY_RUN" == 1 ]]; then
    run makepkg -sif --noconfirm --nocheck "(en $VORTEX_DIR/packaging/$p)"
    return 0
  fi
  # Sin vortex-rust no se pueden instalar los que dependen de él: ni se intenta.
  if [[ " ${FALTAN_PROPIOS[*]} " == *" vortex-rust "* ]] && grep -q "'vortex-rust[>=']" "$VORTEX_DIR/packaging/$p/PKGBUILD"; then
    FALTAN_PROPIOS+=("$p")
    return 1
  fi
  (($(ram_mb) >= 6000)) || jobs=1
  for intento in 1 2 3; do
    if (cd "$VORTEX_DIR/packaging/$p" && { [[ -z "$jobs" ]] || export CARGO_BUILD_JOBS=$jobs; } \
      && makepkg -sif --noconfirm --nocheck); then
      limpiar_propio "$p"
      return 0
    fi
    ((intento < 3)) || break
    aviso "No se pudo instalar $p (intento $intento de 3). Reintento en 10 s…"
    jobs=1
    sleep 10
    sudo pacman -Syy >/dev/null || true
  done
  limpiar_propio "$p"
  FALTAN_PROPIOS+=("$p")
  return 1
}
FALTAN_PROPIOS=()   # los que no se pudieron instalar: install/90-final.sh lo dice al terminar
limpiar_propio() { rm -rf "$VORTEX_DIR/packaging/$1/"{pkg,src} "$VORTEX_DIR/packaging/$1/"*.pkg.tar.*; }

# El shell aunque falten piezas suyas ($@): se instala dándolas por puestas. Abre, bloquea y lanza apps; lo que
# hacían esas piezas no sirve hasta que «vortex actualizar» las construya (las busca y las instala solo).
instalar_shell_incompleto() {
  local p faltan=() hechos=()
  for p in "$@"; do faltan+=(--assume-installed "$p=9999"); done
  (
    cd "$VORTEX_DIR/packaging/vortex-shell" || exit 1
    makepkg -df --noconfirm --nocheck || exit 1
    mapfile -t hechos < <(makepkg --packagelist | grep -v -- '-debug-')
    con_reintentos sudo pacman -U --noconfirm "${faltan[@]}" "${hechos[@]}"
  ) || { limpiar_propio vortex-shell; return 1; }
  limpiar_propio vortex-shell
}

# --removemake: borra las dependencias de compilación al terminar de construir (cmake, meson,
# ninja, headers…), para no dejar cientos de MiB de herramientas que ya no hacen falta.
# Si ya tienes la app en otra variante (heroic-games-launcher en vez de -bin, foo-git...), se deja
# la tuya: con --noconfirm, pacman no quitaría la instalada y la instalación fallaría.
sin_variantes_instaladas() {
  local p base v
  for p in "$@"; do
    base="${p%-bin}"; base="${base%-git}"
    for v in "$base" "$base-bin" "$base-git"; do
      if [[ "$v" != "$p" ]] && pacman -Qq "$v" >/dev/null 2>&1; then
        info "Ya tienes $v: se queda (no se instala $p)" >&2
        continue 2
      fi
    done
    printf '%s\n' "$p"
  done
}

instalar_aur() {
  (($#)) || return 0
  local pkgs
  mapfile -t pkgs < <(sin_variantes_instaladas "$@")
  ((${#pkgs[@]})) || return 0
  set -- "${pkgs[@]}"
  con_reintentos run paru -S --needed --noconfirm --removemake "$@"
  marcar_explicitos "$@"
}

# Copia un archivo de config del usuario, guardando antes el que hubiera.
copiar_config() {
  local origen="$1" destino="$2"
  if [[ -e "$destino" ]] && ! cmp -s "$origen" "$destino"; then
    local respaldo
    respaldo="$VORTEX_RESPALDO/${destino#"$HOME"/}"
    run mkdir -p "$(dirname "$respaldo")"
    run cp -a "$destino" "$respaldo"
    info "respaldo: ~/${respaldo#"$HOME"/}"
  fi
  run install -Dm644 "$origen" "$destino"
}

# Qué hacer cuando un paso falla (install.sh lo dice junto al error).
pista_fallo() {
  local libre
  libre="$(df --output=avail -BM / 2>/dev/null | tail -n1 | tr -dc '0-9')"
  if [[ -n "$libre" ]] && ((libre < 1024)); then
    echo "Tu disco está casi lleno (${libre} MB libres): libera espacio"
  elif ! curl -fsS --max-time 8 -o /dev/null https://geo.mirror.pkgbuild.com 2>/dev/null \
    && ! curl -fsS --max-time 8 -o /dev/null https://mirror.cachyos.org 2>/dev/null; then
    echo "Parece que se cortó el internet: vuelve a conectarte (nmtui o iwctl)"
  else
    echo "Mira arriba el mensaje del comando que falló"
  fi
  echo "y vuelve a correr ./install.sh con las mismas opciones: lo que ya está no se rehace."
}

# ¿La entrada de systemd-boot $1 (de la partición $2) arranca linux-cachyos y tiene todos sus archivos? Con
# /boot lleno, pacman termina «bien» sin haber creado el initramfs, y ponerla por defecto no arrancaría.
entrada_sirve() {
  local entrada="$1" raiz="$2" clave ruta carpeta nucleo=0
  while read -r -u 3 clave ruta _; do
    [[ "$clave" == linux || "$clave" == initrd ]] || continue
    sudo test -s "$raiz/${ruta#/}" || return 1
    # Las de kernel-install no se llaman vmlinuz: son /<máquina>/<versión>-cachyos/linux.
    carpeta="${ruta%/linux}"
    [[ "$clave" == linux ]] && [[ "$ruta" == *vmlinuz-linux-cachyos* || ("$ruta" == */linux && "${carpeta##*/}" == *cachyos*) ]] && nucleo=1
  done 3< <(sudo cat "$entrada" 2>/dev/null)
  ((nucleo))
}

# ¿Hay en /boot un vmlinuz-linux-cachyos que no puso el pacman de este sistema? Es de otro CachyOS con la misma
# partición EFI: instalar el nuestro lo pisaría y ese sistema dejaría de arrancar.
cachyos_ajeno() {
  local k="${VORTEX_BOOT:-/boot}/vmlinuz-linux-cachyos"
  pacman -Qq linux-cachyos >/dev/null 2>&1 && return 1
  [[ -e "$k" ]] || sudo -n test -e "$k" 2>/dev/null
}

# Deja una entrada de systemd-boot con linux-cachyos como la de arranque.
entrada_cachyos() {
  # Las entradas están en la ESP o, si hay una partición XBOOTLDR, en esa.
  local raiz f entradas="" particion="" base="" nueva
  for raiz in "$(sudo bootctl -x 2>/dev/null || true)" "$(sudo bootctl -p 2>/dev/null || true)"; do
    [[ -n "$raiz" ]] || continue
    # Imagen unificada (UKI): systemd-boot la encuentra sola, sin archivo de entrada.
    while read -r -u 4 f; do
      if [[ "$f" == *cachyos*.efi ]] && sudo test -s "$raiz/EFI/Linux/$f"; then
        bien "systemd-boot ya tiene una imagen unificada con linux-cachyos"
        return 0
      fi
    done 4< <(sudo ls "$raiz/EFI/Linux" 2>/dev/null || true)
    while read -r -u 4 f; do
      # La entrada que crea esto mismo (vortex-os.conf) también cuenta: así es idempotente.
      if [[ "$f" == *cachyos* || "$f" == vortex-os.conf ]] && entrada_sirve "$raiz/loader/entries/$f" "$raiz"; then
        bien "systemd-boot ya tiene una entrada con linux-cachyos"
        [[ "$f" == vortex-os.conf ]] && { srun bootctl set-default vortex-os.conf || aviso "No pude ponerla por defecto: elígela al arrancar"; }
        return 0
      fi
      # La que se copia: una de Linux (no un memtest o un Windows escrito a mano).
      if [[ -z "$base" && "$f" != *fallback* && "$f" != vortex-os.conf ]] \
        && sudo cat "$raiz/loader/entries/$f" 2>/dev/null | grep -qE '^linux[[:space:]].*vmlinuz-linux'; then
        entradas="$raiz/loader/entries" particion="$raiz" base="$f"
      fi
    done 4< <(sudo ls "$raiz/loader/entries" 2>/dev/null || true)
  done
  if [[ -z "$base" ]]; then
    aviso "No encontré entradas de systemd-boot (¿imagen unificada?); agrega linux-cachyos a mano."
    return 0
  fi
  # Copia la entrada actual y le cambia el kernel por linux-cachyos.
  nueva="$(sudo cat "$entradas/$base" | sed -e "s/^title.*/title   Vortexine's OS/" \
    -e 's/vmlinuz-linux[^ ]*/vmlinuz-linux-cachyos/' \
    -e 's/initramfs-linux[^ ]*\.img/initramfs-linux-cachyos.img/')"
  # Con tee: la ESP es vfat y «install -m» puede fallar al cambiarle permisos. Al lado, se comprueba, se baja al
  # disco y se cambia de nombre: la vortex-os.conf de antes no se toca hasta que la nueva sirve entera.
  local tmp="$entradas/vortex-os.vortex"
  if ! run sudo tee "$tmp" >/dev/null <<<"$nueva"; then
    srun rm -f "$tmp"
    aviso "No pude escribir la entrada de arranque en $particion: tu PC sigue arrancando como antes."
    return 0
  fi
  if [[ "$VORTEX_DRY_RUN" != 1 ]] && ! entrada_sirve "$tmp" "$particion"; then
    srun rm -f "$tmp"
    aviso "Falta el kernel o el initramfs de linux-cachyos en $particion (¿partición llena?): tu PC sigue arrancando como antes."
    aviso "Libera espacio ahí, corre «sudo mkinitcpio -P» y vuelve a correr el instalador."
    return 0
  fi
  srun sync "$tmp"
  srun mv -f "$tmp" "$entradas/vortex-os.conf" || { srun rm -f "$tmp"; aviso "No pude poner la entrada de arranque en $particion"; return 0; }
  srun bootctl set-default vortex-os.conf
  bien "Entrada de systemd-boot «Vortexine's OS» creada"
}

# --- Detección de hardware ---

ram_mb() { awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo; }

es_laptop() { compgen -G '/sys/class/power_supply/BAT*' >/dev/null; }

tiene_bluetooth() { [[ -d /sys/class/bluetooth ]] && [[ -n "$(ls -A /sys/class/bluetooth 2>/dev/null)" ]]; }

gpus() { lspci -mm 2>/dev/null | grep -Ei '"(VGA|3D|Display)' || true; }
