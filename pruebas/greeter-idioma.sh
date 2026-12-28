#!/usr/bin/env bash
# La pantalla de inicio en el idioma del sistema (/etc/locale.conf), con textos.json al lado. Se abre de verdad
# (sway sin pantalla, sin greetd) con cada caso, también sin la tabla o con la tabla rota: siempre tiene que
# abrir, y entonces sale en español. Necesita quickshell, sway y grim; si falta alguno, se salta.
#
#   pruebas/greeter-idioma.sh [carpeta para las capturas]
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for c in quickshell sway grim dbus-run-session; do
  command -v "$c" >/dev/null || { echo "  --  falta $c: se salta"; exit 0; }
done
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-greeter.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FOTOS="${1:-$T/fotos}"
G="$AQUI/config/greeter"
mkdir -p "$T/home" "$T/rt" "$FOTOS"
chmod 700 "$T/rt"

# caso NOMBRE LOCALE TABLA(buena|sin|vacia|rota|rara)
caso() {
  local d="$T/$1"
  mkdir -p "$d"
  cp "$G/logo.svg" "$d/"
  # La copia de prueba lee lo de su carpeta y dice en el registro lo que va a enseñar.
  sed -e "s|dir: \"/usr/share/vortex/greeter\"|dir: \"$d\"|" -e "s|\"/etc/locale.conf\"|\"$d/locale.conf\"|" \
    -e 's|^    id: raiz$|    id: raiz\n    Component.onCompleted: console.log("DICE", tx("apagar", "Apagar") + "\|" + tx("contrasena", "Contraseña") + "\|" + Qt.locale(tx("locale", "es_MX")).toString(new Date(2026, 0, 4, 12), tx("fecha", "dddd, d \x27de\x27 MMMM")))|' \
    "$G/shell.qml" >"$d/shell.qml"
  [[ -z "$2" ]] || printf '%s\n' "$2" >"$d/locale.conf"
  case "$3" in
    buena) cp "$G/textos.json" "$d/" ;;
    vacia) : >"$d/textos.json" ;;
    rota) head -c 300 "$G/textos.json" >"$d/textos.json" ;;
    rara) echo '{"de":{"apagar":5,"contrasena":"","locale":"de_DE","fecha":null},"en":"x"}' >"$d/textos.json" ;;
  esac
  echo "$1" >>"$T/casos"
}
caso es "LANG=es_MX.UTF-8" buena
caso sin-locale "" buena
caso c "LANG=C.UTF-8" buena
caso en "LANG=en_US.UTF-8" buena
caso de 'LANG="de_DE.UTF-8"' buena
caso ru "LANG=ru_RU.UTF-8" buena
caso ar "LANG=ar_EG.UTF-8" buena
caso fa "LANG=fa_IR.UTF-8" buena
caso zh "LANG=zh_CN.UTF-8" buena
caso zh_tw "LANG=zh_TW.UTF-8" buena
caso ja "LANG=ja_JP.UTF-8" buena
caso hi "LANG=hi_IN.UTF-8" buena
caso ua "LANG=uk_UA.UTF-8" buena
caso sueco "LANG=sv_SE.UTF-8" buena
caso mensajes $'LANG=es_ES.UTF-8\nLC_MESSAGES=fr_FR.UTF-8' buena
caso sin-tabla "LANG=de_DE.UTF-8" sin
caso tabla-vacia "LANG=de_DE.UTF-8" vacia
caso tabla-rota "LANG=de_DE.UTF-8" rota
caso tabla-rara "LANG=de_DE.UTF-8" rara

cat >"$T/dentro.sh" <<'D'
while read -r n; do
  env -u LANG -u LC_ALL -u LC_MESSAGES quickshell -p "$T/$n/shell.qml" >"$T/$n/log" 2>&1 &
  pid=$!
  for i in $(seq 1 40); do sleep 0.5; grep -q DICE "$T/$n/log" && break; done
  sleep 2
  grim "$FOTOS/$n.png"
  kill $pid; wait $pid 2>/dev/null
done <"$T/casos"
swaymsg exit
D
printf 'output * resolution 1366x768\nexec bash %s/dentro.sh\n' "$T" >"$T/sway.conf"
env -u WAYLAND_DISPLAY -u DISPLAY T="$T" FOTOS="$FOTOS" HOME="$T/home" XDG_RUNTIME_DIR="$T/rt" \
  WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 \
  timeout 500 dbus-run-session sway -c "$T/sway.conf" >"$T/sway.log" 2>&1

fallos=0
dice() { sed -n 's/.*DICE //p' "$T/$1/log" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | head -n 1; }
espera() {
  local v; v="$(dice "$1")"
  # shellcheck disable=SC2053 # el segundo lleva comodines a propósito
  if [[ "$v" == $2 ]]; then echo "  ok  $1: $v"; else echo "  MAL $1: «$v» (esperaba $2)"; tail -n 5 "$T/$1/log"; fallos=1; fi
}
es='Apagar|Contraseña|domingo, 4 de enero'
for n in es sin-locale c sin-tabla tabla-vacia tabla-rota; do espera "$n" "$es"; done
espera tabla-rara 'Apagar|Contraseña|*'
espera en 'Shut down|Password|Sunday, January 4'
espera sueco 'Shut down|Password|Sunday, January 4'
espera de 'Herunterfahren|Passwort|Sonntag, 4. Januar'
espera ru 'Выключить|Пароль|*'
espera ua 'Вимкнути|Пароль|*'
espera mensajes 'Éteindre|Mot de passe|dimanche 4 janvier'
for n in ar fa zh zh_tw ja hi; do
  v="$(dice "$n")"
  [[ -n "$v" && "$v" != Apagar* ]] && echo "  ok  $n: $v" || { echo "  MAL $n: «$v»"; fallos=1; }
done
((fallos == 0)) && echo "Todo bien" || { echo "Hay fallos"; exit 1; }
