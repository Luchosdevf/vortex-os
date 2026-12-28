#!/usr/bin/env bash
# Ninguna ventana del shell sale más grande que la pantalla (WindowRegistry.getLayout): en 1366×768 o
# 1280×720 el buscaminas y los mods de Minecraft quedaban cortados.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
node - "$raiz/shell/src/quickshell/WindowRegistry.js" <<'JS'
const fs = require("fs");
const getLayout = new Function(fs.readFileSync(process.argv[2], "utf8").replace(".pragma library", "") + "; return getLayout;")();
const nombres = ["buscaminas", "modrinth", "curseforge", "htmlwidgets", "guide", "restore", "arreglar", "notas", "music"];
for (const [mw, mh] of [[1366, 768], [1280, 720], [1920, 1080]])
    for (const n of nombres) {
        const r = getLayout(n, 0, 0, mw, mh, 1.0, "top");
        if (!r) continue;
        if (r.rx < 0 || r.ry < 0 || r.rx + r.w > mw || r.ry + r.h > mh) {
            console.error(`ventanas-caben: ${n} en ${mw}x${mh}: x=${r.rx} y=${r.ry} ${r.w}x${r.h}`);
            process.exit(1);
        }
    }
JS
echo "ventanas-caben: bien"

# El panel del bloqueo tampoco se corta por los lados: se evalúa su «fit» con el panel de fábrica (1280x566) en
# pantallas de menos de 1280 de ancho útil.
node - "$raiz/shell/src/quickshell/lock/LockDashboard.qml" <<'JS'
const expr = require("fs").readFileSync(process.argv[2], "utf8").match(/readonly property real fit: (.*)/)[1];
const fit = new Function("width", "height", "LockLayoutStore", "return " + expr);
for (const [w, h] of [[1093, 614], [1024, 600], [1080, 1920]]) {
    const f = fit(w, h, { refW: w, refH: h, panelW: 1280, panelH: 566 });
    if (1280 * f > w || 566 * f > h) {
        console.error(`ventanas-caben: el panel del bloqueo se corta en ${w}x${h} (${Math.round(1280 * f)} de ancho)`);
        process.exit(1);
    }
}
JS
echo "bloqueo-cabe: bien"
