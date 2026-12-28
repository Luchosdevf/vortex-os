pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

Item {
    id: config

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string userConfigDir: homeDir + "/.config/serpantinum"
    readonly property string settingsJsonPath: Quickshell.env("QS_SETTINGS") ? Quickshell.env("QS_SETTINGS") : (userConfigDir + "/settings.json")

    property bool dataReady: false
    property var rawSettings: ({})
    property bool isWriting: false
    property var pendingPayload: null
    property string lastWrittenContent: ""

    // Lo guardado ya se leyó bien (o de verdad no había nada). Antes de eso no se escribe: con el archivo
    // dañado o sin leer, «rawSettings» está vacío y el primer cambio, o cerrar el shell, borraba todos los ajustes.
    property bool leido: false
    property var antesDeLeer: null
    property bool avisoDeFallo: false
    property bool sinGuardar: false   // lo último no llegó al disco (lleno o sin permiso)
    readonly property string respaldoPath: settingsJsonPath + ".respaldo"

    readonly property string writerScript:
        'target="$1"\n' +
        'content="$2"\n' +
        'dir="$(dirname "$target")"\n' +
        'mkdir -p "$dir" || exit 1\n' +
        'tmp="$dir/.settings_tmp_$$\"\n' +
        'trap \'rm -f "$tmp"\' EXIT INT TERM HUP\n' +
        'printf "%s\\n" "$content" > "$tmp" || exit 1\n' +
        'if [ -s "$tmp" ]; then\n' +
        '  chmod 644 "$tmp" 2>/dev/null || true\n' +
        '  mv "$tmp" "$target"\n' +
        'fi\n'

    signal settingsLoaded()

    function areEqual(a, b) {
        if (a === b) return true;
        if (a === null || b === null || typeof a !== "object" || typeof b !== "object") return false;
        if (Array.isArray(a) !== Array.isArray(b)) return false;
        let keysA = Object.keys(a);
        let keysB = Object.keys(b);
        if (keysA.length !== keysB.length) return false;
        for (let i = 0; i < keysA.length; i++) {
            let k = keysA[i];
            if (!Object.prototype.hasOwnProperty.call(b, k)) return false;
            if (!areEqual(a[k], b[k])) return false;
        }
        return true;
    }

    function setNestedValue(obj, path, value) {
        let parts = typeof path === "string" ? path.split(".") : [path];
        let cur = obj;
        for (let i = 0; i < parts.length - 1; i++) {
            let p = parts[i];
            if (!cur[p] || typeof cur[p] !== "object") {
                cur[p] = {};
            }
            cur = cur[p];
        }
        cur[parts[parts.length - 1]] = value;
    }

    function sh(cmd) {
        Quickshell.execDetached(["bash", "-c", cmd]);
    }

    function getSetting(key, fallbackValue) {
        if (!rawSettings || typeof rawSettings !== "object") {
            if (fallbackValue !== null && typeof fallbackValue === "object") {
                try { return JSON.parse(JSON.stringify(fallbackValue)); } catch (e) { return fallbackValue; }
            }
            return fallbackValue;
        }

        let val = undefined;
        if (rawSettings.hasOwnProperty(key) && rawSettings[key] !== undefined && rawSettings[key] !== null) {
            val = rawSettings[key];
        } else if (typeof key === "string" && key.indexOf(".") !== -1) {
            let parts = key.split(".");
            let cur = rawSettings;
            for (let i = 0; i < parts.length; i++) {
                if (cur && typeof cur === "object" && cur.hasOwnProperty(parts[i])) {
                    cur = cur[parts[i]];
                } else {
                    val = fallbackValue;
                    break;
                }
            }
            if (val === undefined) {
                val = (cur !== undefined && cur !== null) ? cur : fallbackValue;
            }
        } else {
            val = fallbackValue;
        }

        if (val !== null && typeof val === "object") {
            try {
                return JSON.parse(JSON.stringify(val));
            } catch (e) {
                return val;
            }
        }
        return val;
    }

    function setSetting(key, value) {
        let obj = {};
        obj[key] = value;
        updateJsonBulk(obj);
    }

    function updateJsonBulk(dataObj) {
        if (!leido) {
            antesDeLeer = Object.assign(antesDeLeer || {}, JSON.parse(JSON.stringify(dataObj)));
            return;
        }
        let next = JSON.parse(JSON.stringify(rawSettings || {}));
        for (let key in dataObj) {
            let val = dataObj[key];
            let clonedVal = (val !== null && typeof val === "object") ? JSON.parse(JSON.stringify(val)) : val;
            if (typeof key === "string" && key.indexOf(".") !== -1) {
                setNestedValue(next, key, clonedVal);
            } else {
                next[key] = clonedVal;
            }
        }
        if (areEqual(rawSettings, next) && !sinGuardar) return;
        rawSettings = next;
        dispatchWrite(next);
    }

    // Un valor sin sentido en la barra (editado a mano) la dejaba sin dibujarse: se quita (queda el de fábrica)
    // y se dice cuál.
    function sanear(v) {
        const b = v.bar;
        if (!b || typeof b !== "object") return v;
        const malos = [];
        if (b.position !== undefined && ["top", "bottom", "left", "right"].indexOf(b.position) < 0) malos.push("position");
        if (b.modules !== undefined && (!b.modules || typeof b.modules !== "object" || Array.isArray(b.modules))) malos.push("modules");
        if (!malos.length) return v;
        for (const k of malos) delete b[k];
        claveMala = malos.map(k => "bar." + k).join(", ");
        avisoClave.restart();
        return v;
    }

    property string claveMala: ""
    property Timer avisoClave: Timer {
        interval: 2500   // el idioma sale de estos mismos ajustes
        onTriggered: Quickshell.execDetached(["notify-send", "-a", "Vortexine's OS",
            I18n.t("config.damaged_title", "Your settings were damaged"), config.claveMala])
    }

    function interpretar(texto) {
        try {
            let v = JSON.parse(String(texto || "").trim());
            return v && typeof v === "object" && !Array.isArray(v) ? sanear(v) : null;
        } catch (e) {
            return null;
        }
    }

    // Ya se sabe qué había guardado: se usa, y encima van los cambios que se pidieron mientras tanto.
    function empezarCon(ajustes, reescribir) {
        if (leido) return;
        leido = true;
        rawSettings = ajustes;
        let cambios = antesDeLeer;
        antesDeLeer = null;
        if (reescribir) dispatchWrite(ajustes);
        if (cambios) updateJsonBulk(cambios);
        dataReady = true;
        settingsLoaded();
    }

    function replaceSettings(settingsObj) {
        if (!settingsObj || typeof settingsObj !== "object") return;
        leido = true;
        antesDeLeer = null;
        let next = JSON.parse(JSON.stringify(settingsObj));
        if (areEqual(rawSettings, next)) return;
        rawSettings = next;
        dispatchWrite(next);
    }

    // Disco lleno o sin permiso: lo que otra parte del shell guardó no quedó en el disco. Un aviso por racha (se
    // acaba tras un minuto sin fallos) y se vuelve a intentar solo mientras el archivo siga como estaba.
    property double ultimoFalloGuardar: 0
    property var sinEscribir: ({})   // ruta -> { texto, antes }
    property bool hayPendientes: false
    // Mientras haya algo solo en memoria se deja una señal (en /run, que no se llena con el disco): «vortex»
    // no reinicia el shell por su cuenta, porque se perdería.
    readonly property bool algoSinGuardar: hayPendientes || sinGuardar
    function senalar() {
        Quickshell.execDetached(["sh", "-c", 'f="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/serpantinum/sin-guardar"; '
            + 'if [ "$1" = true ]; then mkdir -p "${f%/*}" && : >"$f"; else rm -f "$f"; fi', "_", String(algoSinGuardar)]);
    }
    onAlgoSinGuardarChanged: senalar()
    function noSeGuardo(ruta, texto) {
        if (ruta !== undefined) {
            sinEscribir[String(ruta)] = { "texto": texto, "antes": leerDisco(ruta) };
            hayPendientes = true;
        }
        const ahora = Date.now();
        const enRacha = ahora - ultimoFalloGuardar < 60000;
        ultimoFalloGuardar = ahora;
        if (enRacha) return;
        Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Vortexine's OS", I18n.t("config.unsaved_title", "Couldn't save"),
            I18n.t("config.unsaved_body", "Check that there is space on the disk. What you did is still on screen, but it may be lost when closing.")]);
    }

    // Quickshell, con el disco lleno, avisa «saved» aunque el cambio de archivo falle («Atomic commit failed»): por
    // eso cada guardado se lee del disco y se compara. estaEnDisco() es para quien necesita saberlo ya.
    property FileView lectorDeRevision: FileView { preload: false; blockLoading: true; printErrors: false }
    function leerDisco(ruta) {
        lectorDeRevision.path = "";
        lectorDeRevision.path = ruta;
        lectorDeRevision.reload();
        lectorDeRevision.waitForJob();
        return lectorDeRevision.text();
    }
    function estaEnDisco(ruta, texto) { return leerDisco(ruta) === texto; }

    // Si no cuadra puede ser que venga otro guardado detrás: se mira otra vez al ratito antes de darlo por fallado.
    property var porRevisar: ({})
    property var dudosos: ({})
    property Timer revisorDeGuardados: Timer {
        interval: 500
        onTriggered: {
            const lista = config.porRevisar;
            config.porRevisar = ({});
            for (const ruta in lista)
                if (!config.estaEnDisco(ruta, lista[ruta])) config.dudosos[ruta] = lista[ruta];
            if (Object.keys(config.dudosos).length) config.segundaMirada.restart();
        }
    }
    property Timer segundaMirada: Timer {
        interval: 400
        onTriggered: {
            const lista = config.dudosos;
            config.dudosos = ({});
            for (const ruta in lista)
                if (!config.estaEnDisco(ruta, lista[ruta])) config.noSeGuardo(ruta, lista[ruta]);
        }
    }
    function revisarGuardado(ruta, texto) {
        const r = String(ruta);
        delete sinEscribir[r];
        delete dudosos[r];
        porRevisar[r] = texto;
        revisorDeGuardados.restart();
    }

    // El mismo texto un FileView no lo vuelve a escribir, ni después de fallar: se reintenta desde uno aparte.
    property FileView escritorPendiente: FileView { preload: false; blockLoading: true; blockWrites: true; printErrors: false }
    property Timer reintento: Timer {
        interval: 20000
        repeat: true
        running: config.hayPendientes
        onTriggered: {
            for (const ruta in config.sinEscribir) {
                const p = config.sinEscribir[ruta];
                // Ya está, o alguien más cambió el archivo entretanto: no se pisa.
                if (config.leerDisco(ruta) !== p.antes) { delete config.sinEscribir[ruta]; continue; }
                config.escritorPendiente.path = "";
                config.escritorPendiente.path = ruta;
                config.escritorPendiente.reload();
                config.escritorPendiente.waitForJob();
                config.escritorPendiente.setText(p.texto);
                config.escritorPendiente.waitForJob();
                if (config.estaEnDisco(ruta, p.texto)) delete config.sinEscribir[ruta];
            }
            config.hayPendientes = Object.keys(config.sinEscribir).length > 0;
        }
    }

    function dispatchWrite(settingsObj) {
        if (isWriting) {
            pendingPayload = JSON.parse(JSON.stringify(settingsObj));
            return;
        }
        isWriting = true;
        let str = JSON.stringify(settingsObj, null, 2);
        lastWrittenContent = str;
        writerProc.command = ["bash", "-c", writerScript, "_", settingsJsonPath, str + "\n"];
        writerProc.running = true;
    }

    Process {
        id: writerProc
        command: []
        onExited: function(exitCode, exitStatus) {
            config.isWriting = false;
            config.sinGuardar = exitCode !== 0;
            if (exitCode === 0) {
                config.avisoDeFallo = false;
            } else if (!config.avisoDeFallo) {
                config.avisoDeFallo = true;
                Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Vortexine's OS", I18n.t("config.save_failed_title", "Your settings couldn't be saved"),
                    I18n.t("config.save_failed_body", "Check that there is space on the disk. The previous ones are still saved.")]);
            }
            if (config.pendingPayload !== null) {
                let next = config.pendingPayload;
                config.pendingPayload = null;
                config.dispatchWrite(next);
            } else {
                config.settingsLoaded();
            }
        }
    }

    // Lo que no se pudo guardar se vuelve a intentar solo, sin otro aviso.
    Timer {
        interval: 20000
        repeat: true
        running: config.sinGuardar && !config.isWriting
        onTriggered: config.dispatchWrite(config.rawSettings)
    }

    FileView {
        id: settingsWatcher
        path: config.settingsJsonPath
        watchChanges: true
        onFileChanged: reload()

        onLoaded: {
            let trimmed = String(text()).trim();
            if (!config.leido) {
                let guardado = config.interpretar(trimmed);
                if (guardado) {
                    config.empezarCon(guardado, false);
                    // La última configuración sana, por si un apagón o un disco lleno daña el archivo
                    // (a un lado y mv: con el disco lleno o un corte, la copia de antes no queda a medias)
                    Quickshell.execDetached(["sh", "-c", 'cp -f -- "$1" "$2.nuevo" && mv -f -- "$2.nuevo" "$2" || rm -f -- "$2.nuevo"',
                        "_", config.settingsJsonPath, config.respaldoPath]);
                } else if (!reintento.running) {
                    reintento.restart();     // puede que otro programa lo esté escribiendo ahora mismo
                }
                return;
            }
            if (config.isWriting || config.pendingPayload !== null || trimmed === config.lastWrittenContent.trim()) return;
            let parsed = config.interpretar(trimmed);
            if (parsed && !config.areEqual(config.rawSettings, parsed)) {
                config.rawSettings = parsed;
                config.settingsLoaded();
            }
        }
        onLoadFailed: error => {
            if (config.leido) return;
            if (error === FileViewError.FileNotFound) config.empezarCon({}, false);
            else config.dataReady = true;   // no se puede leer (permisos): se usa lo de fábrica y no se pisa
        }
    }

    Timer {
        id: reintento
        interval: 700
        onTriggered: {
            // Si sigue sin entenderse (y no se arregló con un cambio que onLoaded ya vio), está dañado.
            if (config.leido) return;
            settingsWatcher.reload();
            settingsWatcher.waitForJob();
            if (config.leido) return;
            let guardado = config.interpretar(settingsWatcher.text());
            if (guardado) config.empezarCon(guardado, false);
            else respaldo.path = config.respaldoPath;
        }
    }

    // El archivo está dañado: se aparta con otro nombre y se vuelve a la última configuración sana
    FileView {
        id: respaldo
        printErrors: false
        onLoaded: config.recuperar(config.interpretar(text()))
        onLoadFailed: config.recuperar(null)
    }

    function recuperar(sana) {
        if (leido) return;
        apartar.sana = sana;
        apartar.running = true;
    }

    Process {
        id: apartar
        property var sana: null
        command: ["cp", "-f", "--", config.settingsJsonPath, config.settingsJsonPath + ".danado"]
        onExited: {
            config.empezarCon(sana || {}, true);
            avisoDanado.start();
        }
    }

    // El idioma sale de los ajustes: el aviso espera a que se lean los recuperados.
    Timer {
        id: avisoDanado
        interval: 2500
        onTriggered: Quickshell.execDetached(["notify-send", "-a", "Vortexine's OS", I18n.t("config.damaged_title", "Your settings were damaged"),
            apartar.sana ? I18n.t("config.damaged_restored", "I recovered the ones from the last time you signed in.")
                         : I18n.t("config.damaged_default", "There was no copy: the factory settings are back. The damaged file is in settings.json.danado.")])
    }

    Component.onCompleted: {
        senalar();   // la de un shell anterior ya no vale
        if (settingsWatcher.path) {
            settingsWatcher.reload();
        }
    }

    Component.onDestruction: {
        // Solo si quedó algo a medio guardar
        if (!isWriting && pendingPayload === null && !sinGuardar) return;
        let targetObj = pendingPayload !== null ? pendingPayload : rawSettings;
        let str = JSON.stringify(targetObj, null, 2);
        lastWrittenContent = str;
        Quickshell.execDetached(["bash", "-c", writerScript, "_", settingsJsonPath, str + "\n"]);
    }
}
