#!/usr/bin/env python3
"""Ajustes, control por control: cada interruptor, lista, selector y barra de todas las páginas se mueve como al
usarlo, se mira qué escribió en settings.json y, al reabrir el shell, si sigue como quedó. No usa coordenadas:
una sonda (solo en la copia de prueba) recorre la página abierta.
Uso: python3 pruebas/ajustes-controles.py [página…]   (necesita sway, quickshell y dbus)
     PANTALLA=1024x600 python3 pruebas/ajustes-controles.py rueda   (la rueda baja la página y no cambia nada)"""
import json
import os
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

PAGINAS = ["general:general_main", "general:general_weather", "display:display_general", "display:display_widgets",
           "display:display_lockscreen", "theme:theme_appearance", "theme:theme_wallpapers", "bar:bar_general",
           "bar:bar_modules", "dock", "launcher", "osd", "notifications", "screenshot", "wellbeing", "idle"]

SONDA = r'''
    IpcHandler {
        target: "sonda"
        function controles() {
            const salida = [], cuenta = ({});
            const ver = (o, fila) => {
                if (!o || o.visible === false || o.opacity === 0) return;
                if (typeof o.settingId === "string" && o.settingId !== "") fila = o.settingId;
                // Las palabras de búsqueda no se traducen: el título sí, y una prueba cambia el idioma.
                else if (typeof o.searchKeywords === "string" && o.searchKeywords !== "") fila = o.searchKeywords.split(" ").slice(0, 3).join(" ");
                else if (typeof o.title === "string" && o.title !== "") fila = typeof o.icon === "string" && o.icon !== "" ? "icono " + o.icon : o.title;
                let tipo = "";
                if (typeof o.stepUp === "function" && o.value !== undefined) tipo = "numero";
                else if (o.toggleSound !== undefined && o.checked !== undefined) tipo = "interruptor";
                else if (o.committed !== undefined && o.start !== undefined) tipo = "horas";
                else if (o.moved !== undefined && o.dragFinished !== undefined) tipo = "barra";
                else if (o.options !== undefined && o.currentIndex !== undefined && o.selected !== undefined) tipo = "lista";
                else if (o.options !== undefined && o.currentIndex !== undefined && o.toggled !== undefined) tipo = "selector";
                else if (o.checked !== undefined && o.toggled !== undefined) tipo = "casilla";
                else if (o.textEdited !== undefined && o.accepted !== undefined && o.placeholderText !== undefined) tipo = "texto";
                if (tipo) {
                    const base = fila + "/" + tipo;
                    cuenta[base] = (cuenta[base] || 0) + 1;
                    salida.push({ id: base + "/" + cuenta[base], tipo: tipo, o: o });
                    return;
                }
                const hijos = o.children || [];
                for (let i = 0; i < hijos.length; i++) ver(hijos[i], fila);
            };
            ver(root, "");
            // Los selectores de archivos son ventanas cerradas: se buscan aparte, aunque no se vean.
            const vistos = new Set();
            const cerrados = (o) => {
                if (!o || vistos.has(o)) return;
                vistos.add(o);
                if (o.fileSelected !== undefined && o.titleText !== undefined) {
                    cuenta.archivo = (cuenta.archivo || 0) + 1;
                    salida.push({ id: "archivo/archivo/" + cuenta.archivo, tipo: "archivo", o: o });
                }
                const hijos = o.data || o.children || [];
                for (let i = 0; i < hijos.length; i++) cerrados(hijos[i]);
            };
            cerrados(root);
            return salida;
        }
        function estado(c) {
            const o = c.o;
            if (c.tipo === "interruptor" || c.tipo === "casilla") return o.checked;
            if (c.tipo === "horas") return o.start + "-" + o.end;
            if (c.tipo === "texto") return o.text;
            if (c.tipo === "archivo") return o.titleText;
            if (c.tipo === "numero" || c.tipo === "barra") return Math.round(o.value * 100) / 100;
            // Por lo elegido y no por el número: al reabrir la lista puede venir en otro orden.
            return c.tipo === "lista" ? String(o.options[o.currentIndex]) : o.currentIndex;
        }
        function listar(): void {
            console.log("SONDA " + JSON.stringify(controles().map(c => ({ id: c.id, tipo: c.tipo, estado: estado(c), activo: c.o.enabled }))));
        }
        // La lista que se desplaza y contiene a «o», si la hay.
        function pagina(o) {
            for (let p = o.parent; p; p = p.parent)
                if (p.flickableDirection !== undefined && p.contentHeight > p.height + 1) return p;
            return null;
        }
        function lista(id: string): void {
            const c = controles().find(x => x.id === id);
            const f = c ? pagina(c.o) : null;
            if (c) console.log("SONDA " + JSON.stringify([{ lista: f ? Math.round(f.contentY) : -1 }]));
        }
        // Dónde está en la pantalla (antes lo trae a media lista), para mover la rueda encima.
        function donde(id: string): void {
            const c = controles().find(x => x.id === id);
            if (!c) return;
            const f = pagina(c.o);
            if (f) {
                const enLista = c.o.mapToItem(f.contentItem, 0, c.o.height / 2).y;
                f.contentY = Math.max(0, Math.min(f.contentHeight - f.height, enLista - f.height / 2));
            }
            const p = c.o.mapToItem(null, c.o.width / 2, c.o.height / 2);
            console.log("SONDA " + JSON.stringify([{ x: Math.round(p.x), y: Math.round(p.y), lista: f ? Math.round(f.contentY) : -1,
                tope: f ? Math.round(f.contentHeight - f.height) : -1, estado: estado(c) }]));
        }
        function mover(id: string): void {
            const c = controles().find(x => x.id === id);
            if (!c || !c.o.enabled) return;
            const o = c.o;
            if (c.tipo === "interruptor") { o.checked = !o.checked; o.toggled(o.checked); o.clicked(); o.triggered(); }
            else if (c.tipo === "casilla") { o.checked = !o.checked; o.toggled(o.checked); o.clicked(); }
            else if (c.tipo === "horas") { o.committed((o.start + 1) % 24, o.end); }
            else if (c.tipo === "texto") { const v = /^-?[0-9]+([.][0-9]+)?$/.test(o.text) ? String(Math.round(Number(o.text)) + 1) : o.text + "x";
                o.text = v; o.textEdited(v); o.accepted(v); }
            else if (c.tipo === "archivo") { const f = Quickshell.env("HOME") + "/elegido"; o.fileSelected(f, "elegido"); }
            else if (c.tipo === "numero") { if (o.value < o.to) o.stepUp(); else o.stepDown(); }
            else if (c.tipo === "barra") { const v = o.value > (o.from + o.to) / 2 ? o.from + (o.to - o.from) * 0.3 : o.from + (o.to - o.from) * 0.7;
                o.value = v; o.moved(v); o.dragFinished(); }
            else {
                const n = o.options.length;
                if (n < 2) return;
                const i = (o.currentIndex + 1) % n;
                o.currentIndex = i;
                o.valueChanged(i, String(o.options[i]));
                if (c.tipo === "lista") o.selected(i, String(o.options[i])); else o.toggled(i);
            }
        }
    }
}
'''


