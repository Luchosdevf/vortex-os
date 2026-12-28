#!/usr/bin/env bash
# Con el disco lleno, lo que el shell guarda (recordatorios, cuentas, la nota rápida…) no se pierde en silencio: avisa
# una vez, lo escrito sigue en memoria y se guarda en cuanto hay sitio. Shell de verdad (sway sin pantalla) con la
# casa en un tmpfs chico que se llena. Necesita root (monta el tmpfs en un espacio de montaje aparte), quickshell,
# sway, wtype y grim; si falta algo, se salta esa parte. La revisión del código corre siempre.
#
#   pruebas/disco-lleno-shell.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
Q="$AQUI/shell/src/quickshell"
fallos=0

# Cada FileView que guarda algo de la persona tiene su aviso. Los de la lista son estado o caché: callados.
python3 -I - "$Q" <<'P' || fallos=1
import re, sys, pathlib
raiz = pathlib.Path(sys.argv[1])
callados = {"currentWidgetFile", "modeFileWriter", "videoModeFile", "videoBackendFile", "audioPrefsWriter",
            "geometryVideoFile", "geometryFile", "lastTabWatcher", "searchCacheFile", "elegidaArchivo", "ratesFile",
            "saveLyricsProcess", "stateFileWriter", "searchStateFile", "cacheSaveProcess",
            "GovAlerts.qml:stateFile", "WeatherAlerts.qml:stateFile", "Calculator.qml:stateFile"}
malos = []
for f in sorted(raiz.rglob("*.qml")):
    t = f.read_text()
    for nombre in sorted(set(re.findall(r"\b(\w+)\.setText\(", t))):
        if nombre in callados or f"{f.name}:{nombre}" in callados:
            continue
        m = re.search(rf"(?:id: {nombre}\n|property FileView {nombre}: FileView \{{\n)", t)
        if not m:
            continue   # no es un FileView de este archivo
        # el bloque del FileView: hasta que se cierran sus llaves
        nivel, i = 1, m.end()
        while nivel and i < len(t):
            nivel += {"{": 1, "}": -1}.get(t[i], 0)
            i += 1
        bloque = t[m.end():i]
        if "onSaveFailed" not in bloque or not re.search(r"revisarGuardado|estaEnDisco", bloque):
            malos.append(f"{f.relative_to(raiz)}: {nombre}")
print("  ok  todo FileView con datos de la persona avisa si no guarda" if not malos else f"  MAL sin onSaveFailed: {malos}")
sys.exit(bool(malos))
P

# «vortex» no reinicia el shell mientras tenga cosas solo en memoria.
reinicio() { # con_señal -> lo que hizo
  local d; d="$(mktemp -d)"; mkdir -p "$d/serpantinum"; [[ $1 == 1 ]] && : >"$d/serpantinum/sin-guardar"
  XDG_RUNTIME_DIR="$d" bash -c "$(sed -n '/^reiniciar_shell() {/,/^}/p' "$AQUI/bin/vortex")"'
    recargar_hyprland_si_fallo() { :; }; pgrep() { :; }; hypr_corriendo() { :; }; nvidia_desfasado() { return 1; }
    shell_qml_activo() { :; }; hypr() { echo REINICIO; }
    reiniciar_shell' 2>&1
  rm -rf "$d"
}
if [[ "$(reinicio 1)" == *"no reinicié el shell"* && "$(reinicio 1)" != *REINICIO* && "$(reinicio 0)" == *"reinicié el shell para"* ]]; then
  echo "  ok  con cosas sin guardar no se reinicia el shell, y se dice por qué"
else
  echo "  MAL vortex reinicia el shell aunque se pierda lo que no se guardó"; fallos=1
fi

# Con la pantalla bloqueada, «vortex actualizar» espera a que desbloquees: reiniciar el shell se lleva el bloqueo.
bloqueo() { # función, bloqueado(0/1) -> lo que hizo
  local d; d="$(mktemp -d)"; mkdir -p "$d/serpantinum/lock"; [[ $2 == 1 ]] && : >"$d/serpantinum/lock/locked"
  XDG_RUNTIME_DIR="$d" VORTEX_ESPERA_BLOQUEO=0.2 VORTEX_DIR=/nada timeout 20 bash -c "$(sed -n '/^shell_bloqueado() {/p; /^reiniciar_shell_actualizado() {/,/^}/p; /^reiniciar_al_desbloquear() {/,/^}/p' "$AQUI/bin/vortex")"'
    bien() { echo "$*"; }; pgrep() { cat "$XDG_RUNTIME_DIR/pid" 2>/dev/null || echo 7; }; setsid() { echo "DESPUES ${*: -1}" >"$XDG_RUNTIME_DIR/despues"; }
    reiniciar_shell() { [[ -e "$XDG_RUNTIME_DIR/serpantinum/lock/locked" ]] && echo CON_BLOQUEO; echo REINICIO; }
    case "$2" in
      abre) (sleep 0.6; rm "$XDG_RUNTIME_DIR/serpantinum/lock/locked") & ;;
      otro) (sleep 0.6; echo 8 >"$XDG_RUNTIME_DIR/pid"; rm "$XDG_RUNTIME_DIR/serpantinum/lock/locked") & ;;
    esac
    "$1"; wait; cat "$XDG_RUNTIME_DIR/despues" 2>/dev/null' _ "$1" "${3:-}" 2>/dev/null
  rm -rf "$d"
}
if [[ "$(bloqueo reiniciar_shell_actualizado 0)" == REINICIO && "$(bloqueo reiniciar_shell_actualizado 1)" == *"DESPUES --al-desbloquear"* &&
  "$(bloqueo reiniciar_shell_actualizado 1)" != *REINICIO* && "$(bloqueo reiniciar_al_desbloquear 1 abre)" == REINICIO &&
  -z "$(bloqueo reiniciar_al_desbloquear 1 otro)" ]]; then
  echo "  ok  bloqueada, la actualización reinicia el shell hasta que la desbloqueas (y no dos veces)"
