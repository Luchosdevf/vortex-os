#!/usr/bin/env bash
# El aviso de batería (singletons/system/SysNotif.qml) con una laptop falsa: se sacan sus funciones y se corren en
# node. El crítico (5 %) sale aunque esté «No molestar» o haya una partida, una vez, y vuelve a salir tras otra
# carga. No manda ningún aviso de verdad.
#
#   pruebas/bateria-aviso.sh
set -uo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command -v node >/dev/null || { echo "  --  sin node: no se prueba el aviso de batería"; exit 0; }

SHELL_QML="$AQUI/shell/src/quickshell" node - <<'JS'
const fs = require("fs");
const dir = process.env.SHELL_QML;
const qml = fs.readFileSync(dir + "/singletons/system/SysNotif.qml", "utf8");
const avisos = fs.readFileSync(dir + "/notifications/NotificationPopups.qml", "utf8");
// Una función de QML, completa (cuenta las llaves)
function funcion(nombre) {
  const i = qml.indexOf("function " + nombre + "(");
  let n = 0;
  for (let j = qml.indexOf("{", i); j < qml.length; j++) {
    if (qml[j] === "{") n++;
    else if (qml[j] === "}" && --n === 0) return qml.slice(i, j + 1);
  }
  throw new Error("no está " + nombre);
}
const suprime = avisos.match(/property bool isSuppressedByDnd: (.+)/)[1];
const calladoPor = urgencia => new Function("popupWindow", "model", "return " + suprime)(
  { callado: true }, { urgency: { low: 0, normal: 1, critical: 2 }[urgencia] });

let ahora = 1000000, enviados = [];
const root = { hasBattery: true, isDesktop: false, stateLoaded: false, initialized: false, lastPercentage: -1,
  notifiedFull: false, notifiedLow: false, notifiedCritical: false, lastNotifTime: 0, lastNotifType: "" };
const estado = { Discharging: 2, Charging: 1, FullyCharged: 4 };
const UPower = { displayDevice: { ready: true, state: estado.Discharging } };
const mundo = { root, UPower, UPowerDeviceState: estado, I18n: { isReady: true, t: k => "texto " + k },
  Quickshell: { execDetached: c => enviados.push(c) }, Date: { now: () => ahora } };
const [enviar, revisar] = new Function(...Object.keys(mundo),
  "root.loadState = () => {}; root.saveState = () => {};\n" + funcion("sendNotification") + "\n" + funcion("checkBattery")
  + "\nroot.sendNotification = sendNotification; return [sendNotification, checkBattery];")(...Object.values(mundo));

function en(pct, cargando) {
  ahora += 61000; // cada lectura, más de un minuto después
  root.batteryPercentage = pct;
  UPower.displayDevice.state = cargando ? estado.Charging : estado.Discharging;
  enviados = [];
  revisar();
  return enviados.map(c => ({ urgencia: c[c.indexOf("--urgency") + 1], icono: c[c.indexOf("--icon") + 1] }));
}
let fallos = 0;
function probar(nombre, ok) { console.log((ok ? "  ok  " : "  MAL ") + nombre); if (!ok) fallos++; }

en(50);
let r = en(18);
probar("al 18 % avisa batería baja, y «No molestar» lo calla", r.length === 1 && calladoPor(r[0].urgencia));
r = en(5);
probar("al 5 % avisa", r.length === 1 && r[0].icono === "battery-kind-critical");
probar("y sale aunque esté «No molestar» o haya partida", r.length === 1 && !calladoPor(r[0].urgencia));
probar("no se repite al minuto", en(5).length === 0 && en(4).length === 0);
probar("un cargador flojo (conecta y desconecta al 4 %) no lo repite", en(4, true).length === 0 && en(4).length === 0);
en(15, true);
r = en(5);
probar("tras cargar al 15 % y gastarlo, vuelve a avisar", r.length === 1 && r[0].icono === "battery-kind-critical");
en(60, true);
probar("tras cargar bien, avisa otra vez al 18 % y al 5 %", en(18).length === 1 && en(5).length === 1);
if (fallos) { console.log(fallos + " fallaron"); process.exit(1); }
console.log("Todo bien");
JS
