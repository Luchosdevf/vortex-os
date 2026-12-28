#!/usr/bin/env python3
"""Las apps con QML: cada botón e interruptor responde a Enter (además de Espacio), y el cuadro de confirmación de
la tienda no deja que el foco se vaya atrás. Con qmltestrunner, sin pantalla y sin los motores de Rust.
Uso: python3 pruebas/enter-botones.py"""
import glob
import json
import os
import re
import subprocess
import sys
import tempfile

AQUI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RUNNER = "/usr/lib/qt6/bin/qmltestrunner"
CARPETAS = sorted(glob.glob(AQUI + "/rust/apps/*/qt/qml")) + [AQUI + "/rust/apps/vortex-task-manager/qml"]
DECLARA = re.compile(r"^\s*(?:component \w+: |delegate: )?(?:Button|AbstractButton|Switch)\s*\{")
fallos = 0


def dice(bien, que):
    global fallos
    print(f"  {'ok ' if bien else 'MAL'}  {que}")
    fallos += not bien


def sin_enter():
    """Declaraciones de botón que no manejan las dos teclas (la principal y la del teclado numérico)."""
    faltan, total = [], 0
    for carpeta in CARPETAS:
        for ruta in sorted(glob.glob(carpeta + "/*.qml")):
            lineas = open(ruta).read().split("\n")
            for i, linea in enumerate(lineas):
                if not DECLARA.match(linea):
                    continue
                total += 1
                cerca = "\n".join(lineas[i + 1:i + 5])
                if "Keys.onReturnPressed" not in cerca or "Keys.onEnterPressed" not in cerca:
                    faltan.append(f"{os.path.relpath(ruta, AQUI)}:{i + 1}")
    return faltan, total


def corre(carpeta, cuerpo):
    with tempfile.TemporaryDirectory() as t:
        prueba = t + "/tst_prueba.qml"
        with open(prueba, "w") as f:
            f.write('import QtQuick\nimport QtQuick.Controls.Basic\nimport QtTest\n'
                    f'import {json.dumps("file://" + carpeta)}\n' + cuerpo)
        r = subprocess.run([RUNNER, "-input", prueba], capture_output=True, text=True, errors="replace", timeout=60,
                           env=dict(os.environ, QT_QPA_PLATFORM="offscreen", QML_DISABLE_DISK_CACHE="1", LC_ALL="C.UTF-8"))
        return r.returncode == 0, r.stdout + r.stderr


def teclas(carpeta, tipo):
    conmuta = tipo == "Interruptor"
    ok, sale = corre(carpeta, f'''Item {{
    width: 400; height: 200
    {tipo} {{ id: b; property int veces: 0; onClicked: veces++ }}
    TestCase {{
        name: "enter"; when: windowShown
        function test_enter() {{
            b.forceActiveFocus(Qt.TabFocusReason)
            verify(b.activeFocus, "sin foco")
            keyClick(Qt.Key_Return); tryCompare(b, "veces", 1); {"compare(b.checked, true)" if conmuta else ""}
            keyClick(Qt.Key_Enter);  tryCompare(b, "veces", 2); {"compare(b.checked, false)" if conmuta else ""}
            keyClick(Qt.Key_Space);  tryCompare(b, "veces", 3)
        }}
    }}
}}''')
    return ok, sale


def dialogo():
    return corre(AQUI + "/rust/apps/vortex-shop/qt/qml", '''Item {
    width: 800; height: 600
    Boton { id: atras; text: "Detrás" }
    Boton { id: otro; y: 60; text: "Otro de detrás" }
    Dialogo { id: d; titulo: "¿Quitar?"; property int si: 0; property int no: 0
        onAceptado: { si++; abierto = false }
        onCancelado: { no++; abierto = false } }
    TestCase {
        name: "dialogo"; when: windowShown
        function foco() { return Window.activeFocusItem ? Window.activeFocusItem.text : "nada" }
        function init() { d.abierto = false; atras.forceActiveFocus(Qt.TabFocusReason) }
        function test_1_entra_en_cancelar() { d.abierto = true; compare(foco(), "Cancelar") }
        function test_2_tab_da_vueltas() {
            d.abierto = true
            const vistos = []
            for (let i = 0; i < 4; i++) { keyClick(Qt.Key_Tab); vistos.push(foco()) }
            compare(vistos.join(), "Aceptar,Cancelar,Aceptar,Cancelar")
            vistos.length = 0
            for (let i = 0; i < 3; i++) { keyClick(Qt.Key_Backtab, Qt.ShiftModifier); vistos.push(foco()) }
            compare(vistos.join(), "Aceptar,Cancelar,Aceptar")
        }
        function test_3_enter_cancela_y_el_foco_regresa() {
            d.abierto = true; const antes = d.no
            keyClick(Qt.Key_Return)
            compare(d.no, antes + 1); compare(foco(), "Detrás")
        }
        function test_4_enter_acepta() {
            d.abierto = true; const antes = d.si
            keyClick(Qt.Key_Tab); keyClick(Qt.Key_Enter)
            compare(d.si, antes + 1); compare(foco(), "Detrás")
        }
    }
}''')


if not os.path.exists(RUNNER):
    print("OMITIDA: falta qmltestrunner")
    sys.exit(0)
faltan, total = sin_enter()
dice(not faltan, f"las {total} declaraciones de botón manejan Return y Enter" + (f": faltan {faltan}" if faltan else ""))
for carpeta in CARPETAS:
    for tipo in ("Boton", "BotonIcono", "Interruptor", "BotonRedondo"):
        if os.path.exists(f"{carpeta}/{tipo}.qml") and re.search(r"^(Button|Switch|AbstractButton)\b",
                                                                  open(f"{carpeta}/{tipo}.qml").read(), re.M):
            ok, sale = teclas(carpeta, tipo)
            app = os.path.relpath(carpeta, AQUI).split("/")[2]
            dice(ok, f"{app}: {tipo} con Enter" + ("" if ok else "\n" + sale[-1500:]))
ok, sale = dialogo()
dice(ok, "tienda: el foco entra en «Cancelar», Tab no se sale y vuelve al cerrar" + ("" if ok else "\n" + sale[-2000:]))
print("Algo falló." if fallos else "Todo bien.")
sys.exit(1 if fallos else 0)