else
  echo "  MAL la actualización reinicia el shell con la pantalla bloqueada"; fallos=1
fi

terminar() { ((fallos == 0)) && echo "Todo bien" || { echo "Hay fallos"; exit 1; }; exit 0; }
for c in quickshell sway wtype grim jq dbus-run-session unshare mount; do
  command -v "$c" >/dev/null || { echo "  --  falta $c: no se abre el shell"; terminar; }
done
((EUID == 0)) || { echo "  --  sin root no se monta el tmpfs: no se abre el shell"; terminar; }
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-lleno.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home" "$T/rt"
chmod 700 "$T/rt"
cp -R "$AQUI/shell/src" "$T/src"
# Una puerta de prueba en la copia: agrega cosas como lo harían los paneles.
python3 -I - "$T/src/quickshell/Shell.qml" <<'P'
import sys
p = sys.argv[1]
t = open(p).read().rstrip()
assert t.endswith("}")
t = t[:-1] + '''
    IpcHandler {
        target: "prueba"
        function agregar(x: string): void {
            Recordar.agregar(Date.now() + 86400000, "r-" + x);
            Cuentas.agregar("c-" + x, "2030-01-01");
            Estudio.minutosEstudio = x === "lleno" ? 40 : 30;
            Estudio.guardar();
        }
        function ajuste(v: string): void { Config.setSetting("pruebaDisco", v); }
        function cuantos(): string { return Recordar.lista.length + " " + Cuentas.lista.length + " " + Estudio.minutosEstudio; }
    }
}
'''
open(p, "w").write(t)
P
# El reintento, que en la copia no tarde 20 s.
sed -i 's/interval: 20000\( \/\/.*\)\?$/interval: 1500/' "$T/src/quickshell/singletons/system/Config.qml"
printf '#!/bin/sh\necho "$*" >>"%s/avisos"\n' "$T" >"$T/bin/notify-send"
chmod +x "$T/bin/notify-send"