def plano(x, pre=""):
    if isinstance(x, dict) and x:
        r = {}
        for k, v in x.items():
            r.update(plano(v, pre + k + "."))
        return r
    return {pre[:-1]: x}


class Raton:
    """Un ratón virtual (wlr-virtual-pointer) hablando Wayland a mano: el sway sin pantalla no tiene ninguno y su
    «seat cursor press» no llega a las ventanas."""

    def __init__(self):
        ruta = os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"])
        self.s = socket.socket(socket.AF_UNIX)
        self.s.connect(ruta)
        self.s.settimeout(5)
        self.pide(1, 1, struct.pack("<I", 2))                       # wl_display.get_registry → 2
        self.pide(1, 0, struct.pack("<I", 3))                       # wl_display.sync → 3
        globales, resto = {}, b""
        while True:
            resto += self.s.recv(65536)
            while len(resto) >= 8:
                obj, palabra = struct.unpack("<II", resto[:8])
                largo, codigo = palabra >> 16, palabra & 0xffff
                if len(resto) < largo:
                    break
                cuerpo, resto = resto[8:largo], resto[largo:]
                if obj == 2 and codigo == 0:
                    nombre, n = struct.unpack("<II", cuerpo[:8])
                    globales[cuerpo[8:8 + n - 1].decode()] = nombre
                if obj == 3:
                    break
            else:
                continue
            break
        interfaz = b"zwlr_virtual_pointer_manager_v1\0"
        self.pide(2, 0, struct.pack("<II", globales[interfaz[:-1].decode()], len(interfaz))
                  + interfaz + b"\0" * (-len(interfaz) % 4) + struct.pack("<II", 1, 4))  # bind → 4
        self.pide(4, 0, struct.pack("<II", 0, 5))                   # create_virtual_pointer (sin seat) → 5

    def pide(self, obj, codigo, datos=b""):
        self.s.sendall(struct.pack("<II", obj, ((8 + len(datos)) << 16) | codigo) + datos)

    def mover(self, x, y, ancho, alto):
        self.pide(5, 1, struct.pack("<IIIII", self.ahora(), x, y, ancho, alto))
        self.pide(5, 4)

    def rueda(self, muescas):                                       # positivo: hacia abajo
        t = self.ahora()
        self.pide(5, 5, struct.pack("<I", 0))                       # axis_source: rueda
        self.pide(5, 7, struct.pack("<IIii", t, 0, muescas * 15 * 256, muescas))   # axis_discrete
        self.pide(5, 4)

    def ahora(self):
        return int(time.monotonic() * 1000) & 0xffffffff


