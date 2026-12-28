#!/usr/bin/env bash
# Portadas e imágenes de avisos: de internet solo lo público y con tope, del disco solo de carpetas normales.
# getent, curl e identify son de mentira: no sale nada a la red.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/vortex-portadas.XXXXXX")"
FUERA="$(mktemp -d /dev/shm/vortex-portadas.XXXXXX)"
trap 'rm -rf "$T" "$FUERA"' EXIT
FALLOS=0
bien() { printf '  ok  %s\n' "$*"; }
mal() { printf '  MAL %s\n' "$*"; FALLOS=$((FALLOS + 1)); }
mkdir -p "$T/bin" "$T/home" "$T/run"
printf '\x89PNG\r\n\x1a\nxxxx' >"$T/png"
cp "$T/png" "$T/home/portada.png"
cp "$T/png" "$FUERA/portada.png"
printf '<svg xmlns="http://www.w3.org/2000/svg"/>' >"$T/home/dibujo.svg"
cat >"$T/bin/getent" <<'F'
#!/bin/sh
case "$2" in
  publico.example) echo "93.184.216.34 STREAM" ;;
  doble.example) printf '2606:4700::1 STREAM\n34.1.2.3 STREAM\n' ;;
  casa.example) echo "192.168.1.1 STREAM" ;;
  [0-9]* | *:*) echo "$2 STREAM" ;;
esac
F
cat >"$T/bin/curl" <<F
#!/usr/bin/env bash
for a; do url="\$a"; done
echo "\$*" >>"$T/curl.log"
while [[ \$# -gt 0 ]]; do [[ \$1 == -o ]] && dest=\$2; shift; done
case "\$url" in
  */salta) printf '302 http://127.0.0.1/secreto' ;;
  *) cp "$T/png" "\$dest"; printf '200 ' ;;
esac
F
printf '#!/bin/sh\nfor a; do f="$a"; done\necho "$f" >>"%s/identify.log"\necho 500x500\n' "$T" >"$T/bin/identify"
printf '#!/bin/sh\nexit 1\n' >"$T/bin/convert"
cp "$T/bin/convert" "$T/bin/wpctl"
cp "$T/bin/convert" "$T/bin/ffmpeg"
chmod +x "$T/bin/"*
n=0
pedir() { # URL -> deja en ART la portada que se mostraría
  n=$((n + 1))
  : >"$T/curl.log"
  : >"$T/identify.log"
  ART="$(env PATH="$T/bin:$PATH" HOME="$T/home" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" \
    bash "$AQUI/shell/src/quickshell/media/art_fetch.sh" p "$1" "t$n" a 2>/dev/null | jq -r .artUrl)"
}
for u in http://192.168.1.1/x.png http://127.0.0.1:8080/x.png 'http://[::1]/x.png' https://casa.example/x.png \
  http://usuario@10.0.0.1/x.png; do
  pedir "$u"
  [[ -z "$ART" && ! -s "$T/curl.log" ]] && bien "no pide $u" || mal "pidió $u ($ART)"
done
pedir https://publico.example/x.png
[[ -n "$ART" ]] && grep -q -- '--max-filesize' "$T/curl.log" && bien "una portada pública se ve, con tope" || mal "no bajó la pública"
pedir https://doble.example/x.png
grep -q -- '--resolve doble.example:443:\[2606:4700::1\],34.1.2.3 ' "$T/curl.log" && bien "con IPv6 e IPv4, curl puede probar las dos" ||
  mal "solo fijó una dirección: $(cat "$T/curl.log")"
pedir https://publico.example/salta
[[ -z "$ART" ]] && ! grep -q '127.0.0.1/secreto' "$T/curl.log" && bien "no sigue una redirección a esta PC" || mal "siguió la redirección"
pedir "file://$T/home/portada.png"
[[ -n "$ART" ]] && bien "un archivo de tu carpeta se ve" || mal "no mostró el de tu carpeta"
pedir "file://$FUERA/portada.png"
[[ -z "$ART" ]] && bien "uno fuera de las carpetas normales no" || mal "leyó fuera: $ART"
pedir "file://$T/home/dibujo.svg"
[[ -z "$ART" && ! -s "$T/identify.log" ]] && bien "lo que no empieza como imagen no llega a ImageMagick" || mal "llegó el svg"

sed '/^\.pragma/d' "$AQUI/shell/src/quickshell/reusables/Imagen.js" >"$T/imagen.js"
cat >>"$T/imagen.js" <<'F'
const no = ["http://192.168.1.1/a.png", "https://example.com/a.png", "ftp://h/a", "/dev/zero", "file:///proc/self/mem",
    "image://icon//dev/zero", "/tmp/../dev/zero", "data:image/png;base64,AA"];
const si = ["/home/u/a.png", "file:///tmp/a.png", "image://qsimage/3", "firefox", "org.gnome.Nautilus", "weather-kind-rain"];
for (const u of no) if (segura(u) !== "") { console.log("  MAL dejó pasar " + u); process.exitCode = 1; }
for (const u of si) if (segura(u) !== u) { console.log("  MAL quitó " + u); process.exitCode = 1; }
if (!process.exitCode) console.log("  ok  imágenes de avisos: pasan las de siempre y no las de la red ni /dev");
F
node "$T/imagen.js" || FALLOS=$((FALLOS + 1))
((FALLOS == 0)) && echo "Todo bien" || { echo "$FALLOS MAL"; exit 1; }
