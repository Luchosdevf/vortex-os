pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "Posiciones.js" as Posiciones

QtObject {
    id: cache

    property var monitors: []
    property var widgetMonitors: []
    property var widgetsMap: ({})

    // ---- Vortex 5.1.8: escala y encendido en Hyprland sin desacomodar las pantallas (Posiciones.js) ----
    // Vive aquí, y no en la pestaña, porque la escala también se aplica al cerrar Ajustes. Cada cambio lee
    // antes dónde está cada pantalla: pudieron moverse con Ajustes abierto.
    property var apagadas: ({})     // cómo estaba cada pantalla antes de apagarla, para regresarla a su lugar
    property var pendientes: []     // cambios que esperan la lectura
    signal aplicado()

    function escalar(nombre, escala) { pedir({ nombre: nombre, escala: escala }); }
    function encender(nombre, si) { pedir({ nombre: nombre, encender: si }); }

    function pedir(cambio) {
        pendientes.push(cambio);
        siguiente();
    }

    function comando(pantallas, c) {
        let m = pantallas.find(p => p.name === c.nombre);
        if (c.encender === false) {
            if (m && m.disabled !== true) {
                apagadas[c.nombre] = m;
                vuelta = Posiciones.comando(m, Posiciones.modo(m), m.x + "x" + m.y, m.scale);
            }
            return 'hl.monitor({ output = "' + c.nombre + '", disabled = true })';
        }
        if (c.encender === true) {
            let antes = apagadas[c.nombre];
            let fila = antes || { name: c.nombre };
            return Posiciones.comando(fila, antes ? Posiciones.modo(antes) : "preferred",
                Posiciones.alPrender(pantallas, c.nombre, antes), fila.scale || 1);
        }
        if (!m) return "";
        let lugares = Posiciones.alCambiarEscala(pantallas, c.nombre, c.escala) || { [c.nombre]: "auto" };
        return Object.keys(lugares).map(n => {
            let p = pantallas.find(x => x.name === n);
            return Posiciones.comando(p, Posiciones.modo(p), lugares[n], n === c.nombre ? c.escala : p.scale);
        }).join("; ");
    }

    property Process lector: Process {
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let pantallas = [];
                try { pantallas = JSON.parse(this.text); } catch (e) {}
                // Uno por lectura: el siguiente tiene que ver cómo quedaron con este.
                let cambio = cache.pendientes.shift();
                cache.vuelta = "";
                let lua = cache.comando(pantallas, cambio);
                if (!lua) { cache.siguiente(); return; }
                if (cambio.encender === false && cache.vuelta !== "") cache.preguntar(cambio.nombre);
                cache.ejecutor.exec(["hyprctl", "eval", lua]);
            }
        }
    }

    property Process ejecutor: Process {
        onExited: { cache.aplicado(); cache.siguiente(); }
    }

    // ---- «¿Conservar?» al apagar una pantalla ----
    // Si nadie contesta en 15 s vuelve sola: la que quedaba podía no verse (tele en otra entrada, cable suelto).
    property string porConfirmar: ""    // la pantalla recién apagada, mientras se pregunta
    property int segundos: 0
    property string vuelta: ""          // el hl.monitor que la regresa a como estaba
    property string marca: ""           // si existe, ya se contestó

    function preguntar(nombre) {
        porConfirmar = nombre;
        segundos = 15;
        marca = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/vortex-pantalla-" + Date.now();
        // Aparte del shell: aunque se cierre o se caiga, la pantalla vuelve.
        Quickshell.execDetached(["sh", "-c", 'sleep 18; if [ -e "$1" ]; then rm -f "$1"; else hyprctl eval "$2"; fi',
            "vortex-pantalla", marca, vuelta]);
        cuenta.restart();
    }

    function contestar(conservar) {
        if (porConfirmar === "") return;
        cuenta.stop();
        let nombre = porConfirmar;
        porConfirmar = "";
        if (conservar) Quickshell.execDetached(["touch", marca]);
        else {
            Quickshell.execDetached(["sh", "-c", 'touch "$1"; hyprctl eval "$2"', "vortex-pantalla", marca, vuelta]);
            let ajustes = JSON.parse(JSON.stringify(Config.getSetting("display", { "monitors": {} })));
            if (!ajustes.monitors) ajustes.monitors = {};
            if (!ajustes.monitors[nombre]) ajustes.monitors[nombre] = {};
            ajustes.monitors[nombre].powerEnabled = true;
            Config.setSetting("display", ajustes);
        }
        avisarLuego.restart();
    }

    property Timer cuenta: Timer {
        interval: 1000
        repeat: true
        onTriggered: if (--cache.segundos <= 0) cache.contestar(false)
    }

    property Timer avisarLuego: Timer { interval: 500; onTriggered: { cache.aplicado(); cache.siguiente(); } }

    property LazyLoader pregunta: LazyLoader {
        active: cache.porConfirmar !== ""
        DisplayConfirm {}
    }

    function siguiente() {
        // Mientras se pregunta «¿Conservar?» los demás esperan: aplicarlos borraba cómo regresar la pantalla.
        if (pendientes.length > 0 && porConfirmar === "" && !lector.running) lector.running = true;
    }
}
