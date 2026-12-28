#!/usr/bin/env bash
# El instalador con Windows: si hay una partición con BitLocker, la página «Tu disco» avisa de la clave de
# recuperación antes de tocar nada; «junto a» recuerda apagar Windows del todo, y si la instalación falla porque
# quedó hibernado (Inicio rápido), dice qué hacer. Sin discos de verdad.
# Uso: bash pruebas/disco-windows.sh
set -u
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mal=0
bien() { echo "  ok   $1"; }
falla() { echo "  MAL  $1"; mal=1; }
S="$AQUI/iso/airootfs/usr/local/bin/vortex-instalador"

# shellcheck source=/dev/null
source <(sed -n '/^hay_bitlocker()/,/^}/p; /^consejo()/,/^}/p' "$S")
cat >"$T/lsblk" <<F
#!/bin/sh
case "\$*" in
  *NAME,TRAN*) echo "nvme0n1 nvme"; echo "sda usb" ;;
  */dev/nvme0n1) echo; cat "$T/fs" ;;
  */dev/sda) echo BitLocker ;;
esac
F
chmod +x "$T/lsblk"
mira() { printf '%s\n' "$@" >"$T/fs"; VORTEX_LSBLK="$T/lsblk" hay_bitlocker 2>/dev/null; }
mira vfat ntfs && falla "sin BitLocker (la USB no cuenta) no avisa" || bien "sin BitLocker (la USB no cuenta) no avisa"
mira vfat BitLocker && bien "con BitLocker en un NVMe, lo ve" || falla "no vio el BitLocker"

for r in 'ERROR: Windows is hibernated, refused to mount.' 'NTFS is scheduled for check. Run chkdsk' \
         'ERROR: Volume is scheduled for check.'; do
  grep -q 'Inicio rápido' <<<"$(consejo "$r" 2>/dev/null)" && bien "fallo «$r»: dice lo del Inicio rápido" || falla "fallo «$r»: no lo explica"
done
grep -q 'Inicio rápido' <<<"$(consejo 'failed retrieving file' 2>/dev/null)" && falla "un fallo de internet no habla de Windows" || bien "un fallo de internet no habla de Windows"

if command -v qml6 >/dev/null; then
  cp "$AQUI/iso/airootfs/etc/calamares/branding/vortex/vortex-disco.qml" "$T/"
  cat >"$T/probar.qml" <<'F'
import QtQuick
import QtQuick.Window
Window {
    id: v; width: 860; height: 580; visible: true
    function textos(o) { let t = o.text !== undefined && o.visible ? o.text + "\n" : ""; for (const h of o.children) t += textos(h); return t }
    Loader { id: l; anchors.fill: parent; source: Qt.resolvedUrl("vortex-disco.qml") }
    Timer { interval: 600; running: true; onTriggered: {
        for (const caso of [["alongside", false], ["alongside", true], ["replace", true], ["erase", true]]) {
            l.item.eleccion = caso[0]; l.item.leido = true; l.item.conBitlocker = caso[1];
            console.log("CASO " + caso[0] + " " + caso[1] + " " + textos(l.item).split("\n").join(" "));
        }
        Qt.quit();
    } }
}
F
  (cd "$T" && env -u WAYLAND_DISPLAY LC_ALL=C.UTF-8 QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 timeout 30 qml6 probar.qml >"$T/qml.out" 2>&1)
  linea() { grep -F "CASO $1 " "$T/qml.out"; }
  grep -q 'Inicio rápido' <<<"$(linea 'alongside false')" && bien "«junto a» recuerda apagar Windows del todo" || falla "«junto a» no habla del Inicio rápido"
  grep -q 'BitLocker' <<<"$(linea 'alongside false')" && falla "sin BitLocker no lo menciona" || bien "sin BitLocker no lo menciona"
  grep -q 'clave de recuperación' <<<"$(linea 'alongside true')" && bien "con BitLocker avisa de la clave de recuperación" || falla "con BitLocker no avisa"
  grep -q 'clave de recuperación' <<<"$(linea 'replace true')" && bien "también al reemplazar una partición" || falla "al reemplazar no avisa"
  grep -q 'clave de recuperación' <<<"$(linea 'erase true')" && falla "al borrar todo no hace falta" || bien "al borrar todo no hace falta"
else
  echo "  --   sin qml6: no dibujo la página"
fi
if ((mal)); then echo "Algo falló."; else echo "Todo bien."; fi
exit $mal
