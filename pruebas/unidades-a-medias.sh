#!/usr/bin/env bash
# Disco lleno o corte mientras «vortex actualizar» (o el inicio de sesión) escribe las unidades de systemd o la
# lista de servidores: nada queda vacío ni a medias, y al volver a correrlo se termina. Todo en una carpeta
# temporal: systemctl, sudo y lo demás son falsos.
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
FALLOS=0
probar() { if eval "$2"; then printf '  ok  %s\n' "$1"; else printf '  MAL %s\n' "$1"; FALLOS=$((FALLOS + 1)); fi; }

mkdir -p "$T/bin" "$T/bt"
for c in systemctl vortex-limpieza vortex-disco vortex-utiles vortex-restore vortex-bt-agente xdg-user-dir setsid; do
  printf '#!/usr/bin/env bash\necho "%s $*" >>"%s/llamadas" 2>/dev/null\nexit 0\n' "$c" "$T" >"$T/bin/$c"
  chmod +x "$T/bin/$c"
done
for f in unidad por_encender encender_pendientes limpieza_semanal_al_iniciar disco_salud_al_iniciar utiles_al_iniciar restore_unidades restore_al_iniciar \
  avisos_unidades bt_agente_al_iniciar; do
  sed -n "/^$f() {/,/^}/p" "$AQUI/bin/vortex"
done >"$T/funciones.sh"

UNIDADES="$T/config/systemd/user"
correr() { # LÍMITE FUNCIÓN
  (
    export PATH="$T/bin:$PATH" XDG_CONFIG_HOME="$T/config" HOME="$T/casa" CONF="$T/config/vortex" AVISOS_ESTADO="$T/config/estado"
    mkdir -p "$HOME/Descargas"
    set -e
    . "$T/funciones.sh"
    # Sin Bluetooth en la máquina de la prueba, el agente se quitaría: se finge que hay uno.
    ls() { if [[ "$*" == *"/sys/class/bluetooth"* ]]; then echo hci0; else command ls "$@"; fi; }
    trap '' XFSZ
    ulimit -f "$1"
    "$2"
  ) >/dev/null 2>&1
}
vacias() { find "$UNIDADES" -type f -empty 2>/dev/null | wc -l; }

for f in limpieza_semanal_al_iniciar disco_salud_al_iniciar utiles_al_iniciar restore_al_iniciar avisos_unidades \
  bt_agente_al_iniciar; do
  rm -rf "$T/config" "$T/llamadas"
  echo "== $f con el disco lleno"
  correr 0 "$f"
  probar "no deja unidades vacías" "(($(vacias) == 0))"
  correr unlimited "$f"
  probar "al reintentar quedan completas" \
    "compgen -G '$UNIDADES/*.*' >/dev/null && (($(vacias) == 0)) && ! compgen -G '$UNIDADES/*.nuevo' >/dev/null"
done

echo "== Una unidad que ya quedó vacía (de antes) se vuelve a escribir"
rm -rf "$T/config"; mkdir -p "$UNIDADES"; : >"$UNIDADES/vortex-limpieza.timer"
correr unlimited limpieza_semanal_al_iniciar
probar "el temporizador quedó escrito" "grep -q OnCalendar=weekly '$UNIDADES/vortex-limpieza.timer'"

echo "== Una que enmascaraste tú se queda como está"
rm -rf "$T/config"; mkdir -p "$UNIDADES"; ln -s /dev/null "$UNIDADES/vortex-limpieza.timer"
correr unlimited limpieza_semanal_al_iniciar
probar "sigue enmascarada" "[[ \"\$(readlink '$UNIDADES/vortex-limpieza.timer')\" == /dev/null ]]"

echo "== Un corte entre escribir y encender: la siguiente vez se enciende"
for par in limpieza_semanal_al_iniciar:vortex-limpieza.timer disco_salud_al_iniciar:vortex-disco-salud.timer \
  restore_al_iniciar:vortex-restore.timer utiles_al_iniciar:vortex-conteo.timer utiles_al_iniciar:vortex-descargas.path \
  utiles_al_iniciar:vortex-firmware.timer bt_agente_al_iniciar:vortex-bt-agente.service; do
  f="${par%:*}" u="${par#*:}"
  rm -rf "$T/config"
  # «enable» no llega a hacerse (se cortó ahí).
  printf '#!/usr/bin/env bash\n[[ " $* " != *" enable "* ]]\n' >"$T/bin/systemctl"
  correr unlimited "$f"
  printf '#!/usr/bin/env bash\necho "systemctl $*" >>"%s/llamadas"\n' "$T" >"$T/bin/systemctl"
  rm -f "$T/llamadas"
  correr unlimited "$f"
  probar "$u se enciende al volver a correr" "grep -q 'enable --now $u' '$T/llamadas'"
  # Ya encendida, la apagas tú: no se vuelve a encender.
  rm -f "$T/llamadas"
  correr unlimited "$f"
  probar "$u: si la apagaste, se queda apagada" "! grep -q 'enable .*$u' '$T/llamadas' 2>/dev/null"
done

echo "== La lista de servidores de pacman, con el disco lleno"
mkdir -p "$T/pacman.d"
printf 'Server = https://otro.ejemplo/repo/$arch/$repo\n' >"$T/pacman.d/cachyos-mirrorlist"
cp "$T/pacman.d/cachyos-mirrorlist" "$T/lista-antes"
printf '#!/usr/bin/env bash\nexit 0\n' >"$T/bin/cachyos-rate-mirrors"
# tee como el de verdad: primero vacía el archivo y luego no puede escribir.
printf '#!/usr/bin/env bash\n[[ "$1" != tee ]] || { : >"$2"; exit 1; }\nexec "$@"\n' >"$T/bin/sudo"
chmod +x "$T/bin/sudo" "$T/bin/cachyos-rate-mirrors"
sed -n '/^espejos_cercanos() {/,/^}/p' "$AQUI/bin/vortex" | sed "s|/etc/pacman.d/|$T/pacman.d/|g" >"$T/espejos.sh"
(
  export PATH="$T/bin:$PATH" AVISOS_ESTADO="$T/estado"
  aviso() { :; }
  . "$T/espejos.sh"
  espejos_cercanos
) >/dev/null 2>&1
probar "la lista de antes sigue entera" "cmp -s '$T/pacman.d/cachyos-mirrorlist' '$T/lista-antes'"

((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS MAL"; exit 1; }