# «preajustes» como página: sondas propias en las dos páginas que solo tienen botones.
SONDA_PREAJUSTES = r'''
    IpcHandler {
        target: "preajustes"
        function guardar(nombre: string): void { presetsTabRoot.savePreset(nombre); }
        function aplicar(nombre: string): void { presetsTabRoot.applyPreset(presetsTabRoot.presets.find(p => p.name === nombre)); }
        function borrar(nombre: string): void { presetsTabRoot.deletePreset(presetsTabRoot.presets.find(p => p.name === nombre)); }
        function importar(ruta: string): void { importPicker.fileSelected(ruta, "x"); }
        function ver(): void { presetsTabRoot.reloadPresets(); }
        function ajuste(clave: string, valor: string): void { Config.setSetting(clave, valor); }
        function lista(): void { console.log("SONDA " + JSON.stringify(presetsTabRoot.presets.map(p => p.name).sort())); }
    }
}
'''
SONDA_TEMAS = r'''
    IpcHandler {
        target: "temas"
        function poner(id: string): void { AppTheming.setEnabled(id, true); }
        function quitar(id: string): void { AppTheming.setEnabled(id, false); }
    }
}
'''


def dentro(t, paginas):
    """Corre dentro de sway: abre el shell, mueve todo y lo vuelve a abrir para leerlo."""
    qml = os.path.join(t, "src/quickshell/Shell.qml")
    registro = os.path.join(t, "qs.log")
    ajustes = os.path.join(os.environ["HOME"], ".config/serpantinum/settings.json")

    def ipc(*a):
        subprocess.run(["quickshell", "-p", qml, "ipc", "call", *a], capture_output=True, timeout=10)

    def leer():
        try:
            with open(ajustes) as f:
                return plano(json.load(f))
        except (OSError, ValueError):
            return {}

    def llamadas():
        try:
            with open(os.path.join(t, "llamadas")) as f:
                return f.read().splitlines()
        except OSError:
            return []

    def listar(*orden):
        antes = os.path.getsize(registro)
        ipc("sonda", *(orden or ["listar"]))
        for _ in range(30):
            time.sleep(0.1)
            with open(registro, errors="replace") as f:
                f.seek(antes)
                for linea in f:
                    if "SONDA " in linea and linea.rstrip().endswith("]"):
                        return json.loads(linea[linea.index("SONDA ") + 6:].split("\x1b")[0])
        return None

    def abrir_shell():
        p = subprocess.Popen(["quickshell", "-p", qml], stdout=open(registro, "a"), stderr=subprocess.STDOUT)
        time.sleep(6)
        ipc("main", "handleCommand", "open", "guide", "")
        time.sleep(5)
        return p

    def ir(pagina):
        ipc("main", "handleCommand", "open", "guide", pagina)
        time.sleep(2.5)

    def rueda():
        """La rueda de verdad (la del compositor) sobre barras y números de páginas que se desplazan."""
        raton = Raton()
        ancho, alto = (int(v) for v in os.environ.get("PANTALLA", "1366x768").split("x"))
        r = {}
        for pag, clave in RUEDA:
            ir(pag)
            ids = [c["id"] for c in listar() or []]
            if os.environ.get("DEPURAR"):
                print(pag, ids, file=sys.stderr)
            clave = next((i for i in ids if clave in i), clave)
            antes = (listar("donde", clave) or [None])[0]
            if not antes:
                r[clave] = None
                continue
            time.sleep(0.5)
            ajustes_antes = leer()
            # Hacia abajo, salvo si la lista ya está al final.
            muescas = -2 if antes["lista"] >= antes["tope"] > 0 else 2
            # El primer movimiento le da ratón al escritorio; el segundo ya entra en la ventana.
            for dx in (20, 0):
                raton.mover(antes["x"] - dx, antes["y"], ancho, alto)
                time.sleep(0.4)
            if os.environ.get("DEPURAR"):
                print(clave, antes, muescas, file=sys.stderr)
            raton.rueda(muescas)
            time.sleep(1.5)
            lista = (listar("lista", clave) or [None])[0]
            despues = (listar("donde", clave) or [None])[0]
            ajustes_despues = leer()
            r[clave] = {"tope": antes["tope"], "lista_antes": antes["lista"], "lista_despues": lista and lista["lista"],
                        "antes": antes["estado"], "despues": despues and despues["estado"],
                        "escribio": sorted(k for k in set(ajustes_antes) | set(ajustes_despues)
                                           if ajustes_antes.get(k) != ajustes_despues.get(k))}
        return r

    def preajustes():
        r = []

        def mira(que, bien, detalle=""):
            r.append([que, bool(bien), "" if bien else str(detalle)[:300]])

        def p_(*a, espera=1.5):
            ipc("preajustes", *a)
            time.sleep(espera)

        def nombres():
            p_("ver", espera=1.5)
            return listar_("preajustes", "lista")

        def listar_(objetivo, orden):
            antes = os.path.getsize(registro)
            ipc(objetivo, orden)
            for _ in range(30):
                time.sleep(0.1)
                with open(registro, errors="replace") as f:
                    f.seek(antes)
                    for linea in f:
                        if "SONDA " in linea and linea.rstrip().endswith("]"):
                            return json.loads(linea[linea.index("SONDA ") + 6:].split("\x1b")[0])
            return None

        unidad = "general.weatherUnit"
        ir("general:general_presets")
        p_("ajuste", unidad, "metric")
        p_("guardar", "Uno", espera=7)
        mira("guardar un preajuste: sale en la lista", nombres() == ["Uno"], nombres())
        p_("ajuste", unidad, "imperial")
        p_("aplicar", "Uno")
        mira("aplicarlo regresa los ajustes", leer().get(unidad) == "metric", leer().get(unidad))
        bueno, malo = os.path.join(t, "dos.json"), os.path.join(t, "malo.json")
        with open(bueno, "w") as f:
            json.dump({"name": "Dos", "created": 1, "settings": {"general": {"weatherUnit": "standard"}}}, f)
        with open(malo, "w") as f:
            f.write("{cortado")
        p_("importar", bueno)
        p_("importar", malo)
        mira("importar: entra el bueno y no el cortado", nombres() == ["Dos", "Uno"], nombres())
        ir("theme:theme_apps")
        ipc("temas", "poner", "kitty")
        time.sleep(3)
        puesto = leer().get("theme.apps")
        mira("temas para apps: encender una se guarda", puesto and "kitty" in puesto, puesto)
        cerrar_y_abrir()
        ir("general:general_presets")
        mira("al reabrir siguen los preajustes", nombres() == ["Dos", "Uno"], nombres())
        mira("y los ajustes aplicados", leer().get(unidad) == "metric", leer().get(unidad))
        mira("y la app con tema", leer().get("theme.apps") == puesto, leer().get("theme.apps"))
        p_("borrar", "Dos")
        cerrar_y_abrir()
        ir("general:general_presets")
        mira("borrar: ya no vuelve al reabrir", nombres() == ["Uno"], nombres())
        ir("theme:theme_apps")
        ipc("temas", "quitar", "kitty")
        time.sleep(3)
        mira("apagar la app se guarda", "kitty" not in (leer().get("theme.apps") or []), leer().get("theme.apps"))
        return r

    proceso = []

    def cerrar_y_abrir():
        proceso[0].terminate()
        proceso[0].wait()
        time.sleep(2)
        proceso[0] = abrir_shell()

    open(registro, "a").close()
    res = {}
    p = abrir_shell()
    if paginas == ["preajustes"]:
        proceso.append(p)
        res = preajustes()
        proceso[0].terminate()
        proceso[0].wait()
        with open(os.path.join(t, "resultado.tmp"), "w") as f:
            json.dump({"preajustes": res}, f)
        os.replace(f.name, os.path.join(t, "resultado.json"))
        return
    if paginas == ["rueda"]:
        res = rueda()
        p.terminate()
        p.wait()
        with open(os.path.join(t, "resultado.tmp"), "w") as f:
            json.dump({"rueda": res}, f)
        os.replace(f.name, os.path.join(t, "resultado.json"))
        return
    for pagina in paginas:
        ir(pagina)
        lista = listar() or []
        res[pagina] = {}
        # Al revés: los que mandan sobre otros suelen ir arriba, y apagarlos primero dejaría a los demás sin probar.
        for c in reversed(lista):
            antes = leer()
            visto = len(llamadas())
            ipc("sonda", "mover", c["id"])
            time.sleep(0.9)
            despues = leer()
            ahora = {x["id"]: x for x in (listar() or [])}
            # El que esconde a otros (el interruptor maestro del dock) se deja como estaba: si no, a esos ya no se
            # les puede mirar si siguen al reabrir.
            if c["tipo"] == "interruptor" and ahora and {x["id"] for x in lista} - set(ahora):
                ipc("sonda", "mover", c["id"])
                time.sleep(0.9)
                vuelto = {x["id"]: x for x in (listar() or [])}
                if c["id"] in vuelto:
                    res[pagina][c["id"]] = {"antes": c["estado"], "activo": c["activo"], "quedo": vuelto[c["id"]]["estado"],
                                            "escribio": sorted(k for k in set(antes) | set(despues) if antes.get(k) != despues.get(k)),
                                            "ordenes": llamadas()[visto:]}
                    continue
            res[pagina][c["id"]] = {
                "antes": c["estado"], "activo": c["activo"],
                "quedo": ahora.get(c["id"], {}).get("estado"),
                "escribio": sorted(k for k in set(antes) | set(despues) if antes.get(k) != despues.get(k)),
                # Lo que no vive en settings.json lo guarda otro programa: con cuál se habló.
                "ordenes": llamadas()[visto:],
            }
    for pagina in paginas:      # lo que quedó al terminar la página (un control puede mover a otro), volviendo a entrar
        ir("general:general_presets")
        ir(pagina)
        for c in listar() or []:
            if c["id"] in res[pagina]:
                res[pagina][c["id"]]["final"] = c["estado"]
    p.terminate()
    p.wait()
    time.sleep(2)
    p = abrir_shell()
    for pagina in paginas:
        ir(pagina)
        vistos = {c["id"]: c["estado"] for c in listar() or []}
        for i, r in res[pagina].items():
            r["reabierto"] = vistos.get(i, "no está")
    p.terminate()
    p.wait()
    with open(os.path.join(t, "resultado.tmp"), "w") as f:
        json.dump(res, f, ensure_ascii=False, indent=1)
    os.replace(f.name, os.path.join(t, "resultado.json"))


