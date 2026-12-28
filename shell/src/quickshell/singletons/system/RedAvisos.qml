pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import "../../"

// Vortex 5.2.1: lo de la red que tiene que seguir aunque el panel se cierre (y se destruya a los 20 s): los botones
// que prenden y apagan Wi-Fi y Bluetooth desde cualquier sitio, el aviso si la conexión que dejaste en marcha
// falla, y la entrada a una red oculta.
Item {
    id: root

    // El panel de red lo pone mientras se ve: con él delante, los fallos se enseñan allí.
    property bool panelAbierto: false

    function limpio(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }

    function avisar(icono, titulo, clave, respaldo, nombre) {
        Quickshell.execDetached(["notify-send", "-a", "Vortexine's OS", "-i", icono, titulo,
            I18n.t(clave, respaldo).split("%1").join(limpio(nombre || ""))]);
    }

    // ------------------------------------------------------------------ encender y apagar

    // Con el interruptor o la tecla del equipo apagados el botón no puede hacer nada: se dice.
    function encenderWifi(si) {
        Networking.wifiEnabled = si;
        if (si && !Networking.wifiHardwareEnabled)
            avisar("network-wireless", "Wi-Fi", "network.status.wifi_bloqueado", "El Wi-Fi está apagado por un interruptor o tecla del equipo.");
    }

    property bool btEsperado: false
    function encenderBt(si) {
        let a = Bluetooth.defaultAdapter;
        if (!a) return;
        btEsperado = si;
        if (si && a.state === BluetoothAdapterState.Blocked) {
            btRevisar.stop();
            avisar("bluetooth", "Bluetooth", "network.status.bt_bloqueado", "El Bluetooth está bloqueado.");
        } else {
            btRevisar.restart();
        }
        a.enabled = si;
    }
    Timer {
        id: btRevisar
        interval: 8000
        onTriggered: {
            let a = Bluetooth.defaultAdapter;
            if (a && a.enabled !== root.btEsperado)
                root.avisar("bluetooth", "Bluetooth", "network.status.bt_no_cambia", "No se pudo encender o apagar el Bluetooth.");
        }
    }

    // ------------------------------------------------------------------ una conexión en marcha

    property var red: null
    function vigilar(net) { red = net; }
    Connections {
        target: root.red
        ignoreUnknownSignals: true
        function onConnectedChanged() { if (root.red && root.red.connected) root.red = null; }
        function onConnectionFailed(reason) {
            let n = root.red;
            root.red = null;
            if (!n || root.panelAbierto) return;
            let conClave = n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe;
            if (conClave && reason !== ConnectionFailReason.WifiNetworkLost)
                root.avisar("network-wireless", "Wi-Fi", "network.status.wifi_mala_fondo",
                    "La contraseña de %1 no es correcta. Abre el panel de red para escribirla otra vez.", n.name);
            else
                root.avisar("network-wireless", "Wi-Fi", "network.status.wifi_no_conecta", "No se pudo conectar a %1.", n.name);
        }
    }

    // ------------------------------------------------------------------ red oculta

    property bool ocultaEnCurso: false
    property string ocultaNombre: ""
    function conectarOculta(nombre, clave) {
        if (ocultaEnCurso || nombre === "") return;
        ocultaNombre = nombre;
        oculta.pedido = JSON.stringify({ "ssid": nombre, "password": clave });
        ocultaEnCurso = true;
        oculta.running = true;
    }
    // La contraseña entra por la entrada estándar: en los argumentos la vería cualquiera con «ps».
    Process {
        id: oculta
        property string pedido: ""
        command: ["python3", "-P", Caching.qsDir + "/network/wifi_oculta.py"]
        stdinEnabled: true
        onStarted: { write(pedido + "\n"); pedido = ""; }
        onExited: code => {
            root.ocultaEnCurso = false;
            if (code === 0) return;
            if (code === 4)
                root.avisar("network-wireless", "Wi-Fi", "network.status.wifi_mala_fondo",
                    "La contraseña de %1 no es correcta. Abre el panel de red para escribirla otra vez.", root.ocultaNombre);
            else if (code === 3)
                root.avisar("network-wireless", "Wi-Fi", "network.status.wifi_no_encuentra",
                    "No se encontró la red %1. Comprueba el nombre, con sus mayúsculas, y que estés cerca.", root.ocultaNombre);
            else
                root.avisar("network-wireless", "Wi-Fi", "network.status.wifi_no_conecta", "No se pudo conectar a %1.", root.ocultaNombre);
        }
    }
}