cat >"$T/dentro.sh" <<'D'
S="$SERPANTINUM_DIR/quickshell/Shell.qml"
quickshell -p "$S" >"$T/qs.log" 2>&1 &
pid=$!
sleep 7
ipc() { quickshell -p "$S" ipc call "$@"; }
dice() { echo "$1 $2"; }
comprueba() { if eval "$2"; then echo "ok $1"; else echo "MAL $1"; fi; }
avisos() { grep -c "Couldn't save\|No se pudo guardar" "$T/avisos" 2>/dev/null || true; }
L="$HOME/.local/state/serpantinum"
# Primero con sitio; el panel de la nota se abre una vez para que exista.
ipc prueba agregar antes; ipc prueba ajuste uno; sleep 2
J="$HOME/.config/serpantinum/settings.json"
ipc main handleCommand open notas ""; sleep 3; wtype -s 300 "apunte"; sleep 2
ipc main handleCommand close notas ""; sleep 2
N="$(grep -rl apunte "$HOME" 2>/dev/null | head -n 1)"
comprueba "con sitio, todo se guarda" 'grep -q r-antes "$L/recordatorios/lista.json" && grep -q c-antes "$L/cuentas/lista.json" && [ -n "$N" ]'
: >"$T/avisos"
# Lleno.
dd if=/dev/zero of="$HOME/relleno" bs=4k 2>/dev/null
ipc prueba agregar lleno; ipc prueba ajuste dos; sleep 3
comprueba "lleno: se dice que los ajustes no se guardaron" 'grep -q "settings couldn.t be saved" "$T/avisos"'
comprueba "lleno: settings.json sigue entero, con lo de antes" 'jq -e ".pruebaDisco == \"uno\"" "$J" >/dev/null'
comprueba "lleno: un aviso, no uno por archivo ($(avisos))" '[ "$(avisos)" = 1 ]'
comprueba "lleno: el archivo de antes sigue entero" 'grep -q r-antes "$L/recordatorios/lista.json" && ! grep -q r-lleno "$L/recordatorios/lista.json"'
comprueba "lleno: lo nuevo sigue en memoria ($(ipc prueba cuantos))" '[ "$(ipc prueba cuantos)" = "2 2 40" ]'
ipc main handleCommand open notas ""; sleep 3; wtype -s 300 " nuevo"; sleep 2
ipc main handleCommand close notas ""; sleep 2
ipc main handleCommand open notas ""; sleep 3; grim "$T/nota-llena.png"
ipc main handleCommand close notas ""; sleep 2
comprueba "lleno: queda la señal de que hay cosas solo en memoria" '[ -e "$XDG_RUNTIME_DIR/serpantinum/sin-guardar" ]'
comprueba "lleno: la nota no quedó en el disco" '! grep -q nuevo "$N"'
# Con sitio otra vez.
rm -f "$HOME/relleno"
sleep 4
comprueba "con sitio, el ajuste que no cupo se guarda solo" 'jq -e ".pruebaDisco == \"dos\"" "$J" >/dev/null'
comprueba "con sitio y todo guardado, la señal se quita" '[ ! -e "$XDG_RUNTIME_DIR/serpantinum/sin-guardar" ]'
comprueba "con sitio, se guarda solo lo que no cupo, sin tocar nada" 'grep -q r-lleno "$L/recordatorios/lista.json" && grep -q c-lleno "$L/cuentas/lista.json"'
: >"$T/avisos"
for i in $(seq 8); do ipc prueba agregar "rafaga$i" >/dev/null; done; sleep 3
comprueba "guardar muchas veces seguidas no es una falla ($(avisos))" '[ "$(avisos)" = 0 ] && grep -q r-rafaga8 "$L/recordatorios/lista.json"'
ipc main handleCommand open notas ""; sleep 3
ipc main handleCommand close notas ""; sleep 2
comprueba "con sitio, la nota escrita con el disco lleno llega al disco" 'grep -q "apunte nuevo" "$N"'
ipc prueba agregar despues; sleep 3
comprueba "con sitio, los recordatorios y cuentas guardan también lo del disco lleno" 'grep -q r-lleno "$L/recordatorios/lista.json" && grep -q c-lleno "$L/cuentas/lista.json"'
# Arrancar con el disco lleno no estropea la copia sana de los ajustes.
kill $pid; sleep 2
R="$J.respaldo"
# Ajustes de más de un bloque del disco, y una copia chica de antes.
quickshell -p "$S" >"$T/qs1.log" 2>&1 &
pid=$!
sleep 7
ipc prueba ajuste "$(printf 'x%.0s' $(seq 9000))"; sleep 3
kill $pid; sleep 2
printf '{"pruebaDisco": "copia"}\n' >"$R"
dd if=/dev/zero of="$HOME/relleno" bs=4k 2>/dev/null
quickshell -p "$S" >"$T/qs2.log" 2>&1 &
pid=$!
sleep 7
comprueba "al arrancar con el disco lleno, la copia de los ajustes sigue entera" 'jq -e ".pruebaDisco" "$R" >/dev/null'
rm -f "$HOME/relleno"
kill $pid
swaymsg exit
D
printf 'output * resolution 1366x768\nexec bash %s/dentro.sh >%s/salida 2>&1\n' "$T" "$T" >"$T/sway.conf"
cat >"$T/montado.sh" <<'M'
mount -t tmpfs -o size=4m tmpfs "$T/home" || exit 1
mkdir -p "$T/home/.local/state/serpantinum"
touch "$T/home/.local/state/serpantinum/first_launch.done"
dbus-run-session sway -c "$T/sway.conf"
umount "$T/home"
M
# Dentro de un chroot no se puede cambiar la propagación (y ahí no hace falta: el montaje se quita al salir).
PROPAGA=()
unshare -m true 2>/dev/null || PROPAGA=(--propagation unchanged)
env -u WAYLAND_DISPLAY -u DISPLAY T="$T" SERPANTINUM_DIR="$T/src" HOME="$T/home" XDG_RUNTIME_DIR="$T/rt" PATH="$T/bin:$PATH" \
  WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 LANG=C.UTF-8 \
  timeout 300 unshare -m "${PROPAGA[@]}" bash "$T/montado.sh" >"$T/sway.log" 2>&1
grep -E '^(ok|MAL)' "$T/salida" | sed 's/^/  /'
[[ -s "$T/salida" ]] && ! grep -q '^MAL' "$T/salida" || { fallos=1; tail -n 15 "$T/sway.log" "$T/qs.log" 2>/dev/null; }
[[ -z "${FOTOS:-}" ]] || cp "$T"/*.png "$T"/qs.log "$T"/salida "$FOTOS/" 2>/dev/null
terminar