def una(pagina):
    """Una sesión de sway para una página: así lo que una cambia (el idioma, por ejemplo) no estorba a otra."""
    aqui = os.path.dirname(os.path.abspath(__file__))
    t = tempfile.mkdtemp()
    try:
        # Solo se copia el QML (ahí va la sonda); el resto, que pesa, se enlaza.
        origen = os.path.realpath(os.environ.get("SRCDIR", os.path.join(aqui, "../shell/src")))
        os.mkdir(t + "/src")
        for nombre in os.listdir(origen):
            if nombre != "quickshell":
                os.symlink(os.path.join(origen, nombre), os.path.join(t, "src", nombre))
        shutil.copytree(origen + "/quickshell", t + "/src/quickshell")
        guia = t + "/src/quickshell/guide/GuidePopup.qml"
        texto = open(guia).read().rstrip()
        assert texto.endswith("}")
        open(guia, "w").write(texto[:-1] + SONDA)
        if pagina == "preajustes":
            for archivo, sonda in (("general/GeneralPresetsTab.qml", SONDA_PREAJUSTES), ("theme/ThemeAppsTab.qml", SONDA_TEMAS)):
                ruta = t + "/src/quickshell/guide/" + archivo
                qml_ = open(ruta).read().rstrip().replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io as Io\n", 1)
                open(ruta, "w").write(qml_[:-1] + sonda.replace("IpcHandler", "Io.IpcHandler"))
        os.makedirs(t + "/bin")
        for c in ("notify-send", "hyprctl", "systemctl", "pkexec", "sudo", "pacman", "flatpak", "vortex", "serpantinum-gamma",
                  "nmcli", "bluetoothctl", "xdg-open", "gsettings", "curl", "vortex-pantallas", "brightnessctl", "powerprofilesctl"):
            with open(f"{t}/bin/{c}", "w") as f:
                f.write(f'#!/bin/sh\necho "{c} $*" >>{t}/llamadas\nexit 0\n')
            os.chmod(f"{t}/bin/{c}", 0o755)
        # Lo que no vive en settings.json lo guarda «vortex»: para eso se usa el de verdad (sus funciones), sin
        # Hyprland, sin reiniciar el shell ni compilar nada.
        repo = os.path.dirname(aqui)
        with open(os.path.join(repo, "bin/vortex")) as f:
            funciones = f.read().split('\ncase "${1:-ayuda}" in\n')[0]
        funciones = "\n".join(f"VORTEX_DIR='{repo}'" if x.startswith("VORTEX_DIR=") else x for x in funciones.split("\n"))
        with open(t + "/funciones.sh", "w") as f:
            f.write(funciones + "\n")
        with open(t + "/bin/vortex", "w") as f:
            f.write(f"""#!/bin/bash
echo "vortex $*" >>{t}/llamadas
case "${{1:-}}" in
  alt-tab | ventanas | daltonismo | rendimiento)
    orden="cmd_${{1//-/_}}"; shift
    source {t}/funciones.sh; set +e
    SHADERS_PANTALLA={repo}/shell/src/assets/shaders/pantalla
    hypr_corriendo() {{ return 1; }}; reiniciar_shell() {{ :; }}; barras_titulo() {{ :; }}
    "$orden" "$@" ;;
esac
""")
        casa, rt = t + "/home", t + "/rt"
        os.makedirs(casa + "/.local/state/serpantinum")
        os.makedirs(rt, mode=0o700)
        open(casa + "/.local/state/serpantinum/first_launch.done", "w").close()
        with open(t + "/sway.conf", "w") as f:
            f.write(f"output * resolution {os.environ.get("PANTALLA", "1366x768")}\nexec python3 {os.path.abspath(__file__)} --dentro {t} {pagina} >{t}/salida 2>&1; swaymsg exit\n")
        entorno = dict(os.environ, PATH=f"{t}/bin:{os.environ['PATH']}", LANG="C.UTF-8", HOME=casa, XDG_RUNTIME_DIR=rt,
                       SERPANTINUM_DIR=t + "/src", QS_DIR=t + "/src/quickshell", WLR_BACKENDS="headless", WLR_RENDERER="pixman",
                       WLR_LIBINPUT_NO_DEVICES="1", LIBGL_ALWAYS_SOFTWARE="1", HTTPS_PROXY="http://127.0.0.1:9",
                       https_proxy="http://127.0.0.1:9", http_proxy="http://127.0.0.1:9")
        for v in ("WAYLAND_DISPLAY", "DISPLAY", "QS_SETTINGS"):
            entorno.pop(v, None)
        sesion = subprocess.Popen(["dbus-run-session", "--", "sway", "-c", t + "/sway.conf"], env=entorno,
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        # Sway a veces no termina de salir: se espera al resultado y se cierra el grupo entero que abrió la prueba.
        for _ in range(900):
            if os.path.exists(t + "/resultado.json") or sesion.poll() is not None:
                break
            time.sleep(1)
        time.sleep(2)
        try:
            os.killpg(sesion.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        sesion.wait()
        if not os.path.exists(t + "/resultado.json"):
            fallo = open(t + "/salida").read()[-2000:] if os.path.exists(t + "/salida") else ""
            return {pagina: {"no terminó/sesion/1": {"antes": 0, "activo": True, "quedo": 1, "reabierto": fallo, "escribio": [], "ordenes": []}}}
        res = json.load(open(t + "/resultado.json"))
    finally:
        if os.environ.get("DEPURAR") and os.path.exists(t + "/salida"):
            print(open(t + "/salida").read()[-3000:])
        shutil.rmtree(t, ignore_errors=True)
    return res


def fuera(paginas):
    for programa in ("sway", "swaymsg", "quickshell", "dbus-run-session"):
        if not shutil.which(programa):
            print("OMITIDA: falta", programa)
            return 0
    res = {}
    with ThreadPoolExecutor(int(os.environ.get("A_LA_VEZ", "4"))) as varios:
        for r in varios.map(una, paginas):
            res.update(r)
    if os.environ.get("GUARDAR"):
        with open(os.environ["GUARDAR"], "w") as f:
            json.dump(res, f, ensure_ascii=False, indent=1)
    if paginas == ["preajustes"]:
        casos = res.get("preajustes")
        if not isinstance(casos, list):
            return informe(res)
        for que, bien, detalle in casos:
            print(f"  {'ok ' if bien else 'MAL'}  {que}" + (f": {detalle}" if detalle else ""))
        mal = not all(c[1] for c in casos)
        print("Algo falló." if mal else "Todo bien.")
        return int(mal)
    return informe_rueda(res["rueda"]) if paginas == ["rueda"] else informe(res)


# Controles que a propósito no escriben en settings.json: su estado lo guarda otro programa o es de la ventana.
# Los que a propósito no escriben en settings.json. Si nombran una orden, tienen que mandarla.
# Barras y números que quedan bajo el puntero al desplazar una página («rueda» como página).
RUEDA = [("display:display_general", "tamaño letra texto/barra/"), ("general:general_weather", "/numero/"),
         ("bar:bar_general", "/barra/"), ("launcher", "/numero/")]

FUERA_DE_AJUSTES = {
    "alt_tab": "vortex alt-tab",             # lo guarda «vortex» en su archivo: al reabrir tiene que seguir
    "tamaño letra texto": "",   # «Escala de la interfaz»: la la guarda el compositor (aquí, swaymsg de verdad en la pantalla de mentira)
    "": "",             # el selector día/semana de Bienestar solo cambia lo que se mira: no debe conservarse
    "colors": "",                     # buscador de colores del editor de temas
    "screenshot_ocr_languages": "",   # buscador de idiomas
}
SE_PIERDEN = {"tamaño letra texto", "", "colors", "screenshot_ocr_languages"}


def informe_rueda(res):
    mal = 0
    for i, r in res.items():
        if r is None:
            print(f"  MAL  {i}: no está en su página")
            mal += 1
            continue
        if r["tope"] <= 0:          # sin nada que desplazar, la rueda sigue siendo del control
            bien = r["antes"] != r["despues"]
            print(f"  {'ok ' if bien else 'MAL'}  rueda sobre {i} (su página no se desplaza): {r['antes']}→{r['despues']}")
            mal += not bien
            continue
        fallos = []
        if r["antes"] != r["despues"] or r["escribio"]:
            fallos.append(f"cambió solo: {r['antes']}→{r['despues']} {r['escribio'][:3]}")
        if r["lista_antes"] == r["lista_despues"]:
            fallos.append("la página no se movió")
        print(f"  {'MAL' if fallos else 'ok '}  rueda sobre {i}: " + ("; ".join(fallos) if fallos else
              f"la página se movió ({r['lista_antes']}→{r['lista_despues']}) y no cambió nada"))
        mal += bool(fallos)
    print("Algo falló." if mal else "Todo bien.")
    return 1 if mal else 0


def informe(res):
    mal = 0
    for pagina, controles in res.items():
        fallos, otros = [], []
        for i, r in controles.items():
            # Lo que otro interruptor de la misma página escondió después no se puede volver a leer.
            if not r["activo"] or ("final" not in r and r["reabierto"] == "no está"):
                continue
            fila = i.rsplit("/", 2)[0]
            final, reabierto = r.get("final", r["quedo"]), r["reabierto"]
            igual = final == reabierto
            if "/barra/" in i and isinstance(reabierto, (int, float)):
                igual = abs(final - reabierto) <= 0.5      # la barra se guarda redondeada
            # Lo de otro programa (falso aquí) no puede seguir al reabrir.
            if not igual and fila not in SE_PIERDEN:
                fallos.append(f"{i}: quedó {final} y al reabrir {reabierto}")
            elif not r["escribio"] and r["antes"] != r["quedo"]:
                if fila not in FUERA_DE_AJUSTES:
                    fallos.append(f"{i}: cambió {r['antes']}→{r['quedo']} y no escribió nada ni llamó a nadie conocido")
                elif FUERA_DE_AJUSTES[fila] and not any(o.startswith(FUERA_DE_AJUSTES[fila]) for o in r["ordenes"]):
                    fallos.append(f"{i}: cambió y no mandó «{FUERA_DE_AJUSTES[fila]}»: {r['ordenes'][:4]}")
                else:
                    otros.append(f"{i}: {FUERA_DE_AJUSTES[fila] or 'fuera de settings.json'}")
        probados = sum(r["activo"] for r in controles.values())
        if not controles:
            fallos.append("la página no enseñó ningún control: la sonda no los encontró")
        escondidos = sum(r["activo"] and "final" not in r and r["reabierto"] == "no está" for r in controles.values())
        print(f"  {'MAL' if fallos else 'ok '}  {pagina}: {probados} controles de {len(controles)}"
              + (f" ({escondidos} sin mirar al reabrir: ya no se ven)" if escondidos else ""))
        for f in fallos:
            print("        " + f)
        for f in otros:
            print("        aparte: " + f)
        mal += len(fallos)
    print("Algo falló." if mal else "Todo bien.")
    return 1 if mal else 0


if __name__ == "__main__":
    if sys.argv[1:2] == ["--dentro"]:
        dentro(sys.argv[2], sys.argv[3:])
    else:
        sys.exit(fuera(sys.argv[1:] or PAGINAS))
